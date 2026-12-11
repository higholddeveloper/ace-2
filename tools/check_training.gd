extends Node
## Проверка заданий-обучения без графики: уроки загружаются в свой список, инструктор ведёт по
## шагам и засчитывает их сам — полётные только после удержания, кольца ставит перед носом,
## выбор цели, пушка, захват, пуск, вспышки, бомбы и сбитые мишени; все шаги — задание выполнено,
## сбитые мишени сами по себе урок не завершают. Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_training.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_definitions_test()
	await _flight_lesson_test()
	await _combat_lesson_test()
	await _bombing_lesson_test()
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
	print("\n== Описания уроков")
	var counts := {&"training_flight": 7, &"training_combat": 8, &"training_bombing": 4}
	for id: StringName in counts:
		var mission := ContentRegistry.get_definition(&"missions", id) as MissionDefinition
		_check(mission != null and mission.is_training() and mission.list_id() == &"training"
				and mission.training_steps.size() == counts[id] and mission.validate().is_empty(),
				"%s: обучение, %d шагов, без замечаний" % [id, counts[id]])
	var duel := ContentRegistry.get_definition(&"missions", &"duel_cadet") as MissionDefinition
	var range_mission := ContentRegistry.get_definition(&"missions", &"range_targets") as MissionDefinition
	_check(duel.list_id() == &"duels" and range_mission.list_id() == &"missions", "дуэли и задания — в своих списках")
	var bare := MissionDefinition.new()
	bare.id = &"bare"
	bare.display_name = "x"
	bare.briefing = "x"
	bare.kind = MissionDefinition.Kind.TRAINING
	_check(not bare.validate().is_empty(), "обучение без шагов не проходит проверку")
	var shoot := TrainingStep.new()
	shoot.goal = TrainingStep.Goal.DESTROY
	shoot.text = "x"
	bare.training_steps = [shoot]
	_check(not bare.validate().is_empty(), "шаг «сбить» без целей в задании не проходит проверку")


func _flight_lesson_test() -> void:
	print("\n== Урок «Полёт»")
	var scene := _start(&"training_flight")
	await _frames(5)
	var runner := scene.runner
	var coach := scene.coach
	var player := _player_of(scene)
	_check(coach != null and coach.current() == coach.steps[0], "инструктор на первом шаге")
	_check(runner.objective_text() == "ШАГ  1/7", "задача «%s»" % runner.objective_text())
	_check(coach.status_text().begins_with("СЕЙЧАС"), "на табличке текущая скорость: «%s»" % coach.status_text())
	await _frames(Engine.physics_ticks_per_second * 2)
	_check(coach.index == 0, "720 км/ч вместо 600 — шаг не засчитан")

	# Скорость 600 км/ч: засчитывается не сразу, а после удержания.
	player.launch(_course(0.0, 2000.0), 600.0 / 3.6, 0.45)
	await _frames(Engine.physics_ticks_per_second)
	_check(coach.index == 0 and coach.hold_fraction() > 0.3, "скорость есть, идёт удержание (%.0f%%)" % (coach.hold_fraction() * 100.0))
	await _wait_until(func() -> bool: return coach.index > 0, 4.0)
	_check(coach.index == 1 and coach.is_flashing_done(), "скорость удержана 2 с — шаг засчитан, на стекле «ГОТОВО»")

	player.launch(_course(0.0, 3000.0), 200.0, 0.7)
	await _wait_until(func() -> bool: return coach.index > 1, 6.0)
	_check(coach.index == 2, "высота 3000 м засчитана")
	player.launch(_course(90.0, 3000.0), 200.0, 0.7)
	await _wait_until(func() -> bool: return coach.index > 2, 6.0)
	_check(coach.index == 3, "курс 090 засчитан")
	player.launch(_course(355.0, 3000.0), 200.0, 0.7)
	await _wait_until(func() -> bool: return coach.index > 3, 6.0)
	_check(coach.index == 4, "курс 355 при допуске 6° — это курс 000, засчитан")
	player.launch(_course(0.0, 3000.0), 1000.0 / 3.6, 1.0)
	await _wait_until(func() -> bool: return coach.index > 4, 5.0)
	_check(coach.index == 5, "1000 км/ч засчитаны")

	var rings := coach.route
	_check(rings != null and rings.point_count() == 3, "три кольца поставлены перед носом")
	if rings != null and rings.point_count() == 3:
		var first := rings.points[0].global_position
		var ahead := first - player.global_position
		_check(ahead.dot(-player.global_transform.basis.z) > 3000.0, "первое кольцо впереди, в ~3,5 км")
		_check(coach.status_text() == "КОЛЬЦА  0/3", "счёт колец «%s»" % coach.status_text())
		for index in 3:
			await _fly_through(player, rings, index)
		await _frames(2)
	_check(coach.index == 6 and coach.route == null, "кольца пройдены, маршрут убран")
	_check(runner.is_running(), "урок ещё идёт: остался последний шаг")

	player.launch(_course(0.0, 1200.0), 200.0, 0.7)
	await _wait_until(func() -> bool: return not runner.is_running(), 6.0)
	_check(runner.state == MissionRunner.State.SUCCESS, "последний шаг — урок пройден")
	var results := GameSession.results
	_check(results.get("training", false) and int(results.get("training_done", 0)) == 7 and int(results.get("training_total", 0)) == 7,
			"в итогах шаги 7/7")
	scene.queue_free()
	await _frames(5)


func _combat_lesson_test() -> void:
	print("\n== Урок «Бой»")
	var scene := _start(&"training_combat")
	await _frames(5)
	var runner := scene.runner
	var coach := scene.coach
	var player := _player_of(scene)
	scene.get_node("PlayerInput").queue_free()  # управляет проверка
	await _frames(2)

	player.weapon_system.designate(scene.get_node("Drone0/Trackable") as Trackable)
	await _frames(3)
	_check(coach.index == 1, "цель выбрана — шаг засчитан")
	player.control_input.fire_gun = true
	await _frames(10)
	player.control_input.fire_gun = false
	await _frames(3)
	_check(coach.index == 2, "очередь из пушки — шаг засчитан")
	_kill(scene, "Drone0", player)
	await _frames(3)
	_check(coach.index == 3 and runner.hits == 1 and runner.is_running(), "мишень сбита — шаг засчитан, урок идёт")

	# Захват: встаём за мишенью и выбираем её.
	var drone := scene.get_node("Drone2") as Node3D
	var behind := drone.global_position + Vector3(0.0, 0.0, 3000.0)
	player.launch(Transform3D(Basis.IDENTITY, behind), 220.0, 0.7)
	player.weapon_system.designate(drone.get_node("Trackable") as Trackable)
	await _wait_until(func() -> bool: return coach.index > 3, 3.0)
	_check(coach.index == 4 and player.weapon_system.locked, "цель захвачена — шаг засчитан")
	player.control_input.pulse(ControlInput.FIRE_WEAPON)
	await _frames(5)
	_check(coach.index == 5, "снаряд пущен — шаг засчитан")
	_check(coach.status_text() == "СБИТО  0/1", "счёт «%s»" % coach.status_text())
	await _wait_until(func() -> bool: return coach.index > 5, 15.0)
	if coach.index == 5:
		_kill(scene, "Drone2", player)  # снаряд промахнулся — добиваем
		await _frames(3)
	_check(coach.index == 6 and runner.hits == 2, "вторая мишень сбита — шаг засчитан")
	player.control_input.pulse(ControlInput.RELEASE_FLASH)
	await _frames(3)
	_check(coach.index == 7, "вспышки — шаг засчитан")
	_check(coach.status_text() == "ОСТАЛОСЬ  2", "осталось две мишени: «%s»" % coach.status_text())
	_kill(scene, "Drone1", player)
	_kill(scene, "Drone3", player)
	await _frames(3)
	_check(runner.state == MissionRunner.State.SUCCESS and runner.hits == 4, "все мишени сбиты — урок пройден")
	_check(int(GameSession.results.get("training_done", 0)) == 8, "в итогах шаги 8/8")
	scene.queue_free()
	await _frames(5)


func _bombing_lesson_test() -> void:
	print("\n== Урок «Бомбы»")
	var scene := _start(&"training_bombing")
	await _frames(5)
	var runner := scene.runner
	var coach := scene.coach
	var player := _player_of(scene)
	scene.get_node("PlayerInput").queue_free()
	await _frames(2)

	# Сначала мишень разбита до нужного шага: счёт идёт, но урок не завершается.
	_kill(scene, "Ground0", player)
	await _frames(3)
	_check(runner.hits == 1 and runner.is_running() and coach.index == 0, "мишень разбита раньше времени — урок не завершён")

	for attempt in 3:
		if player.weapon_system.mode() == WeaponSystem.Mode.GROUND:
			break
		player.control_input.pulse(ControlInput.WEAPON_NEXT)
		await _frames(3)
	await _frames(2)
	_check(coach.index == 1, "режим «ЗЕМЛЯ» — шаг засчитан")
	player.launch(_course(0.0, 1500.0), 200.0, 0.7)
	await _wait_until(func() -> bool: return coach.index > 1, 5.0)
	_check(coach.index == 2, "высота 1500 м засчитана")
	if player.weapon_system.mode() != WeaponSystem.Mode.GROUND:
		player.control_input.pulse(ControlInput.WEAPON_NEXT)
		await _frames(3)
	player.control_input.pulse(ControlInput.FIRE_WEAPON)
	await _frames(5)
	_check(coach.index == 3, "бомба сброшена — шаг засчитан")
	_kill(scene, "Ground1", player)
	await _frames(3)
	_check(runner.state == MissionRunner.State.SUCCESS, "обе мишени разбиты — урок пройден")
	scene.queue_free()
	await _frames(5)


# --- Помощники ---

func _start(mission_id: StringName) -> MissionFlight:
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": mission_id, "aircraft_id": &"striker_s1", "auto_advance": false})
	add_child(scene)
	return scene


## Горизонтальный полёт курсом heading_deg на высоте altitude над точкой старта.
func _course(heading_deg: float, altitude: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-heading_deg)), Vector3(0.0, altitude, 0.0))


func _fly_through(player: Aircraft, route: CheckpointRoute, index: int) -> void:
	var point := route.points[index].global_position
	var heading := deg_to_rad(-route.points[index].facing_yaw_deg)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	player.launch(Transform3D(Basis(Vector3.UP, -heading), point - forward * 1000.0), 250.0, 0.7)
	await _wait_until(func() -> bool: return route.reached_count() > index, 10.0)


func _kill(scene: MissionFlight, target_name: String, player: Aircraft) -> void:
	var damage := scene.get_node_or_null("%s/DamageModel" % target_name) as DamageModel
	if damage != null:
		damage.take_damage(INF, player)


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
