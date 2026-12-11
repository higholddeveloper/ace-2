extends Node
## Проверка парка самолётов без графики: данные всех самолётов корректны, у каждого есть
## силуэт и модель, короткие полёты дают конечные числа, классы различаются как задумано
## (лёгкий вёрткий, перехватчик с дальним радаром, штурмовик без форсажа), загрузка задания
## раскладывается по точкам подвески любой машины, выбор в ангаре доходит до задания.
## Из папки проекта:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_aircraft.tscn
## Код выхода: 0 — всё в порядке, 1 — есть проваленные проверки.

const START_ALTITUDE := 5000.0
const START_SPEED := 220.0
const EXPECTED := [&"striker_s1", &"wasp_w1", &"lancer_l2", &"anvil_a4"]

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	add_child(TargetRegistry.new())
	var fleet: Dictionary[StringName, AircraftDefinition] = {}
	for definition in ContentRegistry.get_all(&"aircraft"):
		fleet[definition.id] = definition as AircraftDefinition

	print("== Данные")
	for id: StringName in EXPECTED:
		_check(fleet.has(id), "самолёт %s есть в ContentRegistry" % id)
	for id: StringName in fleet:
		var definition := fleet[id]
		var problems := definition.validate()
		_check(problems.is_empty(), "%s: определение без проблем %s" % [id, problems if not problems.is_empty() else ""])
		_check(definition.silhouette != null, "%s: задан силуэт" % id)
		_check(definition.radar != null, "%s: задан радар" % id)
		var model := definition.model_scene.instantiate()
		add_child(model)
		_check(model is Node3D and model.get_child_count() > 0, "%s: модель собирается" % id)
		model.free()
	if not EXPECTED.all(func(id: StringName) -> bool: return fleet.has(id)):
		_finish()
		return

	var striker := fleet[&"striker_s1"]
	var wasp := fleet[&"wasp_w1"]
	var lancer := fleet[&"lancer_l2"]
	var anvil := fleet[&"anvil_a4"]
	print("\n== Классы")
	_check(wasp.flight.max_roll_rate_deg > striker.flight.max_roll_rate_deg
			and striker.flight.max_roll_rate_deg > lancer.flight.max_roll_rate_deg
			and lancer.flight.max_roll_rate_deg > anvil.flight.max_roll_rate_deg,
			"скорость крена: Wasp > Striker > Lancer > Anvil")
	_check(lancer.radar.max_range > striker.radar.max_range and striker.radar.max_range > wasp.radar.max_range
			and wasp.radar.max_range > anvil.radar.max_range, "дальность радара: Lancer > Striker > Wasp > Anvil")
	_check(wasp.thrust_to_weight() > anvil.thrust_to_weight() and wasp.thrust_to_weight() >= striker.thrust_to_weight(),
			"тяговооружённость: у Wasp наибольшая, у Anvil меньше")
	_check(not anvil.flight.has_afterburner and is_equal_approx(anvil.flight.max_thrust(), anvil.flight.thrust_military),
			"у Anvil нет форсажа, предельная тяга — номинал")
	_check(anvil.hit_points > striker.hit_points and anvil.hit_points > lancer.hit_points, "Anvil самый живучий")
	_check(lancer.flight.fuel_capacity > striker.flight.fuel_capacity and wasp.flight.fuel_capacity < striker.flight.fuel_capacity,
			"топливо: Lancer больше, Wasp меньше, чем у Striker")
	_check(_bomb_points(anvil) > _bomb_points(striker) and _bomb_points(wasp) < _bomb_points(striker),
			"точек под бомбы: у Anvil больше, у Wasp меньше, чем у Striker")

	print("\n== Загрузка задания на разных самолётах")
	var dart := load("res://data/weapons/chase_dart.tres") as WeaponDefinition
	var bomb := load("res://data/weapons/heavy_drop.tres") as WeaponDefinition
	var mission_loadout: Array[WeaponDefinition] = [dart, dart, bomb, bomb, bomb, bomb]
	for id: StringName in EXPECTED:
		var definition := fleet[id]
		var stores := WeaponSystem.fit_loadout(definition.hardpoints, mission_loadout)
		var fits := stores.size() == definition.hardpoints.size()
		for index in stores.size():
			fits = fits and (stores[index] == null or definition.hardpoints[index].accepts(stores[index]))
		_check(fits, "%s: каждый элемент висит на подходящей точке" % id)
		print("  %s: снаряды %d, бомбы %d" % [id, stores.count(dart), stores.count(bomb)])
		_check(stores.count(dart) == 2 and stores.count(bomb) >= 2, "%s: подвешены оба снаряда и не меньше двух бомб" % id)
	_check(WeaponSystem.fit_loadout(wasp.hardpoints, mission_loadout).count(bomb) == 3,
			"Wasp берёт только 3 бомбы из 4 (точек меньше)")

	print("\n== Полёт")
	var results := {}
	for id: StringName in EXPECTED:
		results[id] = await _fly(fleet[id])
	for id: StringName in EXPECTED:
		var result: Dictionary = results[id]
		_check(result.finite and result.alive, "%s: короткие полёты — числа конечны, самолёт цел" % id)
		_check(result.peak_load > 3.0, "%s: ручка на себя даёт перегрузку больше 3 g (%.1f)" % [id, result.peak_load])
		_check(result.peak_load <= fleet[id].flight.g_max + 0.6, "%s: перегрузка не выходит за предел %.1f g" % [id, fleet[id].flight.g_max])
	_check(results[&"wasp_w1"].peak_roll > results[&"lancer_l2"].peak_roll, "в полёте Wasp крутится быстрее Lancer")
	_check(results[&"lancer_l2"].peak_roll > results[&"anvil_a4"].peak_roll, "в полёте Lancer крутится быстрее Anvil")
	_check(not results[&"anvil_a4"].burner_seen, "Anvil на полном газу не включает форсаж")
	_check(results[&"striker_s1"].burner_seen, "Striker на полном газу включает форсаж")

	print("\n== Выбор самолёта")
	var mission := load("res://data/missions/range_bombing.tres") as MissionDefinition
	GameSession.aircraft_id = &""
	_check(MissionFlight.chosen_aircraft(mission, &"") == mission.aircraft_id, "без выбора летит самолёт задания")
	GameSession.aircraft_id = &"anvil_a4"
	_check(MissionFlight.chosen_aircraft(mission, &"") == &"anvil_a4", "выбор в ангаре заменяет самолёт задания")
	_check(MissionFlight.chosen_aircraft(mission, &"wasp_w1") == &"wasp_w1", "параметр вылета важнее выбора в ангаре")
	GameSession.aircraft_id = &"no_such_plane"
	_check(MissionFlight.chosen_aircraft(mission, &"") == mission.aircraft_id, "несуществующий выбор не ломает задание")

	var hangar := (load("res://ui/screens/hangar/hangar.tscn") as PackedScene).instantiate()
	GameSession.aircraft_id = &"lancer_l2"
	add_child(hangar)
	await get_tree().process_frame
	_check(hangar._selected != null and hangar._selected.id == &"lancer_l2", "ангар открывается на выбранном самолёте")
	hangar._select(wasp)
	_check(GameSession.aircraft_id == &"wasp_w1", "выбор в ангаре записывается в GameSession")
	hangar.queue_free()
	GameSession.reset()
	_finish()


func _bomb_points(definition: AircraftDefinition) -> int:
	var bomb := load("res://data/weapons/heavy_drop.tres") as WeaponDefinition
	return definition.hardpoints.filter(func(point: HardpointDefinition) -> bool: return point.accepts(bomb)).size()


## Короткие полёты: крен, рывок ручкой на себя, полный газ. Возвращает пики и признаки.
func _fly(definition: AircraftDefinition) -> Dictionary:
	var aircraft := (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	aircraft.definition = definition
	add_child(aircraft)
	var result := {"peak_load": 0.0, "peak_roll": 0.0, "finite": true, "alive": true, "burner_seen": false}
	for phase: Array in [[0.7, 0.0, 1.0, 2.0], [1.0, 1.0, 0.0, 3.0], [1.0, 0.0, 0.0, 4.0]]:
		aircraft.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, START_ALTITUDE, 0.0)), START_SPEED, phase[0])
		await get_tree().physics_frame
		await get_tree().physics_frame
		aircraft.control_input.throttle = phase[0]
		aircraft.control_input.pitch = phase[1]
		aircraft.control_input.roll = phase[2]
		var elapsed := 0.0
		while elapsed < phase[3]:
			await get_tree().physics_frame
			elapsed += 1.0 / Engine.physics_ticks_per_second
			var model := aircraft.flight_model
			var rates := aircraft.global_transform.basis.transposed() * aircraft.angular_velocity
			result.peak_load = maxf(result.peak_load, model.load_factor)
			result.peak_roll = maxf(result.peak_roll, absf(rad_to_deg(rates.z)))
			result.finite = result.finite and is_finite(model.airspeed) and is_finite(model.load_factor)
			result.burner_seen = result.burner_seen or aircraft.propulsion.afterburner_active
		result.alive = result.alive and aircraft.alive
	print("  %s: пик g=%.1f, крен %.0f °/с, форсаж %s" % [definition.id, result.peak_load, result.peak_roll,
			"был" if result.burner_seen else "не было"])
	aircraft.queue_free()
	await get_tree().physics_frame
	return result


func _finish() -> void:
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
