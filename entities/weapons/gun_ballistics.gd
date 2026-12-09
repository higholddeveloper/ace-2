class_name GunBallistics
extends Node3D
## Снаряды пушки. Это не физические тела: каждый шаг физики снаряд проверяется лучом от
## прежнего положения к новому, на него действует тяжесть. Трассеры (каждый N-й снаряд)
## рисуются одним MultiMesh. Попадание передаёт урон DamageModel того, во что попали.

const MAX_TRACERS := 256
const TRACER_LENGTH := 14.0  ## м

var definition: WeaponDefinition

var _shooter: CollisionObject3D
var _positions: Array[Vector3] = []
var _velocities: Array[Vector3] = []
var _ages: Array[float] = []
var _is_tracer: Array[bool] = []
var _fired: int = 0
var _tracers: MultiMesh


func setup(weapon: WeaponDefinition, shooter: CollisionObject3D) -> void:
	definition = weapon
	_shooter = shooter


func _ready() -> void:
	top_level = true  # снаряды живут в мировых координатах, а не в системе самолёта
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.12, 0.12, TRACER_LENGTH)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffe27a")
	mesh.material = material
	_tracers = MultiMesh.new()
	_tracers.transform_format = MultiMesh.TRANSFORM_3D
	_tracers.mesh = mesh
	_tracers.instance_count = MAX_TRACERS
	_tracers.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = "Tracers"
	instance.multimesh = _tracers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-20000.0, -20000.0, -20000.0), Vector3(40000.0, 40000.0, 40000.0))
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(instance)
	global_transform = Transform3D.IDENTITY


## Выпускает снаряд из точки с заданной скоростью (в мировых координатах).
func fire_round(origin: Vector3, velocity: Vector3) -> void:
	_fired += 1
	_positions.append(origin)
	_velocities.append(velocity)
	_ages.append(0.0)
	_is_tracer.append(_fired % maxi(definition.tracer_every, 1) == 0)


func active_rounds() -> int:
	return _positions.size()


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var tracer_count := 0
	var index := _positions.size() - 1
	while index >= 0:
		_ages[index] += delta
		var velocity := _velocities[index] + Vector3(0.0, -Units.G0, 0.0) * delta
		var previous := _positions[index]
		var next := previous + velocity * delta

		var query := PhysicsRayQueryParameters3D.create(previous, next)
		if _shooter != null:
			query.exclude = [_shooter.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			_on_hit(hit)
			_remove(index)
		elif _ages[index] > definition.projectile_lifetime:
			_remove(index)
		else:
			_positions[index] = next
			_velocities[index] = velocity
			if _is_tracer[index] and tracer_count < MAX_TRACERS:
				_tracers.set_instance_transform(tracer_count, _tracer_transform(next, velocity))
				tracer_count += 1
		index -= 1
	_tracers.visible_instance_count = tracer_count


func _on_hit(hit: Dictionary) -> void:
	var collider := hit["collider"] as Node
	var damage_model := DamageModel.of(collider) if collider != null else null
	if damage_model != null:
		damage_model.take_damage(definition.damage, _shooter)
	Effects.spark(self, hit["position"])


func _tracer_transform(position: Vector3, velocity: Vector3) -> Transform3D:
	var direction := velocity.normalized()
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	# Хвост трассера тянется назад по траектории.
	return Transform3D(Basis.looking_at(direction, up), position - direction * TRACER_LENGTH * 0.5)


## Удаление обменом с последним элементом: порядок снарядов не важен.
func _remove(index: int) -> void:
	var last := _positions.size() - 1
	_positions[index] = _positions[last]
	_velocities[index] = _velocities[last]
	_ages[index] = _ages[last]
	_is_tracer[index] = _is_tracer[last]
	_positions.pop_back()
	_velocities.pop_back()
	_ages.pop_back()
	_is_tracer.pop_back()
