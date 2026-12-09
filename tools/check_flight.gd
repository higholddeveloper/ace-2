extends Node
## Проверка модели полёта без графики: прогоняет сценарии, печатает установившиеся значения
## и проверяет базовые ожидания (отклик на органы управления, конечность чисел, исправность самолёта).
## Запускается как сцена, чтобы были доступны автозагрузки. Из папки проекта:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_flight.tscn
## Код выхода: 0 — всё в порядке, 1 — есть проваленные проверки.
## Engine.time_scale не трогаем: он растягивает и шаг физики, а результаты нужны при штатных 1/60 с.

const START_ALTITUDE := 5000.0
const START_SPEED := 220.0

var _aircraft: Aircraft
var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var definition := load("res://data/aircraft/striker_s1.tres") as AircraftDefinition
	print("Проблемы определения: ", definition.validate())
	add_child(TargetRegistry.new())
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = definition
	add_child(_aircraft)

	var neutral := await _scenario("Нейтральная ручка, РУД 70%", 0.7, 0.0, 0.0, 0.0, 10.0)
	var pull := await _scenario("Полная ручка на себя, РУД 100%", 1.0, 1.0, 0.0, 0.0, 6.0)
	var push := await _scenario("Полная ручка от себя", 0.7, -1.0, 0.0, 0.0, 3.0)
	var roll := await _scenario("Полный крен вправо", 0.7, 0.0, 1.0, 0.0, 2.0)
	var yaw := await _scenario("Правая педаль", 0.7, 0.0, 0.0, 1.0, 3.0)
	var burner := await _scenario("Максимальный форсаж, ручка нейтрально, 60 с", 1.0, 0.0, 0.0, 0.0, 60.0)
	var idle := await _scenario("Малый газ, нейтрально, 25 с (потеря скорости)", 0.0, 0.0, 0.0, 0.0, 25.0)

	print("\n== Проверки")
	_check(definition.validate().is_empty(), "определение самолёта без проблем")
	for result: Dictionary in [neutral, pull, push, roll, yaw, burner, idle]:
		_check(result.finite, "«%s»: значения конечны" % result.title)
		_check(result.alive, "«%s»: самолёт цел" % result.title)
	_check(pull.peak_load > neutral.peak_load, "ручка на себя даёт бо́льшую перегрузку, чем нейтральная")
	_check(roll.peak_roll_rate > neutral.peak_roll_rate, "ручка крена даёт бо́льшую скорость крена, чем нейтральная")
	_check(burner.end_thrust > idle.end_thrust, "тяга на форсаже больше, чем на малом газу")
	_check(idle.end_speed < START_SPEED, "на малом газу скорость падает")

	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _scenario(title: String, throttle: float, pitch: float, roll: float, yaw: float, seconds: float) -> Dictionary:
	_aircraft.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, START_ALTITUDE, 0.0)), START_SPEED, throttle)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var control := _aircraft.control_input
	control.pitch = pitch
	control.roll = roll
	control.yaw = yaw
	control.throttle = throttle
	var elapsed := 0.0
	var peak_load := 0.0
	var peak_alpha := 0.0
	var peak_roll_rate := 0.0
	var next_report := 0.0
	var finite := true
	print("\n== ", title)
	while elapsed < seconds:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		var model := _aircraft.flight_model
		var local_rates := _aircraft.global_transform.basis.transposed() * _aircraft.angular_velocity
		peak_load = maxf(peak_load, model.load_factor)
		peak_alpha = maxf(peak_alpha, rad_to_deg(model.alpha))
		peak_roll_rate = maxf(peak_roll_rate, absf(rad_to_deg(local_rates.z)))
		finite = finite and is_finite(model.airspeed) and is_finite(model.load_factor) and is_finite(model.altitude)
		if elapsed >= next_report:
			next_report += maxf(seconds / 4.0, 1.0)
			print("  t=%5.1f  v=%5.0f м/с (M %.2f)  h=%6.0f м  vy=%6.1f  α=%5.1f°  β=%5.1f°  g=%4.1f  тяга=%3.0f кН  топл=%4.0f" % [
				elapsed, model.airspeed, model.mach, model.altitude, _aircraft.linear_velocity.y,
				rad_to_deg(model.alpha), rad_to_deg(model.beta), model.load_factor,
				_aircraft.propulsion.thrust / 1000.0, _aircraft.propulsion.fuel])
	print("  пик: g=%.1f  α=%.1f°  скорость крена=%.0f °/с" % [peak_load, peak_alpha, peak_roll_rate])
	return {
		"title": title,
		"peak_load": peak_load,
		"peak_roll_rate": peak_roll_rate,
		"end_speed": _aircraft.flight_model.airspeed,
		"end_thrust": _aircraft.propulsion.thrust,
		"alive": _aircraft.alive,
		"finite": finite,
	}


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
