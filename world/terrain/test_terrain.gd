class_name TestTerrain
extends StaticBody3D
## Рельеф: холмы и горы из шума, ровная площадка вокруг начала координат. Раскраска (поля, лес,
## вода, полоса аэродрома) — в шейдере `terrain_grid.gdshader`. К краям 64-километрового квадрата
## горы сходят на нет, дальше до горизонта лежит плоская равнина с той же раскраской и землёй
## под ней: сопровождения уводят на 45 км от центра.
## Меш и коллизия строятся при запуске, поэтому ассетов не требуется.

const CELLS := 256
const CELL_SIZE := 250.0  ## м; всего 64 × 64 км
const MAX_HEIGHT := 1200.0
const FLAT_RADIUS := 2500.0  ## вокруг начала координат рельефа нет
const BLEND_RADIUS := 4500.0
## Горы сходят на нет между этими расстояниями от центра по большей из осей.
const EDGE_FADE_START := 26000.0
const EDGE_FADE_END := 31000.0
## Половина стороны внешней равнины, м.
const OUTER_HALF_SIZE := 140000.0
const MAX_PADS := 8
const MAX_CLEARINGS := 16
const SHADER := preload("res://world/terrain/terrain_grid.gdshader")

var _noise := FastNoiseLite.new()
var _material := ShaderMaterial.new()
## Поляны: x, z — центр, z-компонента Vector3 — радиус. Без леса и воды.
var clearings: Array[Vector3] = []
## Бетонные площадки: центр и половины размеров (Rect2 по x, z).
var pads: Array[Rect2] = []


func _ready() -> void:
	_noise.seed = 20260
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 5
	_noise.frequency = 0.00004
	_build()


## Выставляет параметр шейдера местности (тени облаков и самолётов, свет погоды).
func set_shader_value(parameter: StringName, value: Variant) -> void:
	_material.set_shader_parameter(parameter, value)


## Текущее значение параметра шейдера местности (для проверок).
func get_shader_value(parameter: StringName) -> Variant:
	return _material.get_shader_parameter(parameter)


## Высота рельефа в точке, м.
func get_height(x: float, z: float) -> float:
	var distance := Vector2(x, z).length()
	var mask := smoothstep(FLAT_RADIUS, BLEND_RADIUS, distance)
	mask *= 1.0 - smoothstep(EDGE_FADE_START, EDGE_FADE_END, maxf(absf(x), absf(z)))
	if mask <= 0.0:
		return 0.0
	var value := clampf(_noise.get_noise_2d(x, z) * 1.6 + 0.1, 0.0, 1.0)
	return value * value * MAX_HEIGHT * mask


## Высота поверхности сетки рельефа в точке, м: как у треугольников меша и коллизии
## (get_height даёт гладкий шум, а сетка между узлами плоская). На ней стоят наземные мишени.
func surface_height(x: float, z: float) -> float:
	var half := CELLS * CELL_SIZE * 0.5
	var u := clampf((x + half) / CELL_SIZE, 0.0, CELLS - 0.001)
	var v := clampf((z + half) / CELL_SIZE, 0.0, CELLS - 0.001)
	var column := floori(u)
	var row := floori(v)
	var fu := u - column
	var fv := v - row
	var x0 := column * CELL_SIZE - half
	var z0 := row * CELL_SIZE - half
	var top_left := get_height(x0, z0)
	var top_right := get_height(x0 + CELL_SIZE, z0)
	var bottom_left := get_height(x0, z0 + CELL_SIZE)
	# Диагональ клетки идёт из верхнего правого узла в нижний левый, как в _build().
	if fu + fv <= 1.0:
		return top_left + (top_right - top_left) * fu + (bottom_left - top_left) * fv
	var bottom_right := get_height(x0 + CELL_SIZE, z0 + CELL_SIZE)
	return bottom_right + (bottom_left - bottom_right) * (1.0 - fu) + (top_right - bottom_right) * (1.0 - fv)


func _build() -> void:
	var count := CELLS + 1
	var half := CELLS * CELL_SIZE * 0.5
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(count * count)
	normals.resize(count * count)

	for row in count:
		for column in count:
			var x := column * CELL_SIZE - half
			var z := row * CELL_SIZE - half
			var height := get_height(x, z)
			var index := row * count + column
			vertices[index] = Vector3(x, height, z)
			var slope_x := get_height(x + CELL_SIZE, z) - get_height(x - CELL_SIZE, z)
			var slope_z := get_height(x, z + CELL_SIZE) - get_height(x, z - CELL_SIZE)
			normals[index] = Vector3(-slope_x, 2.0 * CELL_SIZE, -slope_z).normalized()

	var indices := PackedInt32Array()
	indices.resize(CELLS * CELLS * 6)
	var cursor := 0
	for row in CELLS:
		for column in CELLS:
			var top_left := row * count + column
			var top_right := top_left + 1
			var bottom_left := top_left + count
			var bottom_right := bottom_left + 1
			indices[cursor] = top_left
			indices[cursor + 1] = top_right
			indices[cursor + 2] = bottom_left
			indices[cursor + 3] = top_right
			indices[cursor + 4] = bottom_right
			indices[cursor + 5] = bottom_left
			cursor += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_material.shader = SHADER
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	instance.material_override = _material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = mesh.create_trimesh_shape()
	add_child(collision)
	_build_outer_plain(half)


## Равнина вокруг квадрата рельефа: кольцо из четырёх трапеций на нулевой высоте, с коллизией.
## (WorldBoundaryShape3D не годится: в Jolt это плита ограниченного размера.)
func _build_outer_plain(inner: float) -> void:
	var outer := OUTER_HALF_SIZE
	var corners_in := [Vector3(-inner, 0, -inner), Vector3(inner, 0, -inner), Vector3(inner, 0, inner), Vector3(-inner, 0, inner)]
	var corners_out := [Vector3(-outer, 0, -outer), Vector3(outer, 0, -outer), Vector3(outer, 0, outer), Vector3(-outer, 0, outer)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for side in 4:
		var next := (side + 1) % 4
		for vertex: Vector3 in [corners_out[side], corners_out[next], corners_in[side], corners_out[next], corners_in[next], corners_in[side]]:
			tool.add_vertex(vertex)
	var instance := MeshInstance3D.new()
	instance.name = "OuterPlain"
	instance.mesh = tool.commit()
	instance.material_override = _material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

	var ground := CollisionShape3D.new()
	ground.name = "OuterCollision"
	ground.shape = instance.mesh.create_trimesh_shape()
	add_child(ground)


## Нормаль рельефа в точке (по гладкому шуму).
func get_normal(x: float, z: float) -> Vector3:
	var step := CELL_SIZE * 0.5
	var slope_x := get_height(x + step, z) - get_height(x - step, z)
	var slope_z := get_height(x, z + step) - get_height(x, z - step)
	return Vector3(-slope_x, 2.0 * step, -slope_z).normalized()


## Поляна без леса и воды (под наземными мишенями, у баз).
## Та же поляна повторно (мишень появилась снова) не добавляется.
func add_clearing(center: Vector2, radius: float) -> void:
	for clearing in clearings:
		if Vector2(clearing.x, clearing.y).distance_to(center) < 1.0 and clearing.z >= radius:
			return
	if clearings.size() >= MAX_CLEARINGS:
		push_warning("TestTerrain: полян больше %d, лишняя пропущена" % MAX_CLEARINGS)
		return
	clearings.append(Vector3(center.x, center.y, radius))
	_update_material()


## Бетонная площадка: центр и половины размеров по X и Z.
func add_pad(center: Vector2, half_size: Vector2) -> void:
	if pads.size() >= MAX_PADS:
		push_warning("TestTerrain: площадок больше %d, лишняя пропущена" % MAX_PADS)
		return
	pads.append(Rect2(center, half_size))
	_update_material()


## Полоса аэродрома вдоль оси Z.
func set_runway(center: Vector2, half_width: float, half_length: float) -> void:
	_material.set_shader_parameter(&"runway", Vector4(center.x, center.y, half_width, half_length))
	_material.set_shader_parameter(&"runway_enabled", true)


## Травяное поле без пашни (вокруг аэродрома): центр и половины размеров по X и Z.
func set_grass_area(center: Vector2, half_size: Vector2) -> void:
	_material.set_shader_parameter(&"grass_area", Vector4(center.x, center.y, half_size.x, half_size.y))
	_material.set_shader_parameter(&"grass_enabled", true)


## Точка на поляне или бетонной площадке. Край поляны в шейдере неровный (±25 % радиуса),
## здесь берётся круг побольше: деревья не встанут на нарисованную траву.
func in_clearing(x: float, z: float) -> bool:
	for clearing in clearings:
		if Vector2(x - clearing.x, z - clearing.y).length() < clearing.z * 1.2:
			return true
	for pad in pads:
		if absf(x - pad.position.x) < pad.size.x and absf(z - pad.position.y) < pad.size.y:
			return true
	return false


## Лес ли в точке — так же, как его рисует шейдер.
func is_forest(x: float, z: float) -> bool:
	if in_clearing(x, z):
		return false
	return WorldNoise.is_forest(x, z, get_height(x, z), get_normal(x, z).y)


## Вода ли в точке — так же, как её рисует шейдер.
func is_water(x: float, z: float) -> bool:
	if in_clearing(x, z):
		return false
	return WorldNoise.is_water(x, z, get_height(x, z))


func _update_material() -> void:
	var clearing_values: Array[Vector4] = []
	for clearing in clearings:
		clearing_values.append(Vector4(clearing.x, clearing.y, clearing.z, 0.0))
	while clearing_values.size() < MAX_CLEARINGS:
		clearing_values.append(Vector4.ZERO)
	var pad_values: Array[Vector4] = []
	for pad in pads:
		pad_values.append(Vector4(pad.position.x, pad.position.y, pad.size.x, pad.size.y))
	while pad_values.size() < MAX_PADS:
		pad_values.append(Vector4.ZERO)
	_material.set_shader_parameter(&"clearings", clearing_values)
	_material.set_shader_parameter(&"clearing_count", clearings.size())
	_material.set_shader_parameter(&"pads", pad_values)
	_material.set_shader_parameter(&"pad_count", pads.size())

