class_name CurveSteering
extends RefCounted
## Доворот на цель: поперечное ускорение пропорционально тому, как быстро цель «уходит в
## сторону» на фоне сближения. Если направление на цель не меняется, снаряд идёт прямо на неё.


## Требуемое поперечное ускорение снаряда, м/с², не больше max_accel.
static func turn_accel(projectile_position: Vector3, projectile_velocity: Vector3,
		target_position: Vector3, target_velocity: Vector3,
		turn_gain: float, max_accel: float) -> Vector3:
	var line_of_sight := target_position - projectile_position
	var distance := line_of_sight.length()
	if distance < 1.0:
		return Vector3.ZERO
	var relative_velocity := target_velocity - projectile_velocity
	var rotation_rate := line_of_sight.cross(relative_velocity) / (distance * distance)
	var closing_speed := -line_of_sight.dot(relative_velocity) / distance
	var command := turn_gain * maxf(closing_speed, 0.0) * rotation_rate.cross(line_of_sight / distance)
	return command.limit_length(max_accel)
