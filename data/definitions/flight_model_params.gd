class_name FlightModelParams
extends Resource
## Параметры полёта одного самолёта: масса, аэродинамика, двигатель и пределы системы
## дистанционного управления (FBW). Ось X самолёта — тангаж, Y — рыскание, Z — крен.

@export_group("Масса")
@export var mass_empty: float = 9200.0  ## кг, без топлива
@export var fuel_capacity: float = 3200.0  ## кг
## Моменты инерции вокруг осей X (тангаж), Y (рыскание), Z (крен), кг·м².
@export var inertia: Vector3 = Vector3(75000.0, 85000.0, 13000.0)

@export_group("Аэродинамика")
@export var wing_area: float = 27.9  ## м²
@export var lift_slope: float = 4.2  ## dCL/dα, 1/рад
@export var stall_alpha_deg: float = 26.0  ## угол атаки, после которого подъёмная сила падает
@export var drag_zero: float = 0.022  ## сопротивление при нулевой подъёмной силе
@export var induced_drag_k: float = 0.11  ## сопротивление от подъёмной силы: k·CL²
@export var wave_drag: float = 0.03  ## добавка к сопротивлению при переходе через звук
@export var side_force_slope: float = 1.0  ## боковая сила от скольжения, 1/рад

@export_group("Двигатель")
@export var thrust_idle: float = 4000.0  ## Н
@export var thrust_military: float = 76000.0  ## Н, максимальный бесфорсажный режим
@export var thrust_afterburner: float = 127000.0  ## Н
@export var fuel_flow_idle: float = 0.25  ## кг/с
@export var fuel_flow_military: float = 1.6
@export var fuel_flow_afterburner: float = 9.0
@export var spool_time: float = 2.0  ## секунд от малого газа до максимума
## Есть ли форсаж. Без форсажа весь ход РУД — от малого газа до максимума, тяга форсажа
## и его расход не используются.
@export var has_afterburner: bool = true
## Положение РУД, с которого начинается форсаж (0…1).
@export_range(0.5, 0.95) var afterburner_threshold: float = 0.8

@export_group("Система управления (FBW)")
@export var g_max: float = 9.0
@export var g_min: float = -3.0
@export var alpha_limit_deg: float = 24.0  ## предел угла атаки для тангажа вверх
@export var alpha_limit_negative_deg: float = 12.0
@export var max_pitch_rate_deg: float = 110.0  ## °/с
@export var max_roll_rate_deg: float = 240.0
@export var max_yaw_rate_deg: float = 25.0
@export var max_sideslip_deg: float = 8.0  ## скольжение при полной педали
@export var angular_accel_pitch: float = 7.0  ## предельное угловое ускорение, рад/с²
@export var angular_accel_roll: float = 14.0
@export var angular_accel_yaw: float = 4.0
## Скорость, с которой рули полностью эффективны, и ниже которой почти бессильны, м/с.
@export var control_full_speed: float = 120.0
@export var control_min_speed: float = 40.0


## Положение РУД, с которого начинается форсаж; без форсажа — 1 (весь ход до максимума).
func burner_threshold() -> float:
	return afterburner_threshold if has_afterburner else 1.0


## Наибольшая тяга у земли, Н: форсаж или максимал.
func max_thrust() -> float:
	return thrust_afterburner if has_afterburner else thrust_military


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if mass_empty <= 0.0:
		problems.append("flight: mass_empty должна быть больше нуля")
	if fuel_capacity < 0.0:
		problems.append("flight: fuel_capacity не может быть отрицательной")
	if wing_area <= 0.0:
		problems.append("flight: wing_area должна быть больше нуля")
	if lift_slope <= 0.0:
		problems.append("flight: lift_slope должна быть больше нуля")
	if thrust_military <= 0.0 or (has_afterburner and thrust_afterburner < thrust_military):
		problems.append("flight: тяга форсажа должна быть не меньше бесфорсажной")
	if alpha_limit_deg >= stall_alpha_deg:
		problems.append("flight: alpha_limit_deg должен быть меньше stall_alpha_deg")
	if inertia.x <= 0.0 or inertia.y <= 0.0 or inertia.z <= 0.0:
		problems.append("flight: моменты инерции должны быть больше нуля")
	if g_max <= 1.0 or g_min >= 1.0:
		problems.append("flight: пределы перегрузки должны охватывать 1 g")
	return problems
