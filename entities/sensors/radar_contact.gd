class_name RadarContact
extends RefCounted
## Контакт радара: последнее известное положение и скорость цели. Положение при показе
## экстраполируется по скорости, поэтому метка плавно движется между проходами луча.

var target: Trackable
var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
## Время радара (Radar.time) последнего обновления.
var last_update: float = 0.0


func _init(tracked: Trackable) -> void:
	target = tracked


func update(new_position: Vector3, new_velocity: Vector3, now: float) -> void:
	position = new_position
	velocity = new_velocity
	last_update = now


func age(now: float) -> float:
	return now - last_update


func estimated_position(now: float) -> Vector3:
	return position + velocity * age(now)
