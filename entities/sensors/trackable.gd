class_name Trackable
extends Node
## Свойство «можно обнаружить», прикрепляется к телу-родителю: сторона, яркость свечения,
## размер для радара. Регистрируется в TargetRegistry. Вспышки тоже Trackable (is_flash),
## поэтому снаряды могут переключиться на них.

var side: StringName = &"enemy"
## Яркость свечения в условных единицах: 1 — самолёт на среднем режиме.
var glow: float = 1.0
## Условный размер для радара, м² (чем больше, тем дальше виден).
var radar_size: float = 5.0
var is_flash: bool = false
## Свечение двигателя сзади: со стороны хвоста цель видна лучше, чем в лоб.
var directional_glow: bool = true
var velocity: Vector3 = Vector3.ZERO
var forward: Vector3 = Vector3.FORWARD

var body: Node3D
var _registry: TargetRegistry


func _ready() -> void:
	body = get_parent() as Node3D
	_registry = TargetRegistry.find(self)
	if _registry == null:
		push_warning("Trackable: в сцене нет TargetRegistry, «%s» не будет виден снарядам и радару" % body.name)
		return
	_registry.register(self)


func _exit_tree() -> void:
	if _registry != null:
		_registry.unregister(self)


func _physics_process(_delta: float) -> void:
	if body is RigidBody3D:
		velocity = (body as RigidBody3D).linear_velocity
	elif body.get(&"velocity") is Vector3:
		velocity = body.get(&"velocity")
	forward = -body.global_transform.basis.z


func world_position() -> Vector3:
	return body.global_position


## Яркость свечения для наблюдателя в точке from.
func glow_towards(from: Vector3) -> float:
	if not directional_glow:
		return glow
	var to_viewer := (from - world_position()).normalized()
	var rear_view := clampf(-forward.dot(to_viewer), 0.0, 1.0)
	return glow * (0.5 + 0.5 * rear_view)
