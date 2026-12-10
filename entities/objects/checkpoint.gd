class_name Checkpoint
extends Node3D
## Контрольная точка: кольцо в воздухе. Засчитывается, когда наблюдаемый самолёт оказывается
## ближе радиуса, но только пока точка активна (порядок задаёт CheckpointRoute).

signal reached(checkpoint: Checkpoint)

enum State { WAITING, ACTIVE, DONE }

const GROUP := &"checkpoints"

@export var radius: float = 300.0  ## м
## Поворот кольца вокруг вертикали, градусов: кольцо «смотрит» вдоль курса пролёта.
@export var facing_yaw_deg: float = 0.0

var checkpoint_id: StringName = &""
var state: State = State.WAITING:
	set(value):
		state = value
		_apply_state()
var watched: Node3D

var _ring: MeshInstance3D
var _material: StandardMaterial3D


func _ready() -> void:
	add_to_group(GROUP)
	_build_visual()
	_apply_state()


func _physics_process(_delta: float) -> void:
	if state != State.ACTIVE or watched == null or not is_instance_valid(watched):
		return
	if global_position.distance_to(watched.global_position) <= radius:
		state = State.DONE
		reached.emit(self)


func _build_visual() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.outer_radius = radius
	torus.inner_radius = radius * 0.94
	_ring.mesh = torus
	# Тор по умолчанию лежит горизонтально; ставим его вертикально поперёк курса.
	_ring.rotation_degrees = Vector3(90.0, facing_yaw_deg, 0.0)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.emission_enabled = true
	_ring.material_override = _material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _apply_state() -> void:
	if _material == null:
		return
	var color: Color
	match state:
		State.ACTIVE:
			color = Palette.CAUTION
		State.DONE:
			color = Color(Palette.OK, 0.35)
		_:
			color = Color(Palette.TURQUOISE, 0.5)
	_material.albedo_color = color
	_material.emission = Color(color, 1.0)
	_material.emission_energy_multiplier = 2.5 if state == State.ACTIVE else 1.0
