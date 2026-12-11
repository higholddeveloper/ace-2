class_name Bomb
extends Node3D
## Бомба свободного падения: летит по параболе от точки сброса (без сопротивления воздуха,
## аркадно) и срабатывает при ударе о землю или наземную мишень. Положение считается
## по формуле от времени полёта, поэтому прицел (predict_impact) предсказывает точку падения
## той же формулой и совпадает с настоящим падением.

const GRAVITY := Vector3(0.0, -Units.G0, 0.0)
const MAX_FLIGHT_TIME := 90.0  ## с, затем бомба исчезает
const OWNER_GRACE_TIME := 1.0  ## с, первое время не задевает свой самолёт
const PREDICT_STEP := 0.2  ## с, шаг хорды при предсказании точки падения
## Бомба отделяется от подвески вниз с этой скоростью, м/с.
const RELEASE_PUSH := Vector3(0.0, -2.0, 0.0)

var definition: WeaponDefinition
var age: float = 0.0
var start_position: Vector3 = Vector3.ZERO
var start_velocity: Vector3 = Vector3.ZERO

var _shooter: Node3D
var _done: bool = false


## Вызывается сразу после создания и до добавления в дерево.
func drop_setup(weapon: WeaponDefinition, shooter: Node3D, start: Vector3, velocity: Vector3) -> void:
	definition = weapon
	_shooter = shooter
	start_position = start
	start_velocity = velocity
	position = start


func _ready() -> void:
	global_position = start_position
	_build_visual()
	_orient(start_velocity)


## Положение бомбы через time секунд после сброса.
static func position_at(start: Vector3, velocity: Vector3, time: float) -> Vector3:
	return start + velocity * time + GRAVITY * (0.5 * time * time)


func _physics_process(delta: float) -> void:
	if _done:
		return
	var previous := position_at(start_position, start_velocity, age)
	age += delta
	if age > MAX_FLIGHT_TIME:
		queue_free()
		return
	var next := position_at(start_position, start_velocity, age)
	var hit := _raycast(previous, next)
	if not hit.is_empty():
		_burst(hit["position"])
		return
	global_position = next
	_orient(start_velocity + GRAVITY * age)


## Точка падения бомбы, сброшенной из start со скоростью velocity: {"point", "time"} или
## пустой словарь, если за max_time она ни во что не попала.
static func predict_impact(space: PhysicsDirectSpaceState3D, start: Vector3, velocity: Vector3,
		exclude: Array[RID] = [], max_time: float = 60.0) -> Dictionary:
	var time := 0.0
	var previous := start
	while time < max_time:
		time += PREDICT_STEP
		var next := position_at(start, velocity, time)
		var query := PhysicsRayQueryParameters3D.create(previous, next)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			var segment := next - previous
			var along := 0.0 if segment.length_squared() < 0.0001 else (point - previous).length() / segment.length()
			return {"point": point, "time": time - PREDICT_STEP * (1.0 - along)}
		previous = next
	return {}


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	if _shooter is CollisionObject3D and age < OWNER_GRACE_TIME:
		query.exclude = [(_shooter as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## Срабатывание: урон наземным мишеням и всем целям в радиусе, полный в ядре (30% радиуса),
## дальше линейный спад.
func _burst(point: Vector3) -> void:
	if _done:
		return
	_done = true
	var source := _shooter if is_instance_valid(_shooter) else null
	var bodies: Array[Node] = get_tree().get_nodes_in_group(GroundTarget.GROUP)
	var registry := TargetRegistry.find(self)
	if registry != null:
		for candidate in registry.all():
			if not candidate.is_flash:
				bodies.append(candidate.body)
	for body in bodies:
		var node := body as Node3D
		if node == null or not is_instance_valid(node) or node == _shooter:
			continue
		var distance := node.global_position.distance_to(point)
		if distance > definition.blast_radius:
			continue
		var core := definition.blast_radius * 0.3
		var falloff := 1.0 if distance <= core else 1.0 - (distance - core) / (definition.blast_radius - core)
		var damage_model := DamageModel.of(node)
		if damage_model != null:
			damage_model.take_damage(definition.damage * falloff, source)
	Effects.explosion(self, point, definition.blast_radius * 0.6)
	EventBus.impact.emit(point, &"bomb")
	queue_free()


func _orient(velocity: Vector3) -> void:
	if velocity.length_squared() < 1.0:
		return
	var up := Vector3.UP if absf(velocity.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	global_basis = Basis.looking_at(velocity, up)


func _build_visual() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.METAL
	material.metallic = 0.4
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.22
	capsule.height = 2.2
	body.mesh = capsule
	body.material_override = material
	body.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(body)
	for index in 4:
		var fin := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.04, 0.5, 0.35)
		fin.mesh = box
		fin.material_override = material
		fin.position = Vector3(0.0, 0.0, 1.0)
		fin.rotation_degrees = Vector3(0.0, 0.0, 45.0 + 90.0 * index)
		fin.translate_object_local(Vector3(0.0, 0.25, 0.0))
		add_child(fin)
