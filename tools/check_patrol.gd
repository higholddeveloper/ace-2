extends Node
## Проверка заданий на патрулирование без графики: задания загружаются, маршрут собирается из
## описания (кольца поперёк курса), противники появляются у своих точек маршрута, задание
## выполнено только когда пройдены все точки и сбиты все. Самолёт игрока переносится от точки
## к точке, чтобы не ждать перелётов. Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_patrol.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_definitions_test()
	await _route_test()
	await _route_first_test()
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


# --- Проверки ---

func _definitions_test() -> void:
	print("\n== Описания заданий")
	var border := ContentRegistry.get_definition(&"missions", &"patrol_border") as MissionDefinition
	var far := ContentRegistry.get_definition(&"missions", &"patrol_far_line") as MissionDefinition
	_check(border != null and border.kind == MissionDefinition.Kind.PATROL and border.route_points.size() == 5
			and border.required_hits() == 5, "patrol_border: 5 точек, 5 противников")
	_check(far != null and far.route_points.size() == 6 and far.required_hits() == 5, "patrol_far_line: 6 точек, 5 противников")
	var bare := MissionDefinition.new()
	bare.id = &"bare"
	bare.display_name = "x"
	bare.briefing = "x"
	bare.kind = MissionDefinition.Kind.PATROL
	var late := EnemySpawn.new()
	late.aircraft_id = &"wasp_w1"
	late.pilot_id = &"cadet"
	late.trigger_point = 3
	bare.enemies = [late]
	var problems := bare.validate()
	_check(problems.size() >= 2, "патрулирование без маршрута и с точкой вне маршрута не проходит проверку (%d)" % problems.size())


## Точки по порядку, противники у точек 2 и 4, последней точкой задание завершается.
func _route_test() -> void:
	print("\n== Задание patrol_border: маршрут, противники у точек, победа")
	var scene := _start(&"patrol_border")
	await _frames(5)
	var runner := scene.runner
	var route := scene.route
	_check(route != null and route.point_count() == 5 and route.active() == route.points[0], "маршрут из 5 точек, активна первая")
	_check(is_equal_approx(route.points[1].facing_yaw_deg, -45.0), "кольцо второй точки поперёк курса (%.0f°)" % route.points[1].facing_yaw_deg)
	_check(scene.enemies.is_empty(), "в начале противников нет")
	_check(runner.objective_text() == "ТОЧКИ  0/5   ПРОТИВНИК  0/5", "задача «%s»" % runner.objective_text())

	await _fly_through(scene, 0)
	await _fly_through(scene, 1)
	_check(runner.route_reached == 2 and scene.enemies.size() == 2, "после второй точки — пара противников (%d)" % scene.enemies.size())
	var pilot := scene.enemies[0].get_node("AiPilot") as AiPilotSource
	_check(pilot.target == _player_of(scene).trackable, "пара атакует игрока")
	_kill_all(scene)
	await _frames(3)
	_check(runner.is_running() and runner.hits == 2, "пара сбита, задание идёт: %s" % runner.objective_text())

	await _fly_through(scene, 2)
	await _fly_through(scene, 3)
	_check(scene.enemies.filter(func(enemy: Aircraft) -> bool: return enemy.alive).size() == 3,
			"после четвёртой точки — ещё трое")
	var transit := scene.enemies.filter(func(enemy: Aircraft) -> bool:
		return (enemy.get_node("AiPilot") as AiPilotSource).task == AiPilotSource.Task.TRANSIT)
	_check(transit.size() == 2, "двое нарушителей летят по маршруту, не в бой")
	_kill_all(scene)
	await _frames(3)
	_check(runner.is_running() and runner.hits == 5, "все сбиты, но маршрут не пройден — задание идёт")
	await _fly_through(scene, 4)
	_check(runner.state == MissionRunner.State.SUCCESS, "последняя точка — задание выполнено")
	_check(int(GameSession.results.get("route_reached", 0)) == 5 and int(GameSession.results.get("route_total", 0)) == 5,
			"в итогах маршрут 5/5")
	scene.queue_free()
	await _frames(5)


## Маршрут пройден раньше, чем сбиты все: задание ждёт последнего.
func _route_first_test() -> void:
	print("\n== Маршрут пройден, противник ещё в небе")
	var scene := _start(&"patrol_border")
	await _frames(5)
	var runner := scene.runner
	for index in 5:
		await _fly_through(scene, index)
	_check(runner.route_reached == 5 and runner.is_running(), "все точки пройдены, задание идёт: %s" % runner.objective_text())
	_check(scene.enemies.size() == 5, "все пять противников в небе")
	_kill_all(scene)
	await _frames(3)
	_check(runner.state == MissionRunner.State.SUCCESS, "последний сбит — задание выполнено")
	scene.queue_free()
	await _frames(5)


# --- Помощники ---

func _start(mission_id: StringName) -> MissionFlight:
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": mission_id, "auto_advance": false})
	add_child(scene)
	return scene


## Переносит игрока на 1 км перед точкой index, курсом на неё, и ждёт пролёта.
func _fly_through(scene: MissionFlight, index: int) -> void:
	var player := _player_of(scene)
	var point := scene.route.points[index].global_position
	var heading := deg_to_rad(-scene.route.points[index].facing_yaw_deg)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var basis := Basis(Vector3.UP, -heading)
	player.launch(Transform3D(basis, point - forward * 1000.0), 250.0, 0.7)
	await _wait_until(func() -> bool: return scene.route.reached_count() > index, 10.0)


func _kill_all(scene: MissionFlight) -> void:
	var player := _player_of(scene)
	for enemy in scene.enemies:
		if enemy.alive:
			enemy.damage_model.take_damage(INF, player)


func _player_of(scene: MissionFlight) -> Aircraft:
	for child in scene.get_children():
		if child is Aircraft and (child as Aircraft).is_player:
			return child
	return null


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait_until(condition: Callable, limit: float) -> float:
	var elapsed := 0.0
	while elapsed < limit and not condition.call():
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
	return elapsed
