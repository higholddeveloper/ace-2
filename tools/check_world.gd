extends Node
## Проверка мира без графики: высоты рельефа внутри 26 км прежние (радар, AI и мишени
## не меняются), к краям горы сходят на нет и за квадратом есть земля; шум леса и воды в коде
## совпадает с шейдером (те же числа); на полянах и площадках нет леса и воды; деревья стоят
## только на лесе и на поверхности рельефа; постройки не висят в воздухе; базы появляются
## у охраняемых объектов и точек назначения; в headless деревья и облака не строятся.
## Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_world.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")
const SHADER_INCLUDE := "res://world/terrain/world_noise.gdshaderinc"

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	await _terrain_test()
	_noise_test()
	_clearing_test()
	_forest_test()
	_props_test()
	await _missions_test()
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


# --- Проверки ---

func _terrain_test() -> void:
	print("\n== Рельеф")
	var terrain := TestTerrain.new()
	add_child(terrain)
	# Прежняя формула высоты: внутри 26 км она обязана совпадать.
	var noise := FastNoiseLite.new()
	noise.seed = 20260
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.frequency = 0.00004
	var worst := 0.0
	var mountains := 0
	for i in range(-25, 26):
		for j in range(-25, 26):
			var x := i * 1000.0 + 137.0
			var z := j * 1000.0 - 211.0
			var mask := smoothstep(TestTerrain.FLAT_RADIUS, TestTerrain.BLEND_RADIUS, Vector2(x, z).length())
			var value := clampf(noise.get_noise_2d(x, z) * 1.6 + 0.1, 0.0, 1.0)
			var old := value * value * TestTerrain.MAX_HEIGHT * mask
			worst = maxf(worst, absf(old - terrain.get_height(x, z)))
			if old > 600.0:
				mountains += 1
	_check(worst < 0.001, "внутри 26 км высоты прежние (расхождение %.4f м)" % worst)
	_check(mountains > 20, "горы на месте: выше 600 м — %d точек из 2601" % mountains)
	var edge_max := 0.0
	for k in range(-32, 33):
		for edge in [31000.0, 31999.0, -31500.0]:
			edge_max = maxf(edge_max, terrain.get_height(edge, k * 1000.0))
			edge_max = maxf(edge_max, terrain.get_height(k * 1000.0, edge))
	_check(edge_max == 0.0, "у края квадрата (31–32 км) рельеф на нуле: шва с равниной нет")
	_check(terrain.get_height(0.0, -45000.0) == 0.0 and terrain.surface_height(0.0, -45000.0) == 0.0,
			"за квадратом (точка назначения сопровождения, 45 км) — равнина на нуле")
	_check(terrain.get_node_or_null("OuterPlain") is MeshInstance3D, "внешняя равнина нарисована")
	_check(terrain.get_node_or_null("Mesh") is MeshInstance3D and (terrain.get_node("Mesh") as MeshInstance3D).material_override != null,
			"у рельефа шейдерный материал")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := terrain.get_world_3d().direct_space_state
	var far := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(3000.0, 500.0, -45000.0), Vector3(3000.0, -500.0, -45000.0)))
	_check(not far.is_empty() and absf((far.position as Vector3).y) < 0.01, "за квадратом есть земля: луч вниз упирается в ноль")
	var inside := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(12000.0, 3000.0, 9000.0), Vector3(12000.0, -100.0, 9000.0)))
	_check(not inside.is_empty() and absf((inside.position as Vector3).y - terrain.surface_height(12000.0, 9000.0)) < 0.5,
			"внутри квадрата луч упирается в рельеф, а не в землю под ним")
	terrain.queue_free()


func _noise_test() -> void:
	print("\n== Шум леса и воды")
	var text := FileAccess.get_file_as_string(SHADER_INCLUDE)
	var expected := {
		"FOREST_SCALE": WorldNoise.FOREST_SCALE, "FOREST_THRESHOLD": WorldNoise.FOREST_THRESHOLD,
		"FOREST_MAX_HEIGHT": WorldNoise.FOREST_MAX_HEIGHT, "FOREST_MIN_NORMAL_Y": WorldNoise.FOREST_MIN_NORMAL_Y,
		"LAKE_SCALE": WorldNoise.LAKE_SCALE, "LAKE_THRESHOLD": WorldNoise.LAKE_THRESHOLD,
		"RIVER_SCALE": WorldNoise.RIVER_SCALE, "RIVER_WIDTH": WorldNoise.RIVER_WIDTH,
		"WATER_MAX_HEIGHT": WorldNoise.WATER_MAX_HEIGHT,
	}
	var mismatched: Array[String] = []
	for key: String in expected:
		var regex := RegEx.create_from_string("const float %s = ([0-9.]+);" % key)
		var found := regex.search(text)
		if found == null or absf(found.get_string(1).to_float() - float(expected[key])) > 0.000001:
			mismatched.append(key)
	_check(mismatched.is_empty(), "постоянные шума в шейдере и в WorldNoise совпадают %s" % [mismatched])
	_check(text.contains("uint(ix + 65536) * 374761393u + uint(iy + 65536) * 668265263u") and text.contains("1274126177u"),
			"хеш в шейдере тот же, что в WorldNoise")
	var first := WorldNoise.hash_cell(3, -7)
	_check(first == WorldNoise.hash_cell(3, -7) and first >= 0.0 and first < 1.0 and first != WorldNoise.hash_cell(-7, 3),
			"хеш повторяется, лежит в 0..1 и зависит от порядка координат")
	var low := 1.0
	var high := 0.0
	for i in 200:
		var value := WorldNoise.fbm(Vector2(i * 0.37, i * 0.11), 4)
		low = minf(low, value)
		high = maxf(high, value)
	_check(low >= 0.0 and high <= 1.0 and high - low > 0.3, "шум в пределах 0..1 и меняется (%.2f..%.2f)" % [low, high])


func _clearing_test() -> void:
	print("\n== Поляны и площадки")
	var terrain := TestTerrain.new()
	add_child(terrain)
	var forest := _find(terrain, func(x: float, z: float) -> bool: return terrain.is_forest(x, z))
	var water := _find(terrain, func(x: float, z: float) -> bool: return terrain.is_water(x, z))
	_check(forest != Vector2.INF and water != Vector2.INF, "на карте есть лес (%s) и вода (%s)" % [forest, water])
	var counts := _shares(terrain)
	_check(counts.x > 0.1 and counts.x < 0.45 and counts.y > 0.05 and counts.y < 0.35,
			"лес занимает %.0f %%, вода %.0f %% карты" % [counts.x * 100.0, counts.y * 100.0])
	terrain.add_clearing(forest, 300.0)
	terrain.add_clearing(water, 300.0)
	_check(not terrain.is_forest(forest.x, forest.y) and not terrain.is_water(water.x, water.y), "на поляне нет ни леса, ни воды")
	terrain.add_clearing(forest, 300.0)
	_check(terrain.clearings.size() == 2, "повторная поляна на том же месте не добавляется")
	terrain.add_pad(Vector2(5000.0, 5000.0), Vector2(100.0, 50.0))
	_check(terrain.in_clearing(5090.0, 5040.0) and not terrain.in_clearing(5110.0, 5000.0), "площадка — прямоугольник по половинам размеров")
	terrain.queue_free()


func _forest_test() -> void:
	print("\n== Деревья")
	var terrain := TestTerrain.new()
	add_child(terrain)
	var forest := Forest.new()
	forest.terrain = terrain
	add_child(forest)
	var spot := _find(terrain, func(x: float, z: float) -> bool: return terrain.is_forest(x, z))
	var key := Vector2i(floori(spot.x / Forest.CHUNK_SIZE), floori(spot.y / Forest.CHUNK_SIZE))
	var trees := forest.plant_now(key)
	var on_forest := 0
	var on_surface := 0
	var conifers := 0
	for tree in trees:
		if terrain.is_forest(tree.x, tree.z):
			on_forest += 1
		if absf(tree.y - terrain.surface_height(tree.x, tree.z)) < 0.01:
			on_surface += 1
		if tree.w > 0.5:
			conifers += 1
	_check(trees.size() > 50, "в лесном участке %s деревьев: %d" % [key, trees.size()])
	_check(on_forest == trees.size() and on_surface == trees.size(), "все деревья на нарисованном лесе и на поверхности рельефа")
	_check(conifers > 0 and conifers < trees.size(), "есть и хвойные (%d), и лиственные (%d)" % [conifers, trees.size() - conifers])
	_check(forest.plant_now(key) == trees, "посадка повторяется один в один")
	terrain.add_clearing(spot, 400.0)
	var after := forest.plant_now(key)
	var inside := 0
	for tree in after:
		if Vector2(tree.x, tree.z).distance_to(spot) < 400.0:
			inside += 1
	_check(after.size() < trees.size() and inside == 0, "на поляне деревьев нет (было %d, стало %d)" % [trees.size(), after.size()])
	await get_tree().process_frame
	_check(forest.chunk_count() == 0, "в headless участки с деревьями не строятся")
	forest.queue_free()
	terrain.queue_free()


func _props_test() -> void:
	print("\n== Постройки")
	var terrain := TestTerrain.new()
	add_child(terrain)
	var airfield := GroundBase.airfield(terrain, Vector2.ZERO)
	add_child(airfield)
	_check(airfield.get_child_count() >= 15, "у аэродрома ангары, вышка, баки, стоянка: %d тел" % airfield.get_child_count())
	_check(terrain.in_clearing(0.0, 1500.0) and not terrain.is_forest(0.0, 0.0) and not terrain.is_water(0.0, 0.0),
			"полоса на поляне, без леса и воды")
	_check(terrain.pads.size() == 2, "рулёжка и стоянка — бетонные площадки")
	var slope := Vector2.INF
	for i in range(-25, 26):
		for j in range(-25, 26):
			var x := i * 1000.0
			var z := j * 1000.0
			var n := terrain.get_normal(x, z)
			if n.y < 0.9 and n.y > 0.75 and terrain.get_height(x, z) > 100.0:
				slope = Vector2(x, z)
				break
		if slope != Vector2.INF:
			break
	var depot := GroundBase.depot(terrain, slope)
	add_child(depot)
	var floating := 0
	for child in depot.get_children():
		var mesh := child as MeshInstance3D
		# Крыша ангара лежит на стенах, её низ — не основание.
		if absf(mesh.global_transform.basis.y.normalized().y) < 0.9:
			continue
		var box := mesh.get_aabb()
		var bottom := mesh.global_transform * Vector3(0.0, box.position.y, 0.0)
		if bottom.y > terrain.surface_height(bottom.x, bottom.z) + 0.5:
			floating += 1
	_check(slope != Vector2.INF and depot.get_child_count() >= 10, "база на склоне %s: %d тел" % [slope, depot.get_child_count()])
	_check(floating == 0, "постройки не висят над склоном (висят: %d)" % floating)
	terrain.queue_free()
	airfield.queue_free()
	depot.queue_free()


func _missions_test() -> void:
	print("\n== Базы в заданиях")
	var defense := _start(&"defense_airfield")
	await get_tree().process_frame
	_check(_count(defense, "Depot") == 1 and _count(defense, "Airfield") == 1, "оборона аэродрома: база у объекта и аэродром в центре")
	var clouds := defense.get_node_or_null("Clouds")
	_check(clouds != null and clouds.get_child_count() == 0, "в headless облака не строятся")
	defense.queue_free()
	var ring := _start(&"defense_ring")
	await get_tree().process_frame
	_check(_count(ring, "Depot") == 0, "кольцо обороны: объект в центре — это сам аэродром, второй базы нет")
	ring.queue_free()
	var escort := _start(&"escort_breakthrough")
	await get_tree().process_frame
	_check(_count(escort, "Depot") == 1, "сопровождение: база в точке назначения (45 км, за квадратом рельефа)")
	escort.queue_free()
	var bombing := _start(&"range_bombing")
	await get_tree().process_frame
	var terrain := bombing.get("_terrain") as TestTerrain
	var clean := 0
	var targets := 0
	for child in bombing.get_children():
		if child is GroundTarget:
			targets += 1
			var at := (child as Node3D).global_position
			if not terrain.is_forest(at.x, at.z) and not terrain.is_water(at.x, at.z):
				clean += 1
	_check(targets > 0 and clean == targets, "наземные мишени на полянах: без леса и воды (%d из %d)" % [clean, targets])
	bombing.queue_free()
	await get_tree().process_frame


# --- Помощники ---

func _start(mission_id: StringName) -> MissionFlight:
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": mission_id, "auto_advance": false})
	add_child(scene)
	return scene


func _count(scene: Node, prefix: String) -> int:
	var total := 0
	for child in scene.get_children():
		if child is GroundBase and String(child.name).begins_with(prefix):
			total += 1
	return total


## Первая точка сетки 1 км (в пределах 25 км), где условие выполняется.
func _find(_terrain: TestTerrain, condition: Callable) -> Vector2:
	for i in range(-25, 26):
		for j in range(-25, 26):
			var at := Vector2(i * 1000.0 + 250.0, j * 1000.0 + 250.0)
			if at.length() > 5000.0 and condition.call(at.x, at.y):
				return at
	return Vector2.INF


## Доля леса (x) и воды (y) на сетке 1 км в пределах 30 км.
func _shares(terrain: TestTerrain) -> Vector2:
	var forest := 0
	var water := 0
	var total := 0
	for i in range(-30, 31):
		for j in range(-30, 31):
			total += 1
			if terrain.is_forest(i * 1000.0, j * 1000.0):
				forest += 1
			if terrain.is_water(i * 1000.0, j * 1000.0):
				water += 1
	return Vector2(forest, water) / float(total)
