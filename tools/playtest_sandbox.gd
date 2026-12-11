extends Node
## Сценарный прогон песочницы sandbox/test_flight с настоящими событиями ввода.
## Клавиши берутся из InputMap проекта: для каждого действия отправляется его первое клавиатурное
## событие через Input.parse_input_event, то есть проверяется весь путь «клавиша → действие → самолёт».
## Нужна графика (не --headless). Кадры сохраняются в каталог из аргумента out= (по умолчанию C:/temp/frames):
##   Godot_v4.7.2-stable_win64_console.exe --path . res://tools/playtest_sandbox.tscn -- out=C:/temp/frames
## Код выхода: 0 — всё в порядке, 1 — есть проваленные проверки. В run_checks.ps1 не входит.

const SANDBOX := preload("res://sandbox/test_flight/test_flight.tscn")
const DEFAULT_OUT := "C:/temp/frames"
const WATCHDOG_SECONDS := 240.0
const REQUIRED_ACTIONS: Array[StringName] = [
	&"target_next", &"target_lock", &"fire_gun", &"fire_weapon",
	&"shield_flash", &"throttle_up", &"radar_range",
]

var _out: String = DEFAULT_OUT
var _aircraft: Aircraft
var _drones: Array[TargetDrone] = []
var _failures: int = 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("out="):
			_out = argument.trim_prefix("out=")
	# Страховка: прогон не должен висеть, если что-то пошло не так.
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		push_error("playtest_sandbox: не уложился в %d с" % int(WATCHDOG_SECONDS))
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	print("Кадры: ", _out)
	var sandbox := SANDBOX.instantiate()
	add_child(sandbox)
	await get_tree().create_timer(1.0).timeout
	_aircraft = _find_aircraft(sandbox)
	_check(_aircraft != null, "в песочнице есть самолёт игрока")
	if _aircraft == null:
		_finish()
		return
	for child in sandbox.get_children():
		if child is TargetDrone:
			_drones.append(child as TargetDrone)
	_check(not _drones.is_empty(), "в песочнице есть мишени-дроны (%d)" % _drones.size())

	print("\n== Привязки клавиш")
	for action in REQUIRED_ACTIONS:
		_check(InputMap.has_action(action) and _key_event(action) != null, "у действия «%s» есть клавиша" % action)

	print("\n== Радар и выбор цели")
	await _wait_until(func() -> bool: return _any_contact(), 12.0)
	_check(_any_contact(), "радар видит хотя бы одну мишень")
	await _tap(&"target_next")
	_check(_aircraft.weapon_system.designated != null, "Tab выбирает цель")
	await _shot("01_target_selected")
	await _tap(&"target_lock")
	_check(_aircraft.weapon_system.designated == null, "T снимает выбор цели")
	await _tap(&"target_next")
	_check(_aircraft.weapon_system.designated != null, "Tab снова выбирает цель")
	var scale_before := _aircraft.radar.range_scale_m()
	await _tap(&"radar_range")
	_check(_aircraft.radar.range_scale_m() != scale_before, "F меняет масштаб радара")

	print("\n== Пушка")
	var ammo_start: int = _aircraft.weapon_system.gun_ammo
	_check(ammo_start > 0, "перед стрельбой есть заряды (%d)" % ammo_start)
	print("  фокус окна: %s" % get_window().has_focus())
	_press(&"fire_gun")
	var held := 0.0
	var resets := 0
	while held < 15.0 and _aircraft.weapon_system.gun_ammo > 0:
		await get_tree().physics_frame
		held += 1.0 / Engine.physics_ticks_per_second
		# Если окно потеряло фокус, Godot сбрасывает нажатые клавиши: нажимаем заново и считаем сбросы.
		if not Input.is_action_pressed(&"fire_gun"):
			resets += 1
			_send(&"fire_gun", true)
	_release(&"fire_gun")
	print("  стрельба шла %.1f с, ввод сбрасывался %d раз, зарядов осталось %d" % [held, resets, _aircraft.weapon_system.gun_ammo])
	await _shot("02_gun_empty")
	_check(_aircraft.weapon_system.gun_ammo == 0, "удержание Пробела расходует заряды ровно до нуля (было %d)" % ammo_start)

	print("\n== Снаряд")
	if _aircraft.weapon_system.designated == null:
		await _tap(&"target_next")
	# Радар видит на 100 км, и Tab может выбрать дальнюю мишень вне дальности захвата:
	# перебираем цели, пока не появится захват.
	for attempt in 5:
		await _wait_until(func() -> bool: return _aircraft.weapon_system.locked, 3.0)
		if _aircraft.weapon_system.locked:
			break
		await _tap(&"target_next")
	print("  цель выбрана: %s, захват: %s" % [_aircraft.weapon_system.designated != null, _aircraft.weapon_system.locked])
	_check(_aircraft.weapon_system.locked, "перед пуском есть захват цели")
	var rounds_before := _rounds()
	await _tap(&"fire_weapon")
	await _frames(10)
	_check(_rounds() < rounds_before, "Enter запускает снаряд (было %d, стало %d)" % [rounds_before, _rounds()])
	await _shot("03_projectile")

	print("\n== Защитные вспышки")
	var flashes_before: int = _aircraft.shield_flash.charges
	await _tap(&"shield_flash")
	await _frames(10)
	_check(_aircraft.shield_flash.charges < flashes_before, "C выбрасывает вспышки (было %d, стало %d)" % [flashes_before, _aircraft.shield_flash.charges])
	await _shot("04_flashes")

	print("\n== Форсаж и расход топлива")
	var burn_normal := await _burn_rate(2.0)
	_press(&"throttle_up")
	await _wait_until(func() -> bool: return _aircraft.control_input.throttle >= 0.99, 4.0)
	_release(&"throttle_up")
	_check(_aircraft.control_input.throttle >= 0.99, "Shift доводит РУД до максимума")
	var burn_max := await _burn_rate(2.0)
	await _shot("05_afterburner")
	_check(burn_max > burn_normal, "на форсаже топливо уходит быстрее: %.2f → %.2f кг/с" % [burn_normal, burn_max])

	print("\n== Итог")
	_check(_aircraft.alive, "самолёт цел в конце прогона")
	_finish()


func _finish() -> void:
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Первое клавиатурное событие действия из InputMap проекта.
func _key_event(action: StringName) -> InputEventKey:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event as InputEventKey
	return null


func _press(action: StringName) -> void:
	var base := _key_event(action) if InputMap.has_action(action) else null
	if base == null:
		_check(false, "у действия «%s» нет клавиши, нажать нечем" % action)
		return
	_send(action, true)
	_check(Input.is_action_pressed(action), "клавиша %s включает действие «%s»" % [base.as_text_physical_keycode(), action])


func _release(action: StringName) -> void:
	_send(action, false)


## Отправляет событие клавиши действия (нажатие или отпускание) без проверок.
func _send(action: StringName, pressed: bool) -> void:
	var base := _key_event(action) if InputMap.has_action(action) else null
	if base == null:
		return
	var event := base.duplicate() as InputEventKey
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Короткое нажатие: держим несколько кадров, чтобы его увидел _physics_process источника ввода.
func _tap(action: StringName) -> void:
	_press(action)
	await _frames(4)
	_release(action)
	await _frames(4)


func _any_contact() -> bool:
	for drone in _drones:
		if not is_instance_valid(drone):
			continue
		var marker := drone.get_node_or_null("Trackable") as Trackable
		if marker != null and _aircraft.radar.contact_for(marker) != null:
			return true
	return false


func _rounds() -> int:
	return _aircraft.weapon_system.count_of(_aircraft.definition.default_weapons[0])


## Средний расход топлива за интервал, кг/с.
func _burn_rate(seconds: float) -> float:
	var fuel_start: float = _aircraft.propulsion.fuel
	await get_tree().create_timer(seconds).timeout
	return (fuel_start - _aircraft.propulsion.fuel) / seconds


func _find_aircraft(root: Node) -> Aircraft:
	for child in root.get_children():
		if child is Aircraft:
			return child as Aircraft
	return null


func _shot(frame_name: String) -> void:
	await RenderingServer.frame_post_draw
	if _out.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, frame_name]
	_check(image.save_png(path) == OK, "кадр сохранён: %s" % path)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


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
