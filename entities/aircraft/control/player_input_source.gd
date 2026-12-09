class_name PlayerInputSource
extends Node
## Источник управления игрока: читает клавиатуру и геймпад и заполняет ControlInput самолёта.
## Клавиши дают ступенчатый ввод, поэтому оси сглаживаются; на геймпаде это почти незаметно.

const ATTACK_RATE := 4.0  ## 1/с, отклонение ручки при нажатии клавиши
const RELEASE_RATE := 8.0  ## 1/с, возврат ручки в нейтраль
const STICK_EXPO := 0.35  ## 0 — линейно, 1 — квадратичная кривая (мягче у центра)
const THROTTLE_RATE := 0.4  ## РУД в секунду при полной команде

@export var target: Aircraft


func _physics_process(delta: float) -> void:
	if target == null or not target.alive:
		return
	var control := target.control_input
	control.pitch = _approach(control.pitch, Input.get_axis(&"pitch_down", &"pitch_up"), delta)
	control.roll = _approach(control.roll, Input.get_axis(&"roll_left", &"roll_right"), delta)
	control.yaw = _approach(control.yaw, Input.get_axis(&"yaw_left", &"yaw_right"), delta)
	var throttle_axis := Input.get_action_strength(&"throttle_up") - Input.get_action_strength(&"throttle_down")
	control.throttle = clampf(control.throttle + throttle_axis * THROTTLE_RATE * delta, 0.0, 1.0)

	control.fire_gun = Input.is_action_pressed(&"fire_gun")
	for pair: Array in [
		[&"fire_weapon", ControlInput.FIRE_WEAPON],
		[&"weapon_next", ControlInput.WEAPON_NEXT],
		[&"target_next", ControlInput.TARGET_NEXT],
		[&"target_lock", ControlInput.TARGET_CLEAR],
		[&"shield_flash", ControlInput.RELEASE_FLASH],
		[&"radar_range", ControlInput.RADAR_RANGE],
	]:
		if Input.is_action_just_pressed(pair[0] as StringName):
			control.pulse(pair[1] as StringName)


## Плавно ведёт значение к цели и применяет экспоненциальную кривую ручки.
func _approach(current: float, goal: float, delta: float) -> float:
	var rate := ATTACK_RATE if absf(goal) > absf(current) else RELEASE_RATE
	return _shape(move_toward(_unshape(current), goal, rate * delta))


func _shape(value: float) -> float:
	return signf(value) * (STICK_EXPO * value * value + (1.0 - STICK_EXPO) * absf(value))


## Обратное преобразование нужно, чтобы сглаживание шло по «сырой» оси, а не по кривой.
func _unshape(value: float) -> float:
	var magnitude := absf(value)
	if is_zero_approx(STICK_EXPO):
		return value
	var raw := (-(1.0 - STICK_EXPO) + sqrt((1.0 - STICK_EXPO) * (1.0 - STICK_EXPO) + 4.0 * STICK_EXPO * magnitude)) / (2.0 * STICK_EXPO)
	return signf(value) * raw
