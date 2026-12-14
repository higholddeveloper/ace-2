class_name Projectile
extends Node3D
## Снаряд, который догоняет яркую цель. Летит без физического тела: считает положение сам,
## плавно доворачивает к цели (CurveSteering), срабатывает рядом с целью или при ударе.
## Цель берёт из TargetRegistry, о стрелке знает только сторону.

const TRAIL_COLORS: Array[Color] = [Color(1.0, 0.8, 0.45, 0.0), Color(0.9, 0.9, 0.88, 0.5), Color(0.75, 0.78, 0.8, 0.3), Color(0.7, 0.72, 0.75, 0.0)]
const GRAVITY := Vector3(0.0, -Units.G0, 0.0)
const NO_TARGET_TIMEOUT := 4.0  ## с без цели, затем снаряд исчезает

var definition: WeaponDefinition
var velocity: Vector3 = Vector3.ZERO
var side: StringName = &"player"
var age: float = 0.0
var tracker: TargetTracker

var _steering: SteeringParams
var _shooter: Node3D
var _registry: TargetRegistry
var _trail: CPUParticles3D
var _flame: Node3D
var _no_target_time: float = 0.0
var _burst_done: bool = false


## Вызывается сразу после создания и до добавления в дерево.
func launch_setup(weapon: WeaponDefinition, shooter: Node3D, shooter_side: StringName,
		target: Trackable, start: Transform3D, start_velocity: Vector3) -> void:
	definition = weapon
	_steering = weapon.steering
	_shooter = shooter
	side = shooter_side
	velocity = start_velocity
	tracker = TargetTracker.new(_steering, side, target)
	transform = start


## Кто пустил снаряд; null, если стрелок уже удалён.
func shooter() -> Node3D:
	return _shooter if is_instance_valid(_shooter) else null


func _ready() -> void:
	_registry = TargetRegistry.find(self)
	_build_visual()


func _physics_process(delta: float) -> void:
	if _burst_done:
		return
	age += delta
	if age > _steering.max_flight_time:
		_burst(global_position)
		return

	var forward := -global_transform.basis.z
	var target := tracker.update(_registry, global_position, forward)
	if _trail != null:
		_trail.emitting = age < _steering.burn_time
	if _flame != null:
		_flame.visible = age < _steering.burn_time
		_flame.scale = Vector3(1.0, 1.0, 3.5 + 1.2 * sin(age * 70.0))

	var accel := GRAVITY - velocity * velocity.length() * _steering.drag_k
	if age < _steering.burn_time:
		accel += forward * _steering.motor_accel
	if target != null:
		_no_target_time = 0.0
		accel += CurveSteering.turn_accel(global_position, velocity,
				target.world_position(), target.velocity, _steering.turn_gain, _steering.max_g * Units.G0)
	else:
		_no_target_time += delta
		if _no_target_time > NO_TARGET_TIMEOUT:
			_burst(global_position)
			return
	velocity += accel * delta

	var previous := global_position
	var next := previous + velocity * delta
	var hit := _raycast(previous, next)
	if not hit.is_empty():
		_burst(hit["position"])
		return
	if age >= _steering.ready_time and _close_pass(previous, next):
		return

	if velocity.length_squared() > 1.0:
		var up := Vector3.UP if absf(velocity.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		global_transform = Transform3D(Basis.looking_at(velocity, up), next)
	else:
		global_position = next


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	if _shooter is CollisionObject3D and age < 1.5:
		query.exclude = [(_shooter as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## Срабатывание рядом с целью: в точке отрезка пути, ближайшей к цели, если она в пределах радиуса.
func _close_pass(from: Vector3, to: Vector3) -> bool:
	if _registry == null:
		return false
	var segment := to - from
	var length_squared := segment.length_squared()
	for candidate in _registry.all():
		if candidate.is_flash or candidate.side == side:
			continue
		var position := candidate.world_position()
		var along := 0.0 if length_squared < 0.0001 else clampf((position - from).dot(segment) / length_squared, 0.0, 1.0)
		var closest := from + segment * along
		if closest.distance_to(position) <= _steering.hit_radius:
			_burst(closest)
			return true
	return false


func _burst(point: Vector3) -> void:
	if _burst_done:
		return
	_burst_done = true
	if _registry != null:
		for candidate in _registry.all():
			if candidate.is_flash:
				continue
			var distance := candidate.world_position().distance_to(point)
			if distance > definition.blast_radius:
				continue
			# Полный урон в центре (30% радиуса), дальше линейный спад.
			var core := definition.blast_radius * 0.3
			var falloff := 1.0 if distance <= core else 1.0 - (distance - core) / (definition.blast_radius - core)
			var damage_model := DamageModel.of(candidate.body)
			if damage_model != null:
				damage_model.take_damage(definition.damage * falloff, _shooter if is_instance_valid(_shooter) else null)
	Effects.explosion(self, point, definition.blast_radius * 0.5)
	_leave_trail()
	queue_free()


func _build_visual() -> void:
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.07
	mesh.height = 2.9
	body.mesh = mesh
	body.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.TEXT
	material.metallic = 0.3
	material.roughness = 0.5
	body.material_override = material
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

	if not EffectKit.visuals_enabled():
		return
	# Дымный след: мягкие спрайты, тянется за ракетой в мировых координатах.
	_trail = EffectKit.particles(70, 2.4, false)
	_trail.name = "Trail"
	_trail.position = Vector3(0.0, 0.0, 1.5)
	_trail.direction = Vector3(0.0, 0.0, 1.0)
	_trail.spread = 6.0
	_trail.initial_velocity_min = 0.5
	_trail.initial_velocity_max = 2.0
	_trail.scale_amount_min = 1.1
	_trail.scale_amount_max = 1.8
	_trail.scale_amount_curve = EffectKit.size_curve(0.35, 0.8, 1.6, 0.3)
	_trail.color_ramp = EffectKit.ramp(TRAIL_COLORS)
	_trail.emitting = true
	add_child(_trail)

	# Огонь мотора: короткий конус позади корпуса, пока горит двигатель.
	_flame = EffectKit.flame_cone(0.16, Color(1.0, 0.6, 0.2, 1.0), 1.1)
	_flame.position = Vector3(0.0, 0.0, 1.45)
	_flame.scale = Vector3(1.0, 1.0, 4.0)
	add_child(_flame)


## Дымовой след не обрывается вместе с ракетой: переходит в сцену и догорает сам.
func _leave_trail() -> void:
	if _trail == null or not is_inside_tree():
		return
	_trail.emitting = false
	var root := get_tree().current_scene
	if root == null:
		return
	var at := _trail.global_position
	remove_child(_trail)
	root.add_child(_trail)
	_trail.global_position = at
	var tween := _trail.create_tween()
	tween.tween_interval(_trail.lifetime + 0.2)
	tween.tween_callback(_trail.queue_free)
	_trail = null
