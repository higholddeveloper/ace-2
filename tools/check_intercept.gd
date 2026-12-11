extends Node
## Проверка заданий на перехват без графики: задания загружаются, штурмовики (задача TRANSIT)
## летят к охраняемому объекту на своей высоте и в бой не вступают, прикрытие атакует игрока,
## объект виден на карте; все цели сбиты — победа, прикрытие даёт только очки; штурмовик
## дошёл до объекта — провал. Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_intercept.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_definitions_test()
	await _escort_scene_test()
	await _breach_test()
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
	var strike := ContentRegistry.get_definition(&"missions", &"intercept_strike") as MissionDefinition
	var escort := ContentRegistry.get_definition(&"missions", &"intercept_escort") as MissionDefinition
	_check(strike != null and strike.kind == MissionDefinition.Kind.INTERCEPT and not strike.is_duel(),
			"intercept_strike: перехват, в общем списке заданий")
	_check(strike != null and strike.required_hits() == 3 and strike.has_protected_zone(),
			"intercept_strike: три цели и охраняемый объект")
	_check(escort != null and escort.enemies.size() == 3 and escort.required_hits() == 2,
			"intercept_escort: три самолёта, сбить обязательно два")
	var bare := MissionDefinition.new()
	bare.id = &"bare"
	bare.display_name = "x"
	bare.briefing = "x"
	bare.kind = MissionDefinition.Kind.INTERCEPT
	var fighter := EnemySpawn.new()
	fighter.aircraft_id = &"wasp_w1"
	fighter.pilot_id = &"cadet"
	bare.enemies = [fighter]
	var problems := bare.validate()
	_check(problems.size() >= 2, "перехват без объекта и без TRANSIT не проходит проверку (%d замечаний)" % problems.size())


func _escort_scene_test() -> void:
	print("\n== Задание intercept_escort: сборка, полёт к объекту, победа")
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"intercept_escort", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var player := _player_of(scene)
	var runner := scene.runner
	_check(scene.enemies.size() == 3 and player != null, "в сцене три вражеских самолёта")
	if scene.enemies.size() != 3 or player == null:
		scene.queue_free()
		await _frames(3)
		return
	var bombers: Array[Aircraft] = []
	var escort: Aircraft = null
	for enemy in scene.enemies:
		var pilot := enemy.get_node("AiPilot") as AiPilotSource
		if pilot.task == AiPilotSource.Task.TRANSIT:
			bombers.append(enemy)
		else:
			escort = enemy
	_check(bombers.size() == 2 and escort != null, "два штурмовика с задачей TRANSIT и одно прикрытие")
	var escort_pilot := escort.get_node("AiPilot") as AiPilotSource
	_check(escort_pilot.target == player.trackable, "прикрытие нацелено на игрока")
	var zones := scene.map_zones().filter(func(zone: MapZone) -> bool: return zone.kind == MapZone.Kind.PROTECTED)
	_check(zones.size() == 1 and zones[0].is_active() and zones[0].center == Vector2(0, 12000),
			"охраняемый объект на карте")
	_check(runner.objective_text() == "ПЕРЕХВАТ  0/2", "задача «%s»" % runner.objective_text())

	var target := Vector2(0.0, 12000.0)
	var start_gap := _flat_distance(bombers[0], target)
	var start_altitude := bombers[0].global_position.y
	var escort_gap := escort.global_position.distance_to(player.global_position)
	await _frames(Engine.physics_ticks_per_second * 20)
	var gap := _flat_distance(bombers[0], target)
	var pilot0 := bombers[0].get_node("AiPilot") as AiPilotSource
	print("  штурмовик: до объекта %.0f → %.0f м, высота %.0f → %.0f м, режим %s; прикрытие: до игрока %.0f → %.0f м" % [
			start_gap, gap, start_altitude, bombers[0].global_position.y, AiPilotSource.State.keys()[pilot0.state],
			escort_gap, escort.global_position.distance_to(player.global_position)])
	_check(gap < start_gap - 3000.0, "штурмовик идёт к объекту")
	_check(absf(bombers[0].global_position.y - start_altitude) < 300.0, "штурмовик держит высоту")
	_check(pilot0.state == AiPilotSource.State.TRANSIT and not bombers[0].control_input.fire_gun,
			"штурмовик в бой не вступает")
	_check(escort.global_position.distance_to(player.global_position) < escort_gap - 3000.0, "прикрытие идёт на игрока")

	escort.damage_model.take_damage(INF, player)
	await _frames(3)
	_check(runner.state == MissionRunner.State.RUNNING and runner.hits == 0 and runner.bonus_hits == 1,
			"сбитое прикрытие — очки, но задание продолжается")
	for bomber in bombers:
		bomber.damage_model.take_damage(INF, player)
	await _frames(3)
	_check(runner.state == MissionRunner.State.SUCCESS, "оба штурмовика сбиты — задание выполнено")
	var results := GameSession.results
	_check(int(results.get("bonus_hits", 0)) == 1 and int(results.get("points_targets", 0)) == 3 * 400,
			"очки за три сбитых, включая прикрытие (%s)" % results.get("points_targets"))
	scene.queue_free()
	await _frames(5)


func _breach_test() -> void:
	print("\n== Задание intercept_strike: штурмовик доходит до объекта")
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"intercept_strike", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var runner := scene.runner
	var bomber := scene.enemies[0]
	# Сразу к объекту: 6 км до центра, 3.5 км до края зоны.
	bomber.launch(Transform3D(Basis(Vector3.UP, PI), Vector3(-600.0, 2500.0, 6000.0)), 210.0, 0.85)
	var elapsed := await _wait_until(func() -> bool: return runner.state != MissionRunner.State.RUNNING, 60.0)
	print("  задание закончилось через %.1f с: %s, %s" % [elapsed, MissionRunner.State.keys()[runner.state],
			MissionRunner.fail_reason_text(runner.fail_reason)])
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.BREACHED,
			"штурмовик дошёл до объекта — задание провалено")
	_check(elapsed > 10.0 and elapsed < 30.0, "провал засчитан у края зоны, а не сразу")
	_check(MissionRunner.fail_reason_text(runner.fail_reason) == "ЦЕЛЬ ДОШЛА ДО ОБЪЕКТА", "причина провала понятна")
	scene.queue_free()
	await _frames(5)


# --- Помощники ---

func _flat_distance(aircraft: Aircraft, point: Vector2) -> float:
	return Vector2(aircraft.global_position.x, aircraft.global_position.z).distance_to(point)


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
