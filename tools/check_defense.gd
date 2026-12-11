extends Node
## Проверка заданий на защиту зоны без графики: задания загружаются, волны появляются по времени,
## прорыв штурмовика отнимает прочность объекта, а не проваливает задание сразу; отбомбившийся
## уходит домой, сбить его — только очки; без прочности — «ОБЪЕКТ РАЗРУШЕН»; все волны отражены
## при целом объекте — победа с бонусом за прочность. Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_defense.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_definitions_test()
	await _runner_test()
	await _waves_test()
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
	var airfield := ContentRegistry.get_definition(&"missions", &"defense_airfield") as MissionDefinition
	var ring := ContentRegistry.get_definition(&"missions", &"defense_ring") as MissionDefinition
	_check(airfield != null and airfield.is_defense() and not airfield.is_duel() and airfield.validate().is_empty(),
			"defense_airfield: защита зоны, без замечаний")
	_check(ring != null and ring.is_defense() and ring.validate().is_empty(), "defense_ring: защита зоны, без замечаний")
	if airfield == null or ring == null:
		return
	_check(airfield.wave_delays() == [0.0, 70.0, 160.0] and airfield.required_hits() == 10 and airfield.breach_limit() == 3,
			"defense_airfield: 3 волны, 10 противников, объект выдержит 2 прорыва")
	_check(ring.wave_delays().size() == 4 and ring.required_hits() == 11 and ring.breach_limit() == 2,
			"defense_ring: 4 волны, 11 противников, объект выдержит 1 прорыв")
	var intercept := ContentRegistry.get_definition(&"missions", &"intercept_strike") as MissionDefinition
	_check(intercept != null and intercept.breach_limit() == 1, "перехват: первый прорыв — провал, как раньше")
	var bare := MissionDefinition.new()
	bare.id = &"bare"
	bare.display_name = "x"
	bare.briefing = "x"
	bare.kind = MissionDefinition.Kind.DEFENSE
	bare.zone_strength = 0
	var fighter := EnemySpawn.new()
	fighter.aircraft_id = &"wasp_w1"
	fighter.pilot_id = &"cadet"
	bare.enemies = [fighter]
	var problems := bare.validate()
	_check(problems.size() >= 3, "защита без объекта, без TRANSIT и без прочности не проходит проверку (%d замечаний)" % problems.size())


func _runner_test() -> void:
	print("\n== Счёт: прорывы, волны, очки")
	var mission := ContentRegistry.get_definition(&"missions", &"defense_airfield") as MissionDefinition
	var runner := MissionRunner.new()
	add_child(runner)
	runner.start(mission)
	_check(runner.objective_text() == "ОБЪЕКТ  3/3   ВОЛНА  1/3   СБИТО  0/10", "задача «%s»" % runner.objective_text())
	runner.elapsed = 75.0
	_check(runner.wave() == 2, "на 75-й секунде идёт вторая волна")
	runner.elapsed = 10.0
	runner.register_breach()
	_check(runner.is_running() and runner.breaches == 1 and is_equal_approx(runner.zone_fraction(), 2.0 / 3.0),
			"первый прорыв: прочность 2/3, задание идёт")
	for i in 8:
		runner.register_hit()
	_check(runner.is_running(), "сбито 8, один прорвался, один ещё в небе — задание идёт")
	runner.register_breach()
	_check(runner.state == MissionRunner.State.SUCCESS, "последний прорвался, объект цел — волны отражены")
	var results := runner.results()
	_check(int(results.get("points_zone", 0)) == 200 and int(results.get("zone_strength", 0)) == 1,
			"очки за объект: 1/3 прочности = 200 (%s)" % results.get("points_zone"))
	_check(int(results.get("score", 0)) == 8 * 250 + int(runner.time_left()) + 200,
			"итог: сбитые + время + объект (%s)" % results.get("score"))
	_check(MissionRunner.score_for(mission, 10, 100.0, true, 0.0, 1.0) == 10 * 250 + 100 + 600,
			"целый объект — 600 очков сверху")

	runner.start(mission)
	for i in 3:
		runner.register_breach()
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ZONE_DESTROYED,
			"три прорыва — объект разрушен")
	_check(MissionRunner.fail_reason_text(runner.fail_reason) == "ОБЪЕКТ РАЗРУШЕН" and runner.zone_points() == 0,
			"причина провала понятна, очков за объект нет")
	runner.queue_free()
	await _frames(2)


func _waves_test() -> void:
	print("\n== Задание defense_airfield: волны по времени")
	var scene := _start(&"defense_airfield")
	await _frames(5)
	var runner := scene.runner
	_check(scene.enemies.size() == 3, "в начале — первая волна из трёх штурмовиков")
	var zones := scene.map_zones().filter(func(zone: MapZone) -> bool: return zone.kind == MapZone.Kind.PROTECTED)
	_check(zones.size() == 1 and zones[0].center == Vector2(0, 6000), "аэродром на карте")
	await _wait_until(func() -> bool: return scene.enemies.size() > 3, 75.0)
	_check(scene.enemies.size() == 6 and runner.elapsed > 69.0, "на 70-й секунде пришла вторая волна (%d в небе)" % scene.enemies.size())
	var fighters := scene.enemies.filter(func(enemy: Aircraft) -> bool:
		return (enemy.get_node("AiPilot") as AiPilotSource).task == AiPilotSource.Task.FIGHT)
	_check(fighters.size() == 1 and (fighters[0].get_node("AiPilot") as AiPilotSource).target == _player_of(scene).trackable,
			"во второй волне истребитель прикрытия, он идёт на игрока")
	_check(runner.objective_text().contains("ВОЛНА  2/3"), "задача «%s»" % runner.objective_text())
	scene.queue_free()
	await _frames(5)


func _breach_test() -> void:
	print("\n== Задание defense_airfield: штурмовик прорвался и уходит")
	var scene := _start(&"defense_airfield")
	await _frames(5)
	var runner := scene.runner
	var bomber := scene.enemies[0]
	var pilot := bomber.get_node("AiPilot") as AiPilotSource
	var home := (runner.definition.enemies[0] as EnemySpawn).position
	# Сразу к аэродрому: 5 км до центра, 2.5 км до края зоны.
	bomber.launch(Transform3D(Basis(Vector3.UP, PI), Vector3(-500.0, 2500.0, 1000.0)), 210.0, 0.85)
	var elapsed := await _wait_until(func() -> bool: return runner.breaches > 0, 40.0)
	print("  прорыв через %.1f с: %s" % [elapsed, runner.objective_text()])
	_check(runner.breaches == 1 and runner.is_running(), "прорыв засчитан, задание идёт")
	_check(runner.objective_text().begins_with("ОБЪЕКТ  2/3"), "прочность объекта 2/3")
	_check(bomber.has_meta(MissionFlight.SPENT_META) and not pilot.arrived and pilot.destination == home,
			"отбомбившийся штурмовик разворачивается домой")
	# Разворот плавный, как весь полёт по маршруту: догнать его успеваешь.
	await _frames(Engine.physics_ticks_per_second * 25)
	var to_home := Vector2(home.x - bomber.global_position.x, home.z - bomber.global_position.z)
	var forward := -bomber.global_transform.basis.z
	_check(Vector2(forward.x, forward.z).normalized().dot(to_home.normalized()) > 0.5, "через 25 с он летит к дому")

	bomber.damage_model.take_damage(INF, _player_of(scene))
	await _frames(3)
	_check(runner.hits == 0 and runner.bonus_hits == 1 and runner.is_running(), "сбитый после прорыва — только очки")

	# Второй штурмовик прорвался и долетел домой — исчезает со сцены и с радара.
	var second := scene.enemies[1]
	second.launch(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 2700.0, 1500.0)), 210.0, 0.85)
	await _wait_until(func() -> bool: return runner.breaches > 1, 40.0)
	_check(runner.breaches == 2 and runner.is_running(), "второй прорыв: прочность 1/3, задание идёт")
	var second_home := (runner.definition.enemies[1] as EnemySpawn).position
	second.launch(Transform3D(Basis.IDENTITY, second_home + Vector3(0.0, 0.0, 2500.0)), 210.0, 0.85)
	var second_id := second.get_instance_id()
	var gone := func() -> bool:
		return scene.enemies.all(func(enemy: Aircraft) -> bool: return enemy.get_instance_id() != second_id)
	await _wait_until(gone, 20.0)
	_check(gone.call(), "дошёл домой — убран со сцены")

	var third := scene.enemies.filter(func(enemy: Aircraft) -> bool: return enemy.alive and not enemy.has_meta(MissionFlight.SPENT_META))
	_check(third.size() == 1, "в небе последний штурмовик первой волны")
	if third.size() == 1:
		(third[0] as Aircraft).launch(Transform3D(Basis(Vector3.UP, PI), Vector3(500.0, 2500.0, 1000.0)), 210.0, 0.85)
		await _wait_until(func() -> bool: return not runner.is_running(), 40.0)
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ZONE_DESTROYED,
			"третий прорыв — объект разрушен, задание провалено")
	scene.queue_free()
	await _frames(5)


# --- Помощники ---

func _start(mission_id: StringName) -> MissionFlight:
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": mission_id, "auto_advance": false})
	add_child(scene)
	return scene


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
