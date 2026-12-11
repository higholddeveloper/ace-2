class_name Propulsion
extends Node
## Двигатель: выход на режим с задержкой, форсаж, расход топлива, зависимость тяги от высоты.

var params: FlightModelParams
## Топливо, кг.
var fuel: float = 0.0
## Текущий режим 0…1 (то же, что положение РУД, но с инерцией).
var power: float = 0.0
var thrust: float = 0.0
var afterburner_active: bool = false


func setup(flight_params: FlightModelParams) -> void:
	params = flight_params
	refuel()


func refuel() -> void:
	fuel = params.fuel_capacity


func fuel_fraction() -> float:
	return fuel / params.fuel_capacity if params.fuel_capacity > 0.0 else 0.0


## Возвращает тягу, Н. density_ratio — плотность воздуха относительно уровня моря.
func update(delta: float, throttle: float, density_ratio: float, mach: float) -> float:
	power = move_toward(power, clampf(throttle, 0.0, 1.0), delta / params.spool_time)
	afterburner_active = params.has_afterburner and power > params.afterburner_threshold and fuel > 0.0

	var burn := _blend(power, params.fuel_flow_idle, params.fuel_flow_military, params.fuel_flow_afterburner)
	fuel = maxf(fuel - burn * delta, 0.0)
	if fuel <= 0.0:
		afterburner_active = false
		thrust = 0.0
		return 0.0

	var sea_level_thrust := _blend(power, params.thrust_idle, params.thrust_military, params.thrust_afterburner)
	# Тяга падает с плотностью воздуха и немного растёт со скоростным напором.
	thrust = sea_level_thrust * pow(density_ratio, 0.75) * (1.0 + 0.25 * minf(mach, 1.5))
	return thrust


## Интерполяция по трём опорным значениям: малый газ → максимум → форсаж
## (без форсажа — только малый газ → максимум).
func _blend(level: float, idle: float, military: float, afterburner: float) -> float:
	var threshold := params.burner_threshold()
	if level >= 1.0 and threshold >= 1.0:
		return military
	if level <= threshold:
		return lerpf(idle, military, level / threshold)
	return lerpf(military, afterburner, (level - threshold) / (1.0 - threshold))
