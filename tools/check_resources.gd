extends Node
## Проверка расходуемых ресурсов без графики: топливо, заряды пушки, снаряды на подвеске, вспышки.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_resources.tscn

const START := Vector3(0.0, 2000.0, 0.0)

var _aircraft: Aircraft
var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	add_child(TargetRegistry.new())
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	add_child(_aircraft)
	await _frames(3)
	_start_player()
	await _frames(3)

	_check_fuel_burn()
	await _check_fuel_mass_and_warnings()
	await _check_gun()
	await _check_projectiles()
	await _check_flashes()
	await _check_refill()

	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Двигатель отдельно от самолёта: расход по режимам и остановка при пустом баке.
func _check_fuel_burn() -> void:
	print("\n== Расход топлива по режимам")
	var params := _aircraft.definition.flight
	var engine := Propulsion.new()
	engine.setup(params)
	var full := engine.fuel
	_check(is_equal_approx(full, params.fuel_capacity) and full > 0.0, "бак заправлен полностью: %d кг" % full)

	var flows: Array[float] = []
	for level in [0.0, params.afterburner_threshold, 1.0]:
		engine.fuel = full
		engine.power = level
		for i in 10:
			engine.update(0.1, level, 1.0, 0.0)
		flows.append(full - engine.fuel)
	print("  расход за секунду: малый газ %.2f, максимум %.2f, форсаж %.2f кг" % [flows[0], flows[1], flows[2]])
	_check(flows[0] > 0.0 and flows[0] < flows[1] and flows[1] < flows[2], "расход растёт: малый газ < максимум < форсаж")

	engine.power = 1.0
	engine.fuel = 0.05
	var min_fuel := engine.fuel
	for i in 20:
		engine.update(0.1, 1.0, 1.0, 0.0)
		min_fuel = minf(min_fuel, engine.fuel)
	_check(min_fuel >= 0.0 and engine.fuel == 0.0, "топливо доходит до нуля и не уходит в минус")
	_check(engine.thrust == 0.0 and not engine.afterburner_active, "без топлива нет тяги и форсажа")
	engine.refuel()
	_check(is_equal_approx(engine.fuel, full), "refuel() возвращает полный бак")
	engine.free()


## Масса падает вместе с топливом; предупреждения о топливе включаются по порогам.
func _check_fuel_mass_and_warnings() -> void:
	print("\n== Топливо на борту: масса и предупреждения")
	var capacity := _aircraft.definition.flight.fuel_capacity
	var heavy := _aircraft.mass
	_aircraft.propulsion.fuel = capacity * 0.2
	await _frames(2)
	_check(_aircraft.mass < heavy - capacity * 0.5, "масса упала вместе с топливом: %d → %d кг" % [heavy, _aircraft.mass])
	await _seconds(0.5)
	var active := _aircraft.warning_system.active
	_check(active.has(&"fuel_low") and not active.has(&"fuel_critical"), "20%: «мало топлива»")
	_aircraft.propulsion.fuel = capacity * 0.05
	await _seconds(0.5)
	_check(_aircraft.warning_system.active.has(&"fuel_critical"), "5%: «топливо на исходе»")
	_aircraft.propulsion.fuel = 0.0
	await _seconds(0.5)
	_check(_aircraft.warning_system.active.has(&"fuel_out"), "0%: «топливо выработано»")
	_check(_aircraft.propulsion.thrust == 0.0, "двигатель без топлива не даёт тяги")
	_start_player()
	await _frames(3)


func _check_gun() -> void:
	print("\n== Заряды пушки")
	var weapons := _aircraft.weapon_system
	var capacity := weapons.gun_definition.ammo
	_check(weapons.gun_ammo == capacity, "полный боезапас при вылете: %d" % capacity)
	weapons.gun_ammo = 20
	await _seconds(0.3)
	var active := _aircraft.warning_system.active
	_check(active.get(&"ammo_low", -1) == Palette.Alert.CAUTION, "4% зарядов: «мало зарядов» (звучит)")
	_check(not active.has(&"ammo_out"), "пока заряды есть, «пушка пуста» нет")
	_aircraft.control_input.fire_gun = true
	await _seconds(0.15)
	_check(weapons.gun_ammo < 20 and weapons.gun_ammo > 0, "стрельба расходует заряды: осталось %d" % weapons.gun_ammo)
	await _seconds(1.0)
	_check(weapons.gun_ammo == 0, "заряды кончились ровно в ноль")
	await _seconds(0.5)
	_aircraft.control_input.fire_gun = false
	_check(weapons.gun_ammo == 0, "при пустой пушке счётчик не уходит в минус")
	active = _aircraft.warning_system.active
	_check(active.get(&"ammo_out", -1) == Palette.Alert.CAUTION and not active.has(&"ammo_low"),
			"«пушка пуста» вместо «мало зарядов», сначала звучит")
	await _seconds(WarningSystem.AMMO_ANNOUNCE_TIME + 0.3)
	_check(_aircraft.warning_system.active.get(&"ammo_out", -1) == Palette.Alert.ADVISORY,
			"через %d с «пушка пуста» остаётся тихой подсказкой" % int(WarningSystem.AMMO_ANNOUNCE_TIME))


## Четыре снаряда на подвеске: каждый пуск расходует один, пустая подвеска не стреляет.
func _check_projectiles() -> void:
	print("\n== Снаряды на подвеске")
	var weapons := _aircraft.weapon_system
	var projectile := weapons.selected_projectile()
	var start_count := weapons.count_of(projectile)
	_check(start_count == 4, "на подвеске 4 снаряда (найдено %d)" % start_count)
	_check(not _aircraft.warning_system.active.has(&"projectiles_out"), "пока снаряды есть, «снаряды вышли» нет")

	# Неподвижная цель впереди: захват держится все четыре пуска.
	var body := Node3D.new()
	add_child(body)
	body.global_position = START + Vector3(0.0, 0.0, -3500.0)
	var target := Trackable.new()
	target.side = &"enemy"
	target.glow = 1.5
	body.add_child(target)
	await _seconds(_aircraft.radar.definition.scan_period * 2.0)
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(3)
	_check(weapons.locked, "цель захвачена")

	for shot in 4:
		_aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
		await _frames(3)
		_check(weapons.count_of(projectile) == 3 - shot, "пуск %d: осталось %d" % [shot + 1, weapons.count_of(projectile)])
	_check(weapons.selected_projectile() == null, "снаряды кончились: выбирать нечего")
	await _seconds(0.3)
	_check(_aircraft.warning_system.active.has(&"projectiles_out"), "«снаряды вышли» включилось")
	var before := _count_in_flight()
	_aircraft.control_input.pulse(ControlInput.FIRE_WEAPON)
	await _frames(3)
	_check(_count_in_flight() == before, "пуск при пустой подвеске ничего не создаёт")
	_aircraft.control_input.pulse(ControlInput.TARGET_CLEAR)
	body.queue_free()
	await _frames(2)


func _check_flashes() -> void:
	print("\n== Вспышки")
	var gear := _aircraft.shield_flash
	var capacity := _aircraft.definition.flash_count
	_check(gear.charges == capacity, "полный запас при вылете: %d" % capacity)
	gear.charges = 3
	var counts: Array[int] = []
	for i in 4:
		_aircraft.control_input.pulse(ControlInput.RELEASE_FLASH)
		await _seconds(ShieldFlashKit.COOLDOWN + 0.1)
		counts.append(gear.charges)
	print("  запас после каждого залпа: ", counts)
	_check(counts == [1, 0, 0, 0], "залпы по две, последний неполный, дальше пусто")
	_check(gear.charges >= 0, "запас не уходит в минус")
	_check(_aircraft.warning_system.active.has(&"flash_out"), "«вспышки вышли» включилось")


func _check_refill() -> void:
	print("\n== Повторный вылет восстанавливает запасы")
	_aircraft.propulsion.fuel = 10.0
	_start_player()
	await _frames(3)
	# За три кадра двигатель успевает сжечь доли килограмма, поэтому допуск 5 кг.
	_check(absf(_aircraft.propulsion.fuel - _aircraft.definition.flight.fuel_capacity) < 5.0, "топливо заправлено")
	_check(_aircraft.weapon_system.gun_ammo == _aircraft.weapon_system.gun_definition.ammo, "заряды восстановлены")
	_check(_aircraft.weapon_system.count_of(_aircraft.definition.default_weapons[0]) == 4, "снаряды на месте")
	_check(_aircraft.shield_flash.charges == _aircraft.definition.flash_count, "вспышки восстановлены")
	await _seconds(0.5)
	var active := _aircraft.warning_system.active
	_check(not (active.has(&"ammo_low") or active.has(&"ammo_out") or active.has(&"projectiles_out") or active.has(&"flash_out")),
			"после вылета сообщения о боезапасе сняты")


func _count_in_flight() -> int:
	var total := 0
	for child in get_children():
		if child is Projectile:
			total += 1
	return total


func _start_player() -> void:
	_aircraft.launch(Transform3D(Basis.IDENTITY, START), 200.0, 0.7)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(duration: float) -> void:
	await _frames(int(ceil(duration * Engine.physics_ticks_per_second)))
