extends Node
## Проверка AI-пилота без графики: полёт без цели, погоня и стрельба по летящему прямо самолёту
## (догон сзади и встречный старт), уход от снаряда со вспышками, выход из пикирования у земли,
## тишина в кабине от чужого самолёта. Печатает OK или FAIL, код выхода 1 при провале.
## Долгие полёты, поэтому запускать с фиксированным шагом — так секунда полёта считается
## быстрее секунды на часах:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/check_ai.tscn

const AIRCRAFT_SCENE := preload("res://entities/aircraft/aircraft.tscn")
const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")
const ALTITUDE := 3000.0

var _registry: TargetRegistry
var _failures: int = 0
var _nodes: Array[Node] = []
var _terrain: TestTerrain


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	var terrain := TestTerrain.new()
	add_child(terrain)
	_terrain = terrain
	_registry = TargetRegistry.new()
	add_child(_registry)
	await _frames(3)

	_profiles_test()
	await _patrol_test()
	await _chase_test("догон сзади", Vector3(0.0, ALTITUDE, -2500.0), Basis.IDENTITY, 120.0)
	await _chase_test("встречный старт", Vector3(0.0, ALTITUDE, -7000.0), Basis(Vector3.UP, PI), 150.0)
	await _evade_test()
	await _ground_test()
	await _quiet_cockpit_test()
	# Сцена задания строит свои рельеф и реестр целей: свои убираем, чтобы реестр был один.
	_terrain.queue_free()
	_registry.queue_free()
	await _frames(3)
	await _duel_scene_test()
	await _duel_defeat_test()
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


# --- Проверки ---

func _profiles_test() -> void:
	print("\n== Профили AI-пилотов")
	for id: StringName in [&"cadet", &"veteran", &"ace"]:
		var profile := ContentRegistry.get_definition(&"ai", id) as AiPilotProfile
		_check(profile != null and profile.validate().is_empty(), "профиль «%s» загружен и корректен" % id)
	var cadet := ContentRegistry.get_definition(&"ai", &"cadet") as AiPilotProfile
	var ace := ContentRegistry.get_definition(&"ai", &"ace") as AiPilotProfile
	if cadet != null and ace != null:
		_check(ace.reaction_time < cadet.reaction_time and ace.aim_wander_deg < cadet.aim_wander_deg,
				"ас реагирует быстрее и целится точнее курсанта")


func _patrol_test() -> void:
	print("\n== Полёт без цели, 30 с")
	var ai := _spawn_ai(&"veteran", Vector3(0.0, ALTITUDE, 0.0), Basis.IDENTITY, 220.0, false)
	var lowest := INF
	var highest := -INF
	var elapsed := 0.0
	while elapsed < 30.0 and ai.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		lowest = minf(lowest, ai.global_position.y)
		highest = maxf(highest, ai.global_position.y)
	var pilot := ai.get_node("AiPilot") as AiPilotSource
	print("  высота %.0f…%.0f м, скорость %.0f м/с, режим %s" % [lowest, highest, ai.flight_model.airspeed, AiPilotSource.State.keys()[pilot.state]])
	_check(ai.alive, "без цели: самолёт цел")
	_check(highest - lowest < 300.0, "без цели: держит высоту (разброс меньше 300 м)")
	_check(pilot.state == AiPilotSource.State.PATROL, "без цели: режим ожидания")
	await _cleanup()


func _chase_test(title: String, target_at: Vector3, target_basis: Basis, limit: float) -> void:
	print("\n== Погоня, %s: цель летит прямо, AI только с пушкой" % title)
	var victim := _spawn_passive(target_at, target_basis, 200.0)
	var ai := _spawn_ai(&"veteran", Vector3(0.0, ALTITUDE, 0.0), Basis.IDENTITY, 230.0, false)
	var start_ammo := ai.weapon_system.gun_ammo
	var closest := INF
	var elapsed := 0.0
	var next_log := 0.0
	while elapsed < limit and victim.alive and ai.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		closest = minf(closest, ai.global_position.distance_to(victim.global_position))
		if elapsed >= next_log:
			next_log += 15.0
			print("  t=%3.0f с: d=%.0f ai v=%.0f h=%.0f thr=%.2f pitch=%.2f fuel=%.2f | victim v=%.0f h=%.0f" % [elapsed, ai.global_position.distance_to(victim.global_position), ai.flight_model.airspeed, ai.global_position.y, ai.control_input.throttle, ai.control_input.pitch, ai.propulsion.fuel_fraction(), victim.flight_model.airspeed, victim.global_position.y])
	print("  цель сбита: %s за %.1f с, ближе всего %.0f м, выпущено %d зарядов, высота AI %.0f м" % [
			not victim.alive, elapsed, closest, start_ammo - ai.weapon_system.gun_ammo, ai.global_position.y])
	_check(ai.alive, "%s: AI цел" % title)
	_check(closest < 1000.0, "%s: AI вышел на дистанцию пушки" % title)
	_check(ai.weapon_system.gun_ammo < start_ammo, "%s: AI стрелял из пушки" % title)
	_check(not victim.alive, "%s: цель сбита" % title)
	await _cleanup()


func _evade_test() -> void:
	print("\n== Снаряд по AI: вспышки и уход")
	var ai := _spawn_ai(&"veteran", Vector3(0.0, ALTITUDE, -4000.0), Basis.IDENTITY, 230.0, false)
	var shooter := _spawn_passive(Vector3(0.0, ALTITUDE, 0.0), Basis.IDENTITY, 230.0)
	var pilot := ai.get_node("AiPilot") as AiPilotSource
	await _frames(10)
	var weapons := shooter.weapon_system
	weapons.designate(ai.trackable)
	var locked_after := await _wait_until(func() -> bool: return weapons.locked, 3.0)
	_check(weapons.locked, "снаряд: стрелок захватил AI")
	shooter.control_input.pulse(ControlInput.FIRE_WEAPON)
	var start_flashes := ai.shield_flash.charges
	var evaded := false
	var elapsed := 0.0
	while elapsed < 20.0 and ai.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		evaded = evaded or pilot.state == AiPilotSource.State.EVADE
	print("  захват за %.1f с, вспышек выброшено %d, AI цел: %s" % [locked_after, start_flashes - ai.shield_flash.charges, ai.alive])
	_check(evaded, "снаряд: AI перешёл в уход")
	_check(ai.shield_flash.charges < start_flashes, "снаряд: AI выбросил вспышки")
	_check(ai.alive, "снаряд: AI уцелел")
	await _cleanup()


func _ground_test() -> void:
	print("\n== Пикирование к земле: выход вверх")
	# Цель низко над землёй: погоня тянет вниз, выход из пикирования должен победить.
	var victim := _spawn_passive(Vector3(0.0, 150.0, -6000.0), Basis.IDENTITY, 150.0)
	victim.gravity_scale = 0.0
	var dive := Basis(Vector3.RIGHT, deg_to_rad(-35.0))
	var ai := _spawn_ai(&"cadet", Vector3(0.0, 1500.0, 0.0), dive, 260.0, false)
	var lowest := INF
	var recovered := false
	var elapsed := 0.0
	var pilot := ai.get_node("AiPilot") as AiPilotSource
	while elapsed < 30.0 and ai.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		var ground := ai.warning_system.radar_altitude
		if ground != INF:
			lowest = minf(lowest, ground)
		recovered = recovered or pilot.state == AiPilotSource.State.RECOVER
	print("  наименьшая высота над землёй %.0f м, AI цел: %s" % [lowest, ai.alive])
	_check(recovered, "земля: AI переходил в выход вверх")
	_check(ai.alive, "земля: AI не врезался")
	_check(lowest > 100.0, "земля: не ниже 100 м над землёй")
	await _cleanup()


func _quiet_cockpit_test() -> void:
	print("\n== Чужой самолёт молчит в кабине")
	var raised: Array[StringName] = []
	var on_raised := func(id: StringName, _level: int) -> void: raised.append(id)
	EventBus.warning_raised.connect(on_raised)
	var ai := _spawn_ai(&"veteran", Vector3(0.0, 150.0, 0.0), Basis(Vector3.RIGHT, deg_to_rad(-20.0)), 250.0, false)
	ai.get_node("AiPilot").process_mode = Node.PROCESS_MODE_DISABLED  # пусть падает молча
	ai.control_input.fire_gun = true
	await _frames(40)
	ai.control_input.fire_gun = false
	EventBus.warning_raised.disconnect(on_raised)
	print("  предупреждения в шине: %s, пушка в звуке: %s" % [raised, AudioManager.is_gun_playing()])
	_check(not ai.warning_system.active.is_empty(), "кабина: у чужого самолёта предупреждения есть (для AI)")
	_check(raised.is_empty(), "кабина: в шину они не попали")
	_check(not AudioManager.is_gun_playing(), "кабина: звук чужой пушки не играет")
	_check(ai.weapon_system.gun_assist_target() == null, "пушка: помощь в прицеливании только у игрока")
	await _cleanup()


func _duel_scene_test() -> void:
	print("\n== Задание-дуэль duel_cadet: сборка и победа")
	var mission := ContentRegistry.get_definition(&"missions", &"duel_cadet") as MissionDefinition
	_check(mission != null and mission.is_duel() and mission.required_hits() == 1, "дуэль: задание загружено, нужно сбить одного")
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"duel_cadet", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var player := _player_of(scene)
	var runner := scene.runner
	_check(scene.enemies.size() == 1, "дуэль: в сцене один противник (%d)" % scene.enemies.size())
	if scene.enemies.is_empty() or player == null:
		scene.queue_free()
		await _frames(3)
		return
	var enemy := scene.enemies[0]
	var pilot := enemy.get_node_or_null("AiPilot") as AiPilotSource
	_check(not enemy.is_player and enemy.trackable.side == &"enemy" and player.trackable.side == &"player",
			"дуэль: противник чужой, игрок свой")
	_check(pilot != null and pilot.profile != null and pilot.profile.id == &"cadet" and pilot.target == player.trackable,
			"дуэль: у противника пилот-курсант, цель — игрок")
	_check(runner.objective_text() == "ПРОТИВНИК  0/1", "дуэль: задача «%s»" % runner.objective_text())
	var start_distance := enemy.global_position.distance_to(player.global_position)
	var seen := await _wait_until(func() -> bool:
		return player.radar != null and player.radar.contacts.any(func(contact: Variant) -> bool: return contact.target == enemy.trackable), 6.0)
	await _frames(Engine.physics_ticks_per_second * 3)
	var distance := enemy.global_position.distance_to(player.global_position)
	print("  дистанция %.0f → %.0f м, радар увидел противника за %.1f с" % [start_distance, distance, seen])
	_check(distance < start_distance - 1000.0, "дуэль: противник идёт навстречу")
	_check(seen < 6.0, "дуэль: радар игрока видит противника")
	enemy.damage_model.take_damage(INF, player)
	await _frames(3)
	var registry := TargetRegistry.find(scene)
	_check(runner.state == MissionRunner.State.SUCCESS, "дуэль: противник сбит — задание выполнено")
	_check(not registry.all().has(enemy.trackable), "дуэль: обломки больше не цель для радаров и снарядов")
	_check(GameSession.results.get("duel", false), "дуэль: итоги помечены как дуэль")
	scene.queue_free()
	await _frames(5)


func _duel_defeat_test() -> void:
	print("\n== Задание-дуэль duel_ace: игрок не управляет — ас сбивает его")
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"duel_ace", "auto_advance": false})
	add_child(scene)
	await _frames(5)
	var player := _player_of(scene)
	var runner := scene.runner
	var enemy := scene.enemies[0]
	var ammo := enemy.weapon_system.gun_ammo
	var projectiles := enemy.weapon_system.available_projectiles().size()
	var elapsed := await _wait_until(func() -> bool: return not player.alive, 150.0)
	print("  игрок сбит: %s за %.1f с; противник: пушка %d зарядов, снарядов было %s" % [
			not player.alive, elapsed, ammo - enemy.weapon_system.gun_ammo, projectiles])
	_check(not player.alive, "дуэль: AI сбил самолёт игрока")
	_check(enemy.alive, "дуэль: AI цел")
	_check(runner.state == MissionRunner.State.FAILED and runner.fail_reason == MissionRunner.FailReason.ELIMINATED,
			"дуэль: самолёт игрока выбыл — задание провалено")
	scene.queue_free()
	await _frames(5)


func _player_of(scene: MissionFlight) -> Aircraft:
	for child in scene.get_children():
		if child is Aircraft and (child as Aircraft).is_player:
			return child
	return null


# --- Сборка ---

func _spawn_ai(profile_id: StringName, at: Vector3, basis: Basis, speed: float, projectiles: bool) -> Aircraft:
	var aircraft := _spawn_aircraft(&"enemy", false, at, basis, speed)
	var pilot := AiPilotSource.new()
	pilot.name = "AiPilot"
	pilot.aircraft = aircraft
	pilot.profile = (ContentRegistry.get_definition(&"ai", profile_id) as AiPilotProfile).duplicate()
	pilot.profile.uses_projectiles = projectiles
	aircraft.add_child(pilot)
	return aircraft


## Самолёт без пилота: летит прямо, 1 g на ручке, РУД как при вылете.
func _spawn_passive(at: Vector3, basis: Basis, speed: float) -> Aircraft:
	var aircraft := _spawn_aircraft(&"player", true, at, basis, speed)
	aircraft.shield_flash.charges = 0
	return aircraft


func _spawn_aircraft(side: StringName, is_player: bool, at: Vector3, basis: Basis, speed: float) -> Aircraft:
	var aircraft := AIRCRAFT_SCENE.instantiate() as Aircraft
	aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	aircraft.side = side
	aircraft.is_player = is_player
	add_child(aircraft)
	aircraft.launch(Transform3D(basis, at), speed, 0.85)
	if not is_player:
		aircraft.shield_flash.reset()
	_nodes.append(aircraft)
	return aircraft


func _cleanup() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	for child in get_children():
		if child is Projectile or child is ShieldFlash:
			child.queue_free()
	await _frames(5)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait_until(condition: Callable, limit: float) -> float:
	var elapsed := 0.0
	while elapsed < limit and not condition.call():
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
	return elapsed
