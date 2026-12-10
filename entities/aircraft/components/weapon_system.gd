class_name WeaponSystem
extends Node
## Оснащение самолёта: пушка, подвесные снаряды, выбор цели и захват. Читает команды из
## ControlInput. Снаряд можно пустить только по захваченной цели: цель должна быть
## в конусе перед носом и в пределах дальности захвата снаряда.

const GUN_OFFSET := Vector3(0.0, 0.15, -4.8)
const LOCK_CONE_DEG := 25.0
const SELECT_CONE_DEG := 25.0  ## конус выбора цели перед носом
const DESIGNATION_RANGE := 15000.0
const PROJECTILE_DROP := Vector3(0.0, -0.5, 0.0)
const PROJECTILE_LAUNCH_SPEED := 30.0  ## м/с сверх скорости самолёта

var aircraft: Aircraft
var gun_definition: WeaponDefinition
var gun_ammo: int = 0
## Что висит на каждой точке подвески; null — пусто или уже пущено.
var stores: Array[WeaponDefinition] = []
## Выбранный тип снаряды (индекс в available_projectiles()).
var selected_index: int = 0
var designated: Trackable
var locked: bool = false

var _gun: GunBallistics
var _gun_budget: float = 0.0
var _was_firing: bool = false
var _store_visuals: Array[MeshInstance3D] = []
var _registry: TargetRegistry


func setup(owner_aircraft: Aircraft) -> void:
	aircraft = owner_aircraft
	gun_definition = aircraft.definition.gun
	if gun_definition != null:
		_gun = GunBallistics.new()
		_gun.name = "Gun"
		_gun.setup(gun_definition, aircraft)
		aircraft.add_child.call_deferred(_gun)
	_build_visuals()
	reset()


func reset() -> void:
	gun_ammo = gun_definition.ammo if gun_definition != null else 0
	var hardpoints := aircraft.definition.hardpoints
	stores.clear()
	for index in hardpoints.size():
		var weapon: WeaponDefinition = null
		if index < aircraft.definition.default_weapons.size():
			weapon = aircraft.definition.default_weapons[index]
		stores.append(weapon)
	selected_index = 0
	_clear_designation()
	_refresh_visuals()


## Типы снарядов, которые ещё есть на подвеске, без повторов.
func available_projectiles() -> Array[WeaponDefinition]:
	var result: Array[WeaponDefinition] = []
	for weapon in stores:
		if weapon != null and weapon.is_tracking() and not result.has(weapon):
			result.append(weapon)
	return result


## Предусмотрены ли у самолёта самонаводящиеся снаряды (по штатной загрузке), даже если уже все пущены.
func carries_projectiles() -> bool:
	for weapon in aircraft.definition.default_weapons:
		if weapon != null and weapon.is_tracking():
			return true
	return false


func count_of(weapon: WeaponDefinition) -> int:
	return stores.count(weapon)


func selected_projectile() -> WeaponDefinition:
	var available := available_projectiles()
	if available.is_empty():
		return null
	return available[clampi(selected_index, 0, available.size() - 1)]


func stores_mass() -> float:
	var total := 0.0
	for weapon in stores:
		if weapon != null:
			total += weapon.mass
	return total


## Точка прицеливания пушки с упреждением по выбранной цели или null, если цели нет.
func lead_point() -> Variant:
	if designated == null or gun_definition == null or not is_instance_valid(designated):
		return null
	var origin := aircraft.global_position
	var relative_position := designated.world_position() - origin
	var relative_velocity := designated.velocity - aircraft.linear_velocity
	# Снаряд летит со скоростью muzzle относительно самолёта: ищем время встречи t,
	# при котором |p + v·t| = muzzle·t.
	var muzzle := gun_definition.muzzle_velocity
	var a := relative_velocity.length_squared() - muzzle * muzzle
	var b := 2.0 * relative_position.dot(relative_velocity)
	var c := relative_position.length_squared()
	var time := 0.0
	if absf(a) < 0.0001:
		time = -c / b if absf(b) > 0.0001 else 0.0
	else:
		var discriminant := b * b - 4.0 * a * c
		if discriminant < 0.0:
			return null
		var root := sqrt(discriminant)
		var t1 := (-b - root) / (2.0 * a)
		var t2 := (-b + root) / (2.0 * a)
		time = minf(t1, t2) if t1 > 0.0 and t2 > 0.0 else maxf(t1, t2)
	if time <= 0.0:
		return null
	return origin + relative_position + relative_velocity * time \
			+ Vector3(0.0, 0.5 * Units.G0 * time * time, 0.0)


func _physics_process(delta: float) -> void:
	var control := aircraft.control_input
	if not aircraft.alive:
		_end_burst()
		return
	if _registry == null:
		_registry = TargetRegistry.find(self)

	if control.consume(ControlInput.WEAPON_NEXT):
		var count := available_projectiles().size()
		if count > 0:
			selected_index = (selected_index + 1) % count
	if control.consume(ControlInput.TARGET_NEXT):
		_designate_next()
	if control.consume(ControlInput.TARGET_CLEAR):
		_clear_designation()

	_update_lock()
	_update_gun(delta, control.fire_gun)
	if control.consume(ControlInput.FIRE_WEAPON):
		_launch_projectile()


## Выбор цели: ближайший маркер в конусе перед носом. Повторное нажатие берёт следующий
## по удалённости маркер из того же конуса. Нет маркеров в конусе — выбор сбрасывается.
func _designate_next() -> void:
	var candidates := targets_in_cone(markers(), aircraft.global_position,
			-aircraft.global_transform.basis.z, SELECT_CONE_DEG, DESIGNATION_RANGE)
	if candidates.is_empty():
		_clear_designation()
		return
	var index := candidates.find(designated)
	designated = candidates[(index + 1) % candidates.size()]


## Маркеры, из которых выбирают цель: цель → её отображаемая точка. Это контакты радара
## (то же, что игрок видит на странице радара); у самолёта без радара — все цели другой стороны.
func markers() -> Dictionary:
	var markers := {}
	var radar := aircraft.radar
	if radar != null:
		for contact in radar.contacts:
			if is_instance_valid(contact.target):
				markers[contact.target] = contact.estimated_position(radar.time)
	elif _registry != null:
		for target in _registry.hostiles_of(aircraft.trackable.side, aircraft.global_position):
			markers[target] = target.world_position()
	return markers


## Цели из markers (Trackable → точка), чей маркер лежит в конусе cone_deg вокруг forward
## и ближе max_range; ближайшая первой. Чистая функция: на ней построена проверка выбора цели.
static func targets_in_cone(markers: Dictionary, origin: Vector3, forward: Vector3,
		cone_deg: float, max_range: float) -> Array[Trackable]:
	var found: Array[Trackable] = []
	var distances := {}
	var cone := deg_to_rad(cone_deg)
	for target: Trackable in markers:
		var offset: Vector3 = markers[target] - origin
		var distance := offset.length()
		if distance > max_range or distance < 0.001 or offset.angle_to(forward) > cone:
			continue
		distances[target] = distance
		found.append(target)
	found.sort_custom(func(a: Trackable, b: Trackable) -> bool: return distances[a] < distances[b])
	return found


func _clear_designation() -> void:
	if locked:
		locked = false
		EventBus.lock_lost.emit(aircraft)
	designated = null


## Захват: цель в конусе перед носом и ближе предельной дальности захвата.
func _update_lock() -> void:
	if designated != null and not is_instance_valid(designated):
		designated = null
	var can_lock := false
	var projectile := selected_projectile()
	if designated != null and projectile != null:
		var origin := aircraft.global_position
		var offset := designated.world_position() - origin
		var distance := offset.length()
		var heat := designated.glow_towards(origin)
		var hold_range := minf(projectile.steering.lock_range * sqrt(heat), projectile.max_range)
		var in_cone := offset.angle_to(-aircraft.global_transform.basis.z) <= deg_to_rad(LOCK_CONE_DEG)
		can_lock = in_cone and distance <= hold_range and distance >= projectile.min_range
	if can_lock != locked:
		locked = can_lock
		if locked:
			EventBus.lock_acquired.emit(aircraft, designated.body)
		else:
			EventBus.lock_lost.emit(aircraft)


func _update_gun(delta: float, firing: bool) -> void:
	if gun_definition == null or _gun == null:
		return
	if not firing or gun_ammo <= 0:
		_end_burst()
		_gun_budget = 0.0
		return
	if not _was_firing:
		_was_firing = true
		EventBus.gun_started.emit(aircraft)
		EventBus.weapon_fired.emit(aircraft, gun_definition.id)
	_gun_budget += gun_definition.fire_rate * delta
	var transform := aircraft.global_transform
	while _gun_budget >= 1.0 and gun_ammo > 0:
		_gun_budget -= 1.0
		gun_ammo -= 1
		var direction := -transform.basis.z
		var spread := deg_to_rad(gun_definition.spread_deg)
		direction = (direction + transform.basis.x * randf_range(-spread, spread) \
				+ transform.basis.y * randf_range(-spread, spread)).normalized()
		_gun.fire_round(transform * GUN_OFFSET, aircraft.linear_velocity + direction * gun_definition.muzzle_velocity)


## Закрывает очередь и сообщает звуку. Вызывается и при удалении узла, чтобы звук пушки
## не остался включённым, если самолёт убрали посреди очереди.
func _end_burst() -> void:
	if _was_firing:
		_was_firing = false
		EventBus.gun_stopped.emit(aircraft)


func _exit_tree() -> void:
	_end_burst()


func _launch_projectile() -> void:
	var weapon := selected_projectile()
	if weapon == null or not locked or designated == null:
		return
	var slot := stores.find(weapon)
	var hardpoint := aircraft.definition.hardpoints[slot]
	var transform := aircraft.global_transform
	var start := Transform3D(transform.basis, transform * (hardpoint.position + PROJECTILE_DROP))
	var forward := -transform.basis.z

	var projectile := weapon.scene.instantiate() as Projectile
	projectile.launch_setup(weapon, aircraft, aircraft.trackable.side, designated, start,
			aircraft.linear_velocity + forward * PROJECTILE_LAUNCH_SPEED)
	aircraft.get_parent().add_child(projectile)
	stores[slot] = null
	_refresh_visuals()
	EventBus.weapon_fired.emit(aircraft, weapon.id)
	EventBus.projectile_launched.emit(projectile, designated.body)


# --- Подвесные снаряды на модели ---

func _build_visuals() -> void:
	var model := aircraft.get_node_or_null("Model") as Node3D
	if model == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.TEXT
	material.metallic = 0.3
	for hardpoint in aircraft.definition.hardpoints:
		var visual := MeshInstance3D.new()
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.09
		mesh.height = 2.9
		visual.mesh = mesh
		visual.material_override = material
		visual.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		visual.position = hardpoint.position
		model.add_child(visual)
		_store_visuals.append(visual)


func _refresh_visuals() -> void:
	for index in _store_visuals.size():
		_store_visuals[index].visible = index < stores.size() and stores[index] != null
