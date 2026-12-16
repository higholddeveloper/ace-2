class_name Forest
extends Node3D
## Деревья на нарисованном лесе вокруг камеры. Местность делится на участки по CHUNK_SIZE;
## участки ближе VIEW_RADIUS заполняются деревьями, дальние убираются, дальше лес остаётся
## только цветом рельефа. Где стоят деревья, считается в фоновых потоках (WorkerThreadPool):
## на участок нужно около тысячи проверок шума, в кадре это заметно.
## В headless (автопроверки) деревья не строятся: их никто не видит, а время тратится.

const CHUNK_SIZE := 1500.0
const VIEW_RADIUS := 6000.0  ## наибольшая дальность (качество high), на меньших уровнях — GraphicsQuality
const SPACING := 34.0  ## м между узлами сетки посадки
## Выше этой высоты над землёй деревья не нужны: их почти не видно.
const MAX_VISIBLE_HEIGHT := 6000.0
const MAX_TASKS := 4
const CONIFER_SHARE := 0.6

var terrain: TestTerrain

var _chunks: Dictionary[Vector2i, Node3D] = {}
var _pending: Dictionary[Vector2i, int] = {}  ## участок → id задачи
var _results: Dictionary[Vector2i, Array] = {}
var _mutex := Mutex.new()
var _conifer_mesh: ArrayMesh
var _broadleaf_mesh: ArrayMesh
var _enabled: bool = true


func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless"
	set_process(_enabled)
	if _enabled:
		_conifer_mesh = _build_conifer()
		_broadleaf_mesh = _build_broadleaf()


func _exit_tree() -> void:
	for task_id: int in _pending.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_pending.clear()


func _process(_delta: float) -> void:
	if terrain == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_collect_results()
	var at := camera.global_position
	var above := at.y - terrain.get_height(at.x, at.z)
	var wanted: Array[Vector2i] = []
	if above < MAX_VISIBLE_HEIGHT:
		wanted = _chunks_around(Vector2(at.x, at.z))
	_drop_far(Vector2(at.x, at.z), above)
	for key in wanted:
		if _pending.size() >= MAX_TASKS:
			break
		if _chunks.has(key) or _pending.has(key):
			continue
		_pending[key] = WorkerThreadPool.add_task(_plant.bind(key), false, "forest chunk")


## Сколько участков с деревьями сейчас построено (для проверок и отладки).
func chunk_count() -> int:
	return _chunks.size()


## Посадка участка без потоков: деревья (позиция, хвойное ли) — для проверок.
func plant_now(key: Vector2i) -> Array[Vector4]:
	var trees: Array[Vector4] = []
	var steps := int(CHUNK_SIZE / SPACING)
	var origin := Vector2(key) * CHUNK_SIZE
	for i in steps:
		for j in steps:
			var gx := key.x * steps + i
			var gz := key.y * steps + j
			var x := origin.x + (i + WorldNoise.hash_cell(gx, gz)) * SPACING
			var z := origin.y + (j + WorldNoise.hash_cell(gz + 7777, gx)) * SPACING
			if not terrain.is_forest(x, z):
				continue
			var conifer := WorldNoise.hash_cell(gx + 3131, gz + 1717) < CONIFER_SHARE
			trees.append(Vector4(x, terrain.surface_height(x, z), z, 1.0 if conifer else 0.0))
	return trees


## Участки в радиусе обзора, ближние первыми.
func _chunks_around(at: Vector2) -> Array[Vector2i]:
	var center := Vector2i(floori(at.x / CHUNK_SIZE), floori(at.y / CHUNK_SIZE))
	var radius := minf(float(GraphicsQuality.value("tree_radius")), VIEW_RADIUS)
	var reach := ceili(radius / CHUNK_SIZE)
	var keys: Array[Vector2i] = []
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var key := center + Vector2i(dx, dz)
			if _chunk_distance(key, at) < radius:
				keys.append(key)
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _chunk_distance(a, at) < _chunk_distance(b, at))
	return keys


## Расстояние от точки до ближайшего края участка.
func _chunk_distance(key: Vector2i, at: Vector2) -> float:
	var low := Vector2(key) * CHUNK_SIZE
	var nearest := Vector2(clampf(at.x, low.x, low.x + CHUNK_SIZE), clampf(at.y, low.y, low.y + CHUNK_SIZE))
	return nearest.distance_to(at)


func _drop_far(at: Vector2, above: float) -> void:
	for key: Vector2i in _chunks.keys():
		if above >= MAX_VISIBLE_HEIGHT or _chunk_distance(key, at) > VIEW_RADIUS + CHUNK_SIZE:
			_chunks[key].queue_free()
			_chunks.erase(key)


## Фоновая задача: буферы MultiMesh для хвойных и лиственных.
func _plant(key: Vector2i) -> void:
	var center := (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK_SIZE
	var conifers := PackedFloat32Array()
	var broadleaves := PackedFloat32Array()
	for tree in plant_now(key):
		var seed_x := int(tree.x * 7.0)
		var seed_z := int(tree.z * 7.0)
		var size := 0.9 + WorldNoise.hash_cell(seed_x, seed_z) * 0.6
		var yaw := WorldNoise.hash_cell(seed_z, seed_x) * TAU
		var tint := 0.82 + WorldNoise.hash_cell(seed_x + 5, seed_z) * 0.3
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(size, size * (0.9 + 0.2 * tint), size))
		var origin := Vector3(tree.x - center.x, tree.y - 1.0, tree.z - center.y)
		var target := conifers if tree.w > 0.5 else broadleaves
		target.append_array([basis.x.x, basis.y.x, basis.z.x, origin.x,
				basis.x.y, basis.y.y, basis.z.y, origin.y,
				basis.x.z, basis.y.z, basis.z.z, origin.z,
				tint, tint * (0.95 + 0.1 * WorldNoise.hash_cell(seed_z + 9, seed_x)), tint, 1.0])
	_mutex.lock()
	_results[key] = [conifers, broadleaves]
	_mutex.unlock()


## Готовые участки — в сцену. Участок убирается из _pending только вместе с результатом,
## поэтому один и тот же участок не считается дважды.
func _collect_results() -> void:
	for key: Vector2i in _pending.keys():
		if WorkerThreadPool.is_task_completed(_pending[key]):
			WorkerThreadPool.wait_for_task_completion(_pending[key])
			_pending.erase(key)
	_mutex.lock()
	var ready := _results.duplicate()
	_results.clear()
	_mutex.unlock()
	for key: Vector2i in ready:
		if _chunks.has(key):
			continue
		var buffers: Array = ready[key]
		var chunk := Node3D.new()
		chunk.name = "Chunk_%d_%d" % [key.x, key.y]
		chunk.position = Vector3((key.x + 0.5) * CHUNK_SIZE, 0.0, (key.y + 0.5) * CHUNK_SIZE)
		_add_trees(chunk, _conifer_mesh, buffers[0])
		_add_trees(chunk, _broadleaf_mesh, buffers[1])
		add_child(chunk)
		_chunks[key] = chunk


func _add_trees(chunk: Node3D, mesh: Mesh, buffer: PackedFloat32Array) -> void:
	var count := buffer.size() / 16
	if count == 0:
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = count
	multimesh.buffer = buffer
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(instance)


func _build_conifer() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var trunk := SurfaceTool.new()
	trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cone(trunk, 0.0, 5.0, 0.7, 0.5, 5)
	_commit(trunk, mesh, Color("#4a3a2a"))
	var crown := SurfaceTool.new()
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cone(crown, 3.0, 15.0, 4.6, 0.0, 8)
	_add_cone(crown, 9.0, 21.0, 3.4, 0.0, 8)
	_commit(crown, mesh, Color("#24432a"))
	return mesh


func _build_broadleaf() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var trunk := SurfaceTool.new()
	trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cone(trunk, 0.0, 7.0, 0.8, 0.5, 5)
	_commit(trunk, mesh, Color("#4f3f2c"))
	var crown := SurfaceTool.new()
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(crown, Vector3(0.0, 11.0, 0.0), Vector3(6.0, 5.2, 6.0), 8, 5)
	_commit(crown, mesh, Color("#3d5a2a"))
	return mesh


## Усечённый конус (верхний радиус 0 — острый), без донышка.
func _add_cone(tool: SurfaceTool, bottom: float, top: float, radius_bottom: float, radius_top: float, sides: int) -> void:
	for side in sides:
		var a := TAU * side / sides
		var b := TAU * (side + 1) / sides
		var p0 := Vector3(cos(a) * radius_bottom, bottom, sin(a) * radius_bottom)
		var p1 := Vector3(cos(b) * radius_bottom, bottom, sin(b) * radius_bottom)
		var p2 := Vector3(cos(b) * radius_top, top, sin(b) * radius_top)
		var p3 := Vector3(cos(a) * radius_top, top, sin(a) * radius_top)
		tool.add_vertex(p0)
		tool.add_vertex(p2)
		tool.add_vertex(p1)
		if radius_top > 0.0:
			tool.add_vertex(p0)
			tool.add_vertex(p3)
			tool.add_vertex(p2)


## Гранёный эллипсоид кроны.
func _add_blob(tool: SurfaceTool, center: Vector3, radii: Vector3, sides: int, rings: int) -> void:
	for ring in rings:
		var t0 := PI * ring / rings
		var t1 := PI * (ring + 1) / rings
		for side in sides:
			var a := TAU * side / sides
			var b := TAU * (side + 1) / sides
			var p00 := center + Vector3(sin(t0) * cos(a), cos(t0), sin(t0) * sin(a)) * radii
			var p01 := center + Vector3(sin(t0) * cos(b), cos(t0), sin(t0) * sin(b)) * radii
			var p10 := center + Vector3(sin(t1) * cos(a), cos(t1), sin(t1) * sin(a)) * radii
			var p11 := center + Vector3(sin(t1) * cos(b), cos(t1), sin(t1) * sin(b)) * radii
			tool.add_vertex(p00)
			tool.add_vertex(p01)
			tool.add_vertex(p11)
			tool.add_vertex(p00)
			tool.add_vertex(p11)
			tool.add_vertex(p10)


func _commit(tool: SurfaceTool, mesh: ArrayMesh, color: Color) -> void:
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	tool.set_material(material)
	tool.commit(mesh)
