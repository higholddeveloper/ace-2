class_name FlightModel
extends Node
## Аэродинамика: подъёмная сила, сопротивление, боковая сила и тяга, приложенные к телу самолёта.
## Модель полуаркадная: силы физически осмысленные, а устойчивость и управляемость
## обеспечивает FlightControlSystem.
## Оси самолёта: нос — −Z, правое крыло — +X, верх — +Y.

var params: FlightModelParams

# --- Состояние, пересчитываемое каждый физический шаг ---
var altitude: float = 0.0  ## м над уровнем моря
var density: float = Units.SEA_LEVEL_DENSITY
var density_ratio: float = 1.0
var airspeed: float = 0.0  ## м/с
var mach: float = 0.0
var dynamic_pressure: float = 0.0  ## Па
var alpha: float = 0.0  ## угол атаки, рад
var beta: float = 0.0  ## угол скольжения, рад (+ — поток справа)
var velocity_dir: Vector3 = Vector3.FORWARD
## Направление подъёмной силы (перпендикулярно потоку, в плоскости симметрии самолёта).
var lift_dir: Vector3 = Vector3.UP
var lift_accel: float = 0.0  ## подъёмная сила на единицу массы, м/с²
## Нормальная перегрузка по оси самолёта (то, что чувствует пилот), g.
var load_factor: float = 1.0

var _stall_alpha: float


func setup(flight_params: FlightModelParams) -> void:
	params = flight_params
	_stall_alpha = deg_to_rad(params.stall_alpha_deg)


## Обновляет атмосферу и углы потока по состоянию тела.
func update_kinematics(state: PhysicsDirectBodyState3D) -> void:
	var xform := state.transform
	var velocity := state.linear_velocity
	altitude = xform.origin.y
	density = Units.air_density(altitude)
	density_ratio = density / Units.SEA_LEVEL_DENSITY
	airspeed = velocity.length()
	mach = airspeed / Units.speed_of_sound(altitude)
	dynamic_pressure = 0.5 * density * airspeed * airspeed

	if airspeed < 0.5:
		alpha = 0.0
		beta = 0.0
		velocity_dir = -xform.basis.z
		lift_dir = xform.basis.y
		return

	velocity_dir = velocity / airspeed
	var local_velocity := xform.basis.transposed() * velocity
	alpha = atan2(-local_velocity.y, -local_velocity.z)
	beta = asin(clampf(local_velocity.x / airspeed, -1.0, 1.0))
	var lift_axis := xform.basis.x.cross(velocity_dir)
	lift_dir = lift_axis.normalized() if lift_axis.length_squared() > 0.0001 else xform.basis.y


## Прикладывает аэродинамические силы и тягу. thrust — Н вдоль носа.
func apply_forces(state: PhysicsDirectBodyState3D, mass: float, thrust: float) -> void:
	var basis := state.transform.basis
	var thrust_force := -basis.z * thrust
	var total := thrust_force
	lift_accel = 0.0

	if airspeed >= 0.5:
		var q_s := dynamic_pressure * params.wing_area
		var lift_coefficient := lift_coefficient_at(alpha)
		var lift := q_s * lift_coefficient
		var drag := q_s * _drag_coefficient(lift_coefficient)
		var side := -q_s * params.side_force_slope * beta

		lift_accel = lift / mass
		total += lift_dir * lift - velocity_dir * drag + basis.x * side

	state.apply_central_force(total)
	load_factor = total.dot(basis.y) / (mass * Units.G0)


## Коэффициент подъёмной силы: линейный до срыва, затем плавное падение до плоской пластины.
func lift_coefficient_at(angle: float) -> float:
	var linear := params.lift_slope * clampf(angle, -_stall_alpha, _stall_alpha)
	var stalled := sin(2.0 * angle)
	return lerpf(linear, stalled, _stall_blend(angle))


func _drag_coefficient(lift_coefficient: float) -> float:
	var coefficient := params.drag_zero + params.induced_drag_k * lift_coefficient * lift_coefficient
	coefficient += params.wave_drag * clampf((mach - 0.85) / 0.35, 0.0, 1.0)
	var s := sin(alpha)
	coefficient += 1.2 * s * s * _stall_blend(alpha)
	return coefficient


## 0 — течение безотрывное, 1 — полный срыв.
func _stall_blend(angle: float) -> float:
	return smoothstep(_stall_alpha, _stall_alpha + 0.35, absf(angle))
