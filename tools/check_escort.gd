extends Node
## Проверка заданий на сопровождение без графики: задания загружаются, ведомый (свой, задача
## TRANSIT) летит к точке назначения и виден на карте, нападающие появляются волнами и атакуют
## ведомого, ведомый дошёл — победа с очками за прочность, сбит — провал.
## Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_escort.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_definitions_test()
	await _scene_test()
	await _delivered_test()
	await _lost_test()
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
	for id: StringName in [&"escort_strike", &"escort_breakthrough"]:
		var mission := ContentRegistry.get_definition(&"missions", id) as MissionDefinition
		_check(mission != null and mission.is_escort() and not mission.is_duel() and mission.validate().is_empty(),
				"%s: сопровождение, описание без замечаний" % id)
	var bare := MissionDefinition.new()
	bare.id = &"bare"
	bare.display_name = "x"
	bare.briefing = "x"
	bare.kind = MissionDefinition.Kind.ESCORT
	var problems := bare.validate()
	_check(problems.size() >= 2, "сопровождение без ведомого и нападающих не проходит проверку (%d)" % problems.size())


func _scene_test() -> void:
	print("\n== Задание escort_strike: ведомый, волны, атаки на ведомого")
	var scene := _start(&"escort_strike")
	await _frames(5)
	var player := _player_of(scene)
	var runner := scene.runner
	var wingman := scene.escorted_aircraft
	_check(wingman != null and not wingman.is_player and wingman.side == player.trackable.side,
			"ведомый в сцене, свой, но не игрок")
	if wingman == null:
		scene.queue_free()
		await _frames(3)
		return
	var pilot := wingman.get_node("AiPilot") as AiPilotSource
	_check(pilot.task == AiPilotSource.Task.TRANSIT and wingman.is_in_group(Aircraft.FRIENDLY_GROUP),
			"ведомый летит по маршруту, в группе своих")
	var registry := TargetRegistry.find(scene)
	_check(not registry.hostiles_of(player.trackable.side, player.global_position).has(wingman.trackable),
			"радар игрока не считает ведомого целью")
	var zones := scene.map_zones().filter(func(zone: MapZone) -> bool: return zone.kind == MapZone.Kind.DESTINATION)
	_check(zones.size() == 1 and zones[0].center == Vector2(0, -36000), "точка назначения на карте")
	_check(scene.enemies.size() == 1, "сначала одна волна: %d противник" % scene.enemies.size())
	var first := scene.enemies[0].get_node("AiPilot") as AiPilotSource
	_check(first.target == wingman.trackable, "первый нападающий атакует ведомого")
	await _frames(5)
	_check(runner.objective_text().begins_with("ВЕДОМЫЙ  100%   ДО ЦЕЛИ"), "задача «%s»" % runner.objective_text())

	var start_distance := runner.escort_distance
	await _wait_until(func() -> bool: return runner.elapsed >= 46.0 or not runner.is_running(), 46.0)
	print("  через %.0f с: противников %d, до цели %.0f → %.0f м, %s" % [runner.elapsed, scene.enemies.size(),
			start_distance, runner.escort_distance, runner.objective_text()])
	_check(scene.enemies.size() == 3, "на 45-й секунде пришла вторая волна (всего %d)" % scene.enemies.size())
	_check(runner.escort_distance < start_distance - 8000.0, "ведомый идёт к точке назначения")
	# Когда нападающий выйдет на ведомого, зависит от случайного разброса прицеливания: ждём почти до
	# конца маршрута (ведомый доходит примерно к 140-й секунде).
	var hurt_or_done := func() -> bool:
		return wingman.damage_model.fraction() < 1.0 or not runner.is_running() or runner.elapsed >= 130.0
	await _wait_until(hurt_or_done, 90.0)
	print("  на %.1f с ведомый ранен: прочность %d%%, состояние %s" % [runner.elapsed,
			roundi(wingman.damage_model.fraction() * 100.0), MissionRunner.State.keys()[runner.state]])
	_check(wingman.damage_model.fraction() < 1.0, "нападающие стреляют по ведомому")
	_check(runner.state != MissionRunner.State.FAILED or runner.elapsed > 60.0, "без помощи ведомый держится больше минуты")
	var alive := scene.enemies.filter(func(enemy: Aircraft) -> bool: return enemy.alive)
	var bonus_before := runner.bonus_hits
	print("  перед сбитием: %s, сбито раньше %d" % [MissionRunner.State.keys()[runner.state], bonus_before])
	for enemy: Aircraft in alive:
		enemy.damage_model.take_damage(INF, player)
	await _frames(3)
	# Ведомый мог уже дойти, а беззащитного игрока — сбить последняя волна: тогда счёт закрыт.
	var counted := runner.bonus_hits == bonus_before + alive.size()
	_check(runner.state != MissionRunner.State.SUCCESS and (counted or not runner.is_running()),
			"сбитые нападающие (%d) дают очки, но не выполняют задание" % alive.size())
	scene.queue_free()
	await _frames(5)


func _delivered_test() -> void:
	print("\n== Ведомый доходит до аэродрома")
	var scene := _start(&"escort_strike")
	await _frames(5)
	var runner := scene.runner
	var wingman := scene.escorted_aircraft
	wingman.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 2800.0, -31000.0)), 220.0, 0.85)
	await _frames(2)  # launch() возвращает самолёту полную прочность
	wingman.damage_model.take_damage(wingman.damage_model.max_hit_points * 0.4, null)
	var elapsed := await _wait_until(func() -> bool: return not runner.is_running(), 40.0)
	print("  задание закончилось через %.1f с: %s, очки за ведомого %d" % [elapsed,
			MissionRunner.State.keys()[runner.state], runner.escort_points()])
	_check(runner.state == MissionRunner.State.SUCCESS, "ведомый дошёл — задание выполнено")
	_check(runner.escort_points() == 300, "очки за ведомого по прочности 60%% (%d)" % runner.escort_points())
	_check(GameSession.results.get("escort", false) and int(GameSession.results.get("points_escort", 0)) == 300,
			"итоги помечены как сопровождение")
	scene.queue_free()
	await _frames(5)


func _lost_test() -> void:
	print("\n== Ведомого сбили")
	var scene := _start(&"escort_breakthrough")
	await _frames(5)
	var runner := scene.runner
	scene.escorted_aircraft.damage_model.take_damage(INF, scene.enemies[0])
	await _frames(3)
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ESCORT_LOST,
			"ведомый сбит — задание провалено")
	_check(MissionRunner.fail_reason_text(runner.fail_reason) == "ВЕДОМЫЙ СБИТ", "причина провала понятна")
	_check(runner.objective_text().begins_with("ВЕДОМЫЙ  0%"), "в задаче прочность 0%")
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
