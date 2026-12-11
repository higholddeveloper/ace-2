extends Node
## Проверка заданий без графики: данные, очки, выполнение, оба провала, сцена задания.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_mission.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_check_definitions()
	_check_score()
	await _check_runner_success()
	await _check_runner_time_out()
	await _check_runner_eliminated()
	_check_map_scale()
	await _check_mission_scene()
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check_definitions() -> void:
	print("\n== Данные заданий")
	var mission := ContentRegistry.get_definition(&"missions", &"range_targets") as MissionDefinition
	_check(mission != null, "задание range_targets загружено из data/missions")
	if mission == null:
		return
	_check(mission.validate().is_empty(), "range_targets проходит validate() %s" % [mission.validate()])
	_check(mission.required_hits() == 4, "нужно сбить 4 мишени (targets_required = 0 — все)")
	_check(ContentRegistry.has_definition(&"aircraft", mission.aircraft_id), "самолёт задания есть в ContentRegistry")

	var broken := MissionDefinition.new()
	broken.id = &"broken"
	broken.display_name = "Сломанное"
	broken.time_limit = 0.0
	broken.targets_required = 3
	var problems := broken.validate()
	_check(problems.size() >= 3, "пустое задание даёт ошибки: брифинг, время, мишени (%d)" % problems.size())


func _check_score() -> void:
	print("\n== Очки")
	var mission := _test_mission(2, 60.0)
	_check(MissionRunner.score_for(mission, 2, 30.5, true) == 2 * 100 + 30 * 2, "выполнено: 2 мишени и 30 с в запасе = 260")
	_check(MissionRunner.score_for(mission, 1, 30.0, false) == 100, "провал: бонус за время не начисляется")
	_check(MissionRunner.score_for(mission, 0, 0.0, false) == 0, "ничего не сбито: 0")


func _check_runner_success() -> void:
	print("\n== Выполнение: все мишени сбиты")
	var runner := _start_runner(_test_mission(2, 60.0))
	var ended: Array[bool] = []
	runner.finished.connect(func(success: bool) -> void: ended.append(success))
	_check(runner.is_running() and runner.objective_text() == "МИШЕНИ  0/2", "задание идёт, счёт 0/2")
	runner.register_hit()
	_check(runner.is_running() and runner.hits == 1, "после первой мишени задание продолжается")
	runner.register_hit()
	_check(runner.state == MissionRunner.State.SUCCESS and ended == [true], "вторая мишень: задание выполнено, сигнал finished(true)")
	runner.register_hit()
	runner.register_eliminated()
	_check(runner.hits == 2 and runner.state == MissionRunner.State.SUCCESS, "после итога события не меняют результат")
	var results := runner.results()
	_check(results["success"] == true and results["hits"] == 2 and results["required"] == 2, "итоги: выполнено, 2 из 2")
	_check(results["score"] == results["points_targets"] + results["points_time"] and results["points_time"] > 0, "итоги: очки = мишени + бонус за время")
	runner.queue_free()
	await get_tree().process_frame


func _check_runner_time_out() -> void:
	print("\n== Провал: время вышло")
	var runner := _start_runner(_test_mission(2, 0.5))
	runner.register_hit()
	await _seconds(0.7)
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.TIME_OUT, "через 0.5 с задание провалено по времени")
	_check(runner.time_left() == 0.0 and is_equal_approx(runner.elapsed, 0.5), "таймер остановился на лимите")
	var results := runner.results()
	_check(results["success"] == false and results["fail_reason"] == "ВРЕМЯ ВЫШЛО" and results["score"] == 100, "итоги: причина и 100 очков без бонуса")
	runner.queue_free()
	await get_tree().process_frame


func _check_runner_eliminated() -> void:
	print("\n== Провал: самолёт выбыл")
	var runner := _start_runner(_test_mission(2, 60.0))
	runner.register_eliminated()
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ELIMINATED, "выбывание самолёта — провал")
	_check(runner.banner_text() == "ЗАДАНИЕ НЕ ВЫПОЛНЕНО" and MissionRunner.fail_reason_text(runner.fail_reason) == "САМОЛЁТ ВЫБЫЛ", "надписи итога")
	runner.queue_free()
	await get_tree().process_frame


## Сцена задания целиком: мишени из данных, счёт попаданий, итог в GameSession.
## Масштаб карты: шаг сетки подбирается так, чтобы половина карты занимала не больше трёх шагов.
func _check_map_scale() -> void:
	print("\n== Масштаб полётной карты")
	_check(PanelMap.step_for(4000.0) == 2000.0, "половина 4 км: сетка 2 км")
	_check(PanelMap.step_for(14000.0) == 5000.0, "половина 14 км: сетка 5 км")
	_check(PanelMap.step_for(25000.0) == 10000.0, "половина 25 км: сетка 10 км")
	_check(PanelMap.step_for(900000.0) == 50000.0, "огромная область: самый крупный шаг")


func _check_mission_scene() -> void:
	print("\n== Сцена задания range_targets")
	var scene := MISSION_FLIGHT.instantiate()
	scene.call(&"setup", {"mission_id": &"range_targets", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var runner := get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner
	_check(runner != null and runner.is_running(), "раннер найден по группе, задание идёт")
	var drones: Array[TargetDrone] = []
	for child in scene.get_children():
		if child is TargetDrone:
			drones.append(child)
	_check(drones.size() == 4, "в сцене 4 мишени по данным задания (%d)" % drones.size())
	_check(GameSession.mission_id == &"range_targets" and GameSession.results.is_empty(), "GameSession: задание записано, итоги очищены")
	if runner == null or drones.size() != 4:
		scene.queue_free()
		return
	var stage := scene as FlightStage
	var zones := stage.map_zones()
	_check(zones.size() == 4 and zones.all(func(zone: MapZone) -> bool: return zone.is_active()),
			"карта: 4 активные зоны мишеней (%d)" % zones.size())
	var orbit := (ContentRegistry.get_definition(&"missions", &"range_targets") as MissionDefinition).drone_orbits[0]
	_check(zones.size() > 0 and zones[0].center == Vector2(orbit.center.x, orbit.center.z) and zones[0].radius == orbit.radius,
			"карта: зона совпадает с орбитой мишени из задания")
	DamageModel.of(drones[0]).take_damage(1000.0)
	await _frames(2)
	_check(not zones[0].is_active() and zones[1].is_active(), "карта: после попадания зона отработана, остальные активны")
	for drone in drones.slice(1):
		DamageModel.of(drone).take_damage(1000.0)
		await _frames(2)
	_check(runner.hits == 4 and runner.state == MissionRunner.State.SUCCESS, "4 сбитые мишени: задание выполнено")
	_check(zones.all(func(zone: MapZone) -> bool: return not zone.is_active()), "карта: все зоны отработаны")
	_check(not GameSession.results.is_empty() and GameSession.results["success"] == true, "итоги переданы в GameSession.results")
	var aircraft: Aircraft = null
	for child in scene.get_children():
		if child is Aircraft:
			aircraft = child
	_check(aircraft != null and aircraft.alive, "самолёт игрока в строю")
	scene.queue_free()
	await _frames(2)

	print("\n== Сцена задания: самолёт выбыл")
	scene = MISSION_FLIGHT.instantiate()
	scene.call(&"setup", {"mission_id": &"range_targets", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	runner = get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner
	aircraft = null
	for child in scene.get_children():
		if child is Aircraft:
			aircraft = child
	if aircraft == null or runner == null:
		_check(false, "сцена собрана")
		scene.queue_free()
		return
	DamageModel.of(aircraft).take_damage(100000.0)
	await _frames(2)
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ELIMINATED, "выбывание самолёта в сцене — провал задания")
	await _seconds(FlightStage.RESPAWN_DELAY + 0.5)
	_check(not aircraft.alive, "в задании самолёт не возвращается после выбывания")
	_check(GameSession.results.get("success", true) == false, "итог провала передан в GameSession.results")
	scene.queue_free()
	await _frames(2)


func _test_mission(target_count: int, time_limit: float) -> MissionDefinition:
	var mission := MissionDefinition.new()
	mission.id = &"test"
	mission.display_name = "Тест"
	mission.briefing = "Тест"
	mission.time_limit = time_limit
	for i in target_count:
		mission.drone_orbits.append(DroneOrbit.new())
	return mission


func _start_runner(mission: MissionDefinition) -> MissionRunner:
	var runner := MissionRunner.new()
	add_child(runner)
	runner.start(mission)
	return runner


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(duration: float) -> void:
	await _frames(int(ceil(duration * Engine.physics_ticks_per_second)))
