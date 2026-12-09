class_name FlightControlSystem
extends Node
## Система дистанционного управления (FBW). Пилот задаёт не отклонение рулей, а желаемое:
## ручка тангажа — перегрузку (ограничена пределами g и угла атаки), ручка крена — угловую
## скорость крена, педали — скольжение. Система превращает команды в момент относительно
## центра масс. При нейтральной ручке самолёт держит 1 g по оси самолёта.

const PITCH_ALPHA_GAIN := 4.0  ## 1/с, насколько быстро угол атаки подтягивается к заданному
const RATE_RESPONSE := 9.0  ## 1/с, отклик по угловой скорости
const SIDESLIP_GAIN := 3.0  ## 1/с
const MIN_DYNAMIC_PRESSURE := 500.0  ## Па, ниже расчёт перегрузки не имеет смысла

var params: FlightModelParams

## Заданный угол атаки, рад (для HUD и отладки).
var alpha_command: float = 0.0
## Заданная перегрузка, g.
var load_command: float = 1.0
## Угол атаки у предела ограничителя (HUD подсвечивает).
var alpha_limited: bool = false


func setup(flight_params: FlightModelParams) -> void:
	params = flight_params


## Возвращает момент в мировых координатах, Н·м.
func compute_torque(state: PhysicsDirectBodyState3D, model: FlightModel,
		control: ControlInput, mass: float) -> Vector3:
	var basis := state.transform.basis
	var rates := basis.transposed() * state.angular_velocity  # локальные угловые скорости
	var speed := maxf(model.airspeed, 1.0)

	# --- Тангаж: ручка → перегрузка → угол атаки → угловая скорость ---
	load_command = 1.0 + control.pitch * ((params.g_max - 1.0) if control.pitch > 0.0 else (1.0 - params.g_min))
	var q := maxf(model.dynamic_pressure, MIN_DYNAMIC_PRESSURE)
	var lift_coefficient_command := load_command * mass * Units.G0 / (q * params.wing_area)
	var alpha_up := deg_to_rad(params.alpha_limit_deg)
	var alpha_down := -deg_to_rad(params.alpha_limit_negative_deg)
	var raw_alpha := lift_coefficient_command / params.lift_slope
	alpha_command = clampf(raw_alpha, alpha_down, alpha_up)
	alpha_limited = not is_equal_approx(alpha_command, raw_alpha)
	# Скорость, с которой вектор скорости поворачивается под действием подъёмной силы и тяжести:
	# корпус должен вращаться так же, иначе угол атаки «уплывёт».
	var path_rate := (model.lift_accel + state.total_gravity.dot(model.lift_dir)) / speed
	var pitch_rate_limit := deg_to_rad(params.max_pitch_rate_deg)
	var pitch_rate := clampf(path_rate + PITCH_ALPHA_GAIN * (alpha_command - model.alpha),
			-pitch_rate_limit, pitch_rate_limit)

	# --- Крен: положительная скорость вокруг +Z — левый крен, поэтому знак минус ---
	var roll_rate := -control.roll * deg_to_rad(params.max_roll_rate_deg)

	# --- Рыскание: педаль задаёт скольжение, система его выдерживает ---
	var sideslip_target := -control.yaw * deg_to_rad(params.max_sideslip_deg)
	var yaw_rate := clampf(SIDESLIP_GAIN * (sideslip_target - model.beta),
			-deg_to_rad(params.max_yaw_rate_deg) * 2.0, deg_to_rad(params.max_yaw_rate_deg) * 2.0)

	# --- Моменты ---
	var effectiveness := _effectiveness(model.airspeed)
	var accel := Vector3(
		clampf((pitch_rate - rates.x) * RATE_RESPONSE, -params.angular_accel_pitch, params.angular_accel_pitch),
		clampf((yaw_rate - rates.y) * RATE_RESPONSE, -params.angular_accel_yaw, params.angular_accel_yaw),
		clampf((roll_rate - rates.z) * RATE_RESPONSE, -params.angular_accel_roll, params.angular_accel_roll),
	) * effectiveness
	return basis * (accel * params.inertia)


## Рули слабеют на малой скорости.
func _effectiveness(airspeed: float) -> float:
	return lerpf(0.1, 1.0, smoothstep(params.control_min_speed, params.control_full_speed, airspeed))
