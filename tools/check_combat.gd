extends Node
## Проверка боевых систем без графики: пушка по мишени (в перекрестье, чуть в стороне —
## помощь в прицеливании, далеко в стороне — без помощи), снаряд по мишени, снаряд по самолёту
## без вспышек и с вспышками. Каждая проверка печатает OK или FAIL, код выхода 1 при провале. Запускается как сцена (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_combat.tscn

const START := Vector3(0.0, 2000.0, 0.0)

var _aircraft: Aircraft
var _registry: TargetRegistry
var _drone: TargetDrone
var _drone_removed: bool = false
var _failures: int = 0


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
	await _gun_assist_test()
	await _projectile_test()
	var bare := await _threat_test(false)
	var covered := await _threat_test(true)
	print("\n== Итоги")
	_check(bare["warned"], "без вспышек: предупреждение о снаряде включилось")
	_check(not bare["alive"], "без вспышек: самолёт выбыл из игры")
	_check(covered["warned"], "со вспышками: предупреждение о снаряде включилось")
	_check(covered["flashes"] > 0, "со вспышками: вспышки выброшены")
	_check(covered["alive"], "со вспышками: самолёт цел")
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


func _gun_test() -> void:
	print("\n== Пушка по неподвижной мишени в 700 м")
	_start_player()
	_spawn_drone(Vector3(START.x, START.y, -700.0), 1.0, 0.0, 0.0)
	_aircraft.control_input.fire_gun = true
	var elapsed := await _wait_until(func() -> bool: return _drone_removed, 3.0)
	_aircraft.control_input.fire_gun = false
	print("  мишень сбита: %s за %.2f с, зарядов осталось %d из %d" % [
			_drone_removed, elapsed, _aircraft.weapon_system.gun_ammo, _aircraft.weapon_system.gun_definition.ammo])
	_check(_drone_removed, "пушка: мишень сбита")
	_check(_aircraft.weapon_system.gun_ammo < _aircraft.weapon_system.gun_definition.ammo, "пушка: заряды расходуются")
	await _frames(30)
	_cleanup_drone()


func _gun_assist_test() -> void:
	var gun := _aircraft.weapon_system.gun_definition
	print("\n== Пушка: мишень в 700 м на 3.5° в стороне, цель не выбрана")
	_start_player()
	_spawn_drone(Vector3(START.x + 700.0 * tan(deg_to_rad(3.5)), START.y + 15.0, -700.0), 1.0, 0.0, 0.0)
	await _frames(3)
	var drone_trackable := _drone.get_node("Trackable") as Trackable
	_check(_aircraft.weapon_system.gun_assist_target() == drone_trackable, "помощь пушки: мишень в круге помощи найдена без выбора цели")
	_aircraft.control_input.fire_gun = true
	var elapsed := await _wait_until(func() -> bool: return _drone_removed, 2.0)
	_aircraft.control_input.fire_gun = false
	print("  мишень сбита: %s за %.2f с" % [_drone_removed, elapsed])
	_check(_drone_removed, "помощь пушки: мишень чуть в стороне от перекрестья сбита")
	await _frames(30)
	_cleanup_drone()

	print("\n== Пушка: мишень в 700 м на 12° в стороне — вне круга помощи")
	_start_player()
	_spawn_drone(Vector3(START.x + 700.0 * tan(deg_to_rad(12.0)), START.y, -700.0), 1.0, 0.0, 0.0)
	await _frames(3)
	_check(_aircraft.weapon_system.gun_assist_target() == null, "помощь пушки: мишень вне круга не подхватывается")
	_aircraft.control_input.fire_gun = true
	await _wait_until(func() -> bool: return _drone_removed, 1.0)
	_aircraft.control_input.fire_gun = false
	_check(not _drone_removed, "помощь пушки: в мишень далеко в стороне очередь не попадает")
	await _frames(30)
	_cleanup_drone()
	_check(gun.hit_radius > 0.0 and gun.aim_assist_deg > 0.0, "у пушки заданы неконтактное попадание и круг помощи")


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
	_check(_aircraft.weapon_system.designated != null, "снаряд: цель выбрана")
	_check(_aircraft.weapon_system.locked, "снаряд: цель захвачена")
	_aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
	var elapsed := await _wait_until(func() -> bool: return _drone_removed, 15.0)
	print("  мишень сбита: %s за %.1f с, снарядов осталось %d" % [
			_drone_removed, elapsed, _aircraft.weapon_system.count_of(_aircraft.definition.default_weapons[0])])
	_check(_drone_removed, "снаряд: мишень сбита")
	_cleanup_drone()


## Возвращает итоги: warned, alive, flashes (сколько вспышек выброшено).
func _threat_test(with_flashes: bool) -> Dictionary:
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
	var result := {"warned": warned, "alive": _aircraft.alive, "flashes": flashes_dropped}
	await _frames(30)
	return result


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
