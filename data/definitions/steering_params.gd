class_name SteeringParams
extends Resource
## Параметры слежения снаряда за целью: датчик, доворот, двигатель, радиус срабатывания.

## Тип датчика: glow — следит за яркостью свечения; signal добавится на этапе 4.
@export var tracker_kind: StringName = &"glow"
@export_group("Датчик")
## Предел отклонения цели от оси снаряда, градусов.
@export var view_limit_deg: float = 40.0
## Узкий конус вокруг текущей цели: всё, что в нём, снаряд может принять за цель.
@export var focus_cone_deg: float = 4.0
## Дальность захвата цели с яркостью 1 при виде сзади, м (растёт как корень из яркости).
@export var lock_range: float = 7000.0
## Доля яркости вспышки, которую снаряд отбрасывает: 0 — как есть, 1 — игнорирует.
@export_range(0.0, 1.0) var flash_resistance: float = 0.6
@export_group("Доворот")
@export var turn_gain: float = 4.0
@export var max_g: float = 35.0
@export_group("Двигатель")
@export var burn_time: float = 5.0  ## с
@export var motor_accel: float = 220.0  ## м/с² вдоль оси при работе двигателя
@export var drag_k: float = 0.00004  ## торможение: a = k·v² (1/м)
@export var max_flight_time: float = 25.0  ## с, затем снаряд исчезает
@export_group("Попадание")
@export var ready_time: float = 0.8  ## с после пуска до включения срабатывания рядом с целью
@export var hit_radius: float = 12.0  ## м, радиус срабатывания рядом с целью


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if view_limit_deg <= 0.0 or focus_cone_deg <= 0.0:
		problems.append("steering: углы обзора датчика должны быть больше нуля")
	if lock_range <= 0.0:
		problems.append("steering: lock_range должна быть больше нуля")
	if burn_time <= 0.0 or motor_accel <= 0.0 or max_flight_time <= burn_time:
		problems.append("steering: проверьте burn_time, motor_accel и max_flight_time")
	return problems
