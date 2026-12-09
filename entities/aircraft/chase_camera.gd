class_name ChaseCamera
extends Camera3D
## Камера погони: следует за самолётом сзади и сверху, плавно доворачиваясь вслед за курсом.
## Крен самолёта передаётся лишь частично, чтобы горизонт не раскачивался.

const FOLLOW_RATE := 5.0  ## 1/с, как быстро камера догоняет ориентацию самолёта
const ROLL_FOLLOW := 0.3  ## 0 — горизонт всегда ровный, 1 — камера крутится вместе с самолётом
const FOV_SLOW := 68.0
const FOV_FAST := 82.0
const FOV_FAST_SPEED := 450.0  ## м/с

@export var target: Aircraft
@export var distance: float = 17.0
@export var height: float = 4.5
@export var look_ahead: float = 45.0

var _orientation := Quaternion.IDENTITY


func _ready() -> void:
	near = 0.5
	far = 80000.0
	# Камера двигается в _process и берёт интерполированное положение самолёта сама.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current = true


## Мгновенно ставит камеру за самолёт (после запуска и повторного вылета).
func snap() -> void:
	if target == null:
		return
	_orientation = _desired_orientation(target.global_transform)
	_place(target.global_transform)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var aircraft_transform := target.get_global_transform_interpolated()
	var desired := _desired_orientation(aircraft_transform)
	_orientation = _orientation.slerp(desired, 1.0 - exp(-FOLLOW_RATE * delta))
	_place(aircraft_transform)
	fov = lerpf(FOV_SLOW, FOV_FAST, clampf(target.linear_velocity.length() / FOV_FAST_SPEED, 0.0, 1.0))


func _desired_orientation(aircraft_transform: Transform3D) -> Quaternion:
	var forward := -aircraft_transform.basis.z
	var up := Vector3.UP.lerp(aircraft_transform.basis.y, ROLL_FOLLOW).normalized()
	if absf(forward.dot(Vector3.UP)) > 0.999:
		up = aircraft_transform.basis.y
	return Basis.looking_at(forward, up).get_rotation_quaternion()


func _place(aircraft_transform: Transform3D) -> void:
	var camera_basis := Basis(_orientation)
	var position_now := aircraft_transform.origin + camera_basis * Vector3(0.0, height, distance)
	var aim := aircraft_transform.origin - camera_basis.z * look_ahead
	global_transform = Transform3D(Basis.looking_at(aim - position_now, camera_basis.y), position_now)
