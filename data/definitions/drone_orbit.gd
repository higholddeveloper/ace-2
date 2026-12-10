class_name DroneOrbit
extends Resource
## Орбита мишени-дрона в задании: дрон летит по окружности с постоянной скоростью.
## Игрок стартует в (0, высота старта, 0) курсом на −Z.

@export var center: Vector3 = Vector3(0.0, 2000.0, -5000.0)  ## центр орбиты; высота полёта берётся из него
@export var radius: float = 2500.0  ## м
@export var speed: float = 130.0  ## м/с
@export_range(0.0, 360.0) var start_angle_deg: float = 0.0


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if radius <= 0.0:
		problems.append("орбита: радиус должен быть больше нуля")
	if speed <= 0.0:
		problems.append("орбита: скорость должна быть больше нуля")
	return problems
