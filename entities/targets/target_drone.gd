class_name TargetDrone
extends AnimatableBody3D
## Мишень-дрон: летит по окружности с постоянной скоростью и не маневрирует.
## Годится для проверки пушки, снарядов и вспышек до появления ИИ (этап 5).

## Дрон сбит или удалён: даёт спаунеру знать, что можно создавать нового.
signal removed

const HIT_POINTS := 60.0

var velocity: Vector3 = Vector3.ZERO

var _center := Vector3.ZERO
var _radius: float = 3000.0
var _speed: float = 120.0
var _angle: float = 0.0
var _damage_model: DamageModel


## Параметры орбиты: центр (высота берётся из него), радиус, скорость и начальный угол (рад).
## Движение идёт против часовой стрелки при виде сверху.
func setup_orbit(center: Vector3, radius: float, speed: float, start_angle: float) -> void:
	_center = center
	_radius = radius
	_speed = speed
	_angle = start_angle
	_apply_position(0.0)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.0, 2.0, 7.0)
	shape.shape = box
	add_child(shape)
	_build_visual()

	_damage_model = DamageModel.new()
	_damage_model.name = "DamageModel"
	_damage_model.setup(HIT_POINTS)
	_damage_model.destroyed.connect(_on_destroyed)
	add_child(_damage_model)

	var trackable := Trackable.new()
	trackable.name = "Trackable"
	trackable.side = &"enemy"
	trackable.glow = 1.2
	add_child(trackable)


func _physics_process(delta: float) -> void:
	_apply_position(delta)


func _apply_position(delta: float) -> void:
	_angle += _speed / _radius * delta
	var offset := Vector3(cos(_angle), 0.0, sin(_angle)) * _radius
	var tangent := Vector3(-sin(_angle), 0.0, cos(_angle))
	velocity = tangent * _speed
	global_transform = Transform3D(Basis.looking_at(tangent, Vector3.UP), _center + offset)


func _on_destroyed(_source: Node3D) -> void:
	Effects.explosion(self, global_position, 18.0)
	removed.emit()
	queue_free()


func _build_visual() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.DANGER.darkened(0.2)
	material.roughness = 0.5
	var fuselage := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.6
	capsule.height = 6.0
	fuselage.mesh = capsule
	fuselage.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	fuselage.material_override = material
	add_child(fuselage)
	var wings := MeshInstance3D.new()
	var wing_mesh := BoxMesh.new()
	wing_mesh.size = Vector3(6.5, 0.1, 1.6)
	wings.mesh = wing_mesh
	wings.position = Vector3(0.0, 0.0, 0.6)
	wings.material_override = material
	add_child(wings)
	var fin := MeshInstance3D.new()
	var fin_mesh := BoxMesh.new()
	fin_mesh.size = Vector3(0.1, 1.2, 1.2)
	fin.mesh = fin_mesh
	fin.position = Vector3(0.0, 0.6, 2.3)
	fin.material_override = material
	add_child(fin)
