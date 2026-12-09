extends Node
## Проверка боевых систем без графики: пушка по мишени, снаряд по мишени, снаряд по самолёту
## без вспышек и с вспышками. Запускается как сцена (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_combat.tscn

const START := Vector3(0.0, 2000.0, 0.0)

var _aircraft: Aircraft
var _registry: TargetRegistry
var _drone: TargetDrone
var _drone_removed: bool = false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_registry = TargetRegistry.new()
	add_child(_registry)
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	add_child(_aircraft)
	await _frames(3)

	await _gun_test()
	await _projectile_test()
	await _threat_test(false)
	await _threat_test(true)
	get_tree().quit()


func _gun_test() -> void:
	print("\n== Пушка по неподвижной мишени в 700 м")
	_start_player()
	_spawn_drone(Vector3(START.x, START.y, -700.0), 1.0, 0.0, 0.0)
	_aircraft.control_input.fire_gun = true
	var elapsed := await _wait_until(func() -> bool: return _drone_removed, 3.0)
	_aircraft.control_input.fire_gun = false
	print("  мишень сбита: %s за %.2f с, зарядов осталось %d из %d" % [
			_drone_removed, elapsed, _aircraft.weapon_system.gun_ammo, _aircraft.weapon_system.gun_definition.ammo])
	await _frames(30)
	_cleanup_drone()


func _projectile_test() -> void:
	print("\n== Снаряд по мишени, улетающей со скоростью 150 м/с с 4 км")
	_start_player()
	# Очень большая окружность: мишень летит почти по прямой в сторону −Z.
	_spawn_drone(Vector3(START.x, START.y, -4000.0), 20000.0, 150.0, PI)
	# Цель выбирается по маркерам радара, поэтому ждём, пока луч её заметит.
	var marker := _drone.get_node("Trackable") as Trackable
	await _wait_until(func() -> bool: return _aircraft.radar.contact_for(marker) != null, 8.0)
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(5)
	print("  цель выбрана: %s, захват: %s" % [_aircraft.weapon_system.designated != null, _aircraft.weapon_system.locked])
	_aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
	var elapsed := await _wait_until(func() -> bool: return _drone_removed, 15.0)
	print("  мишень сбита: %s за %.1f с, снарядов осталось %d" % [
			_drone_removed, elapsed, _aircraft.weapon_system.count_of(_aircraft.definition.default_weapons[0])])
	_cleanup_drone()


func _threat_test(with_flashes: bool) -> void:
	print("\n== Снаряд по самолёту игрока (с 4 км сзади), вспышки: %s" % with_flashes)
	_start_player()
	await _frames(5)
	var weapon := ContentRegistry.get_definition(&"weapons", &"chase_dart") as WeaponDefinition
	var start_position := _aircraft.global_position + Vector3(0.0, 100.0, 4000.0)
	var direction := (_aircraft.global_position - start_position).normalized()
	var projectile := weapon.scene.instantiate() as Projectile
	projectile.launch_setup(weapon, null, &"enemy", _aircraft.trackable,
			Transform3D(Basis.looking_at(direction, Vector3.UP), start_position), direction * 250.0)
	add_child(projectile)
	EventBus.projectile_launched.emit(projectile, _aircraft)

	var warned := false
	var elapsed := 0.0
	var flash_timer := 0.0
	var flashes_dropped := 0
	while elapsed < 12.0 and is_instance_valid(projectile) and _aircraft.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		if not is_instance_valid(projectile):
			break
		warned = warned or _aircraft.warning_system.active.has(&"projectile")
		var distance := projectile.global_position.distance_to(_aircraft.global_position)
		if with_flashes and distance < 1800.0 and elapsed - flash_timer > 0.4 and flashes_dropped < 10:
			flash_timer = elapsed
			flashes_dropped += 2
			_aircraft.control_input.pulse(ControlInput.RELEASE_FLASH)
			# Манёвр: резкий разворот в сторону, чтобы цель вышла из конуса обзора снаряда.
			_aircraft.control_input.pitch = 1.0
			_aircraft.control_input.roll = 1.0
	var ended := not is_instance_valid(projectile)
	print("  предупреждение о снаряде было: %s; самолёт цел: %s (прочность %.0f%%); снаряд %s через %.1f с; вспышек выброшено %d" % [
			warned, _aircraft.alive, _aircraft.damage_model.fraction() * 100.0,
			"закончил полёт" if ended else "ещё летит", elapsed, flashes_dropped])
	if is_instance_valid(projectile):
		projectile.queue_free()
	_aircraft.control_input.pitch = 0.0
	_aircraft.control_input.roll = 0.0
	await _frames(30)


func _start_player() -> void:
	_aircraft.launch(Transform3D(Basis.IDENTITY, START), 200.0, 0.7)


func _spawn_drone(position: Vector3, radius: float, speed: float, start_angle: float) -> void:
	_drone_removed = false
	_drone = TargetDrone.new()
	_drone.removed.connect(func() -> void: _drone_removed = true)
	add_child(_drone)
	# Центр окружности подбирается так, чтобы мишень начала путь в заданной точке.
	var center := position - Vector3(cos(start_angle), 0.0, sin(start_angle)) * radius
	_drone.setup_orbit(center, radius, speed, start_angle)


func _cleanup_drone() -> void:
	if is_instance_valid(_drone):
		_drone.queue_free()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Ждёт условие не дольше limit секунд; возвращает прошедшее время.
func _wait_until(condition: Callable, limit: float) -> float:
	var elapsed := 0.0
	while elapsed < limit and not condition.call():
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
	return elapsed
