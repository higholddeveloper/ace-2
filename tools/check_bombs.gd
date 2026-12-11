extends Node
## Проверка бомб без графики: данные, переключение ВОЗДУХ/ЗЕМЛЯ, загрузка задания,
## точность прицела (расчётная точка падения совпадает с настоящей), разрушение наземной
## мишени и задание «Наземные мишени» целиком.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_bombs.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")
## Допуск совпадения прицела с настоящей точкой падения, м.
const IMPACT_TOLERANCE := 3.0

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_check_definitions()
	_check_trajectory()
	await _check_bombing_scene()
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check_definitions() -> void:
	print("\n== Данные")
	var bomb := ContentRegistry.get_definition(&"weapons", &"heavy_drop") as WeaponDefinition
	_check(bomb != null and bomb.is_bomb() and not bomb.is_tracking(), "бомба heavy_drop загружена, это бомба, не снаряд")
	if bomb != null:
		_check(bomb.validate().is_empty(), "heavy_drop проходит validate() %s" % [bomb.validate()])
	var broken := WeaponDefinition.new()
	broken.id = &"broken_bomb"
	broken.display_name = "Сломанная"
	broken.category = WeaponDefinition.Category.BOMB
	broken.mass = 0.0
	broken.blast_radius = 0.0
	_check(broken.validate().size() >= 2, "бомба без массы и радиуса даёт ошибки (%d)" % broken.validate().size())
	var mission := ContentRegistry.get_definition(&"missions", &"range_bombing") as MissionDefinition
	_check(mission != null, "задание range_bombing загружено")
	if mission != null:
		_check(mission.validate().is_empty(), "range_bombing проходит validate() %s" % [mission.validate()])
		_check(mission.target_count() == 4 and mission.required_hits() == 4, "4 наземные мишени, нужны все")
		_check(mission.loadout.size() == 6, "своя загрузка: 6 точек подвески")


func _check_trajectory() -> void:
	print("\n== Траектория")
	var start := Vector3(0.0, 500.0, 0.0)
	var velocity := Vector3(0.0, 0.0, -200.0)
	var fall_time := sqrt(2.0 * 500.0 / Units.G0)
	var point := Bomb.position_at(start, velocity, fall_time)
	_check(absf(point.y) < 0.01 and absf(point.z + 200.0 * fall_time) < 0.01,
			"с 500 м на 200 м/с бомба падает через %.1f с в %.0f м впереди" % [fall_time, 200.0 * fall_time])


func _check_bombing_scene() -> void:
	print("\n== Сцена задания range_bombing")
	var scene := MISSION_FLIGHT.instantiate()
	scene.call(&"setup", {"mission_id": &"range_bombing", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var stage := scene as FlightStage
	var runner := get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner
	var aircraft: Aircraft = null
	var targets: Array[GroundTarget] = []
	for child in scene.get_children():
		if child is Aircraft:
			aircraft = child
		elif child is GroundTarget:
			targets.append(child)
	_check(runner != null and runner.is_running(), "задание идёт")
	_check(targets.size() == 4, "в сцене 4 наземные мишени (%d)" % targets.size())
	if aircraft == null or targets.size() != 4 or runner == null:
		_check(false, "сцена собрана")
		scene.queue_free()
		return
	var zones := stage.map_zones()
	_check(zones.size() == 4 and zones.all(func(zone: MapZone) -> bool: return zone.kind == MapZone.Kind.POINT and zone.is_active()),
			"карта: 4 активные точки наземных мишеней")
	var target_height := stage.ground_height(Vector2(targets[0].global_position.x, targets[0].global_position.z))
	_check(absf(targets[0].global_position.y - target_height) < 0.01, "мишень стоит на рельефе")
	_check(TargetRegistry.find(aircraft).all().all(func(candidate: Trackable) -> bool: return not (candidate.body is GroundTarget)),
			"наземные мишени не попадают в список целей радара")

	# Переключение и загрузка.
	var weapons := aircraft.weapon_system
	_check(weapons.count_of(ContentRegistry.get_definition(&"weapons", &"heavy_drop")) == 4 and weapons.bomb_count() == 4,
			"загрузка задания: 4 бомбы")
	_check(weapons.available_types().size() == 2, "на подвеске два типа: снаряд и бомба")
	_check(weapons.mode() == WeaponSystem.Mode.AIR and weapons.selected_projectile() != null, "сначала режим ВОЗДУХ, выбран снаряд")
	aircraft.control_input.pulse(ControlInput.WEAPON_NEXT)
	await _frames(2)
	_check(weapons.mode() == WeaponSystem.Mode.GROUND and weapons.selected_bomb() != null and weapons.selected_projectile() == null,
			"X: режим ЗЕМЛЯ, выбрана бомба, захват не нужен")
	_check(not weapons.predict_bomb_impact().is_empty(), "прицел даёт точку падения")

	# Точность прицела: сброс над равниной у аэродрома.
	await _place(aircraft, Vector3(0.0, 600.0, 1500.0), Vector3(0.0, 0.0, -180.0))
	var predicted := weapons.predict_bomb_impact()
	var impacts: Array[Vector3] = []
	var on_impact := func(at: Vector3, kind: StringName) -> void:
		if kind == &"bomb":
			impacts.append(at)
	EventBus.impact.connect(on_impact)
	aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
	await _frames(2)
	_check(weapons.bomb_count() == 3, "Enter: бомба сброшена без захвата, осталось 3")
	await _seconds(float(predicted.get("time", 0.0)) + 1.0)
	_check(impacts.size() == 1, "бомба упала и сработала")
	if impacts.size() == 1 and not predicted.is_empty():
		var miss: float = (impacts[0] - (predicted["point"] as Vector3)).length()
		_check(miss < IMPACT_TOLERANCE, "прицел точен: промах %.2f м (допуск %.0f м)" % [miss, IMPACT_TOLERANCE])

	# Прицельный сброс на каждую мишень: самолёт ставим так, чтобы точка падения легла на мишень.
	for target in targets:
		if not is_instance_valid(target):
			continue
		if weapons.bomb_count() == 0:
			aircraft.weapon_system.reset()
			aircraft.control_input.pulse(ControlInput.WEAPON_NEXT)
			await _frames(2)
		await _aim_at(aircraft, target.global_position)
		aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
		await _seconds(12.0)
	EventBus.impact.disconnect(on_impact)
	_check(targets.all(func(target: Variant) -> bool: return not is_instance_valid(target)), "бомбы разбили все 4 мишени")
	_check(runner.hits == 4 and runner.state == MissionRunner.State.SUCCESS, "задание выполнено (%d/4)" % runner.hits)
	_check(zones.all(func(zone: MapZone) -> bool: return not zone.is_active()), "карта: все точки отработаны")

	# Переключение назад и сброс загрузки.
	weapons.set_loadout([])
	_check(weapons.bomb_count() == 2 and weapons.count_of(weapons.available_projectiles()[0]) == 4,
			"пустая загрузка возвращает штатную: 4 снаряда и 2 бомбы")
	scene.queue_free()
	await _frames(2)


## Ставит самолёт в горизонтальный полёт и ждёт кадр физики.
func _place(aircraft: Aircraft, at: Vector3, velocity: Vector3) -> void:
	aircraft.global_transform = Transform3D(Basis.looking_at(velocity, Vector3.UP), at)
	aircraft.linear_velocity = velocity
	aircraft.angular_velocity = Vector3.ZERO
	await get_tree().physics_frame


## Подбирает место самолёта, чтобы расчётная точка падения легла на точку on.
func _aim_at(aircraft: Aircraft, on: Vector3) -> void:
	var velocity := Vector3(0.0, 0.0, -180.0)
	var at := on + Vector3(0.0, 700.0, 1700.0)
	for attempt in 4:
		await _place(aircraft, at, velocity)
		var predicted := aircraft.weapon_system.predict_bomb_impact()
		if predicted.is_empty():
			return
		var error: Vector3 = on - (predicted["point"] as Vector3)
		at += Vector3(error.x, 0.0, error.z)
	await _place(aircraft, at, velocity)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(duration: float) -> void:
	await _frames(int(ceil(duration * Engine.physics_ticks_per_second)))
