class_name Units
extends RefCounted
## Единицы измерения и стандартная атмосфера (ISA). Внутри симуляции всё в СИ:
## метры, секунды, килограммы, ньютоны, радианы. Узлы и футы нужны только для вывода.

const G0 := 9.80665
const KNOT := 0.514444  ## м/с в одном узле
const FOOT := 0.3048  ## метров в футе

const SEA_LEVEL_DENSITY := 1.225
const SEA_LEVEL_TEMPERATURE := 288.15
const SEA_LEVEL_PRESSURE := 101325.0
const GAS_CONSTANT := 287.05
const LAPSE_RATE := 0.0065
const TROPOPAUSE := 11000.0
const TROPOPAUSE_TEMPERATURE := 216.65
const HEAT_CAPACITY_RATIO := 1.4
const MAX_ALTITUDE := 25000.0


static func ms_to_knots(speed: float) -> float:
	return speed / KNOT


static func ms_to_kmh(speed: float) -> float:
	return speed * 3.6


static func m_to_feet(meters: float) -> float:
	return meters / FOOT


static func temperature(altitude: float) -> float:
	var h := clampf(altitude, -500.0, MAX_ALTITUDE)
	if h <= TROPOPAUSE:
		return SEA_LEVEL_TEMPERATURE - LAPSE_RATE * h
	return TROPOPAUSE_TEMPERATURE


static func pressure(altitude: float) -> float:
	var h := clampf(altitude, -500.0, MAX_ALTITUDE)
	if h <= TROPOPAUSE:
		return SEA_LEVEL_PRESSURE * pow(temperature(h) / SEA_LEVEL_TEMPERATURE, G0 / (GAS_CONSTANT * LAPSE_RATE))
	var tropopause_pressure := SEA_LEVEL_PRESSURE * pow(
			TROPOPAUSE_TEMPERATURE / SEA_LEVEL_TEMPERATURE, G0 / (GAS_CONSTANT * LAPSE_RATE))
	return tropopause_pressure * exp(-G0 * (h - TROPOPAUSE) / (GAS_CONSTANT * TROPOPAUSE_TEMPERATURE))


## Плотность воздуха, кг/м³.
static func air_density(altitude: float) -> float:
	return pressure(altitude) / (GAS_CONSTANT * temperature(altitude))


static func speed_of_sound(altitude: float) -> float:
	return sqrt(HEAT_CAPACITY_RATIO * GAS_CONSTANT * temperature(altitude))
