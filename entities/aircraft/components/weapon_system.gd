class_name WeaponSystem
extends Node
## Оснащение самолёта: пушка, подвесные снаряды и бомбы, выбор цели и захват. Читает команды
## из ControlInput. Клавиша X перебирает типы на подвеске; от выбранного типа зависит режим:
## «ВОЗДУХ» (снаряд, пуск только по захваченной цели в конусе перед носом и в пределах
## дальности захвата) или «ЗЕМЛЯ» (бомба, сброс без захвата, точку падения показывает прицел).

enum Mode { AIR, GROUND }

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
## Выбранный тип на подвеске (индекс в available_types()).
var selected_index: int = 0
var designated: Trackable
var locked: bool = false

var _gun: GunBallistics
var _gun_budget: float = 0.0
var _was_firing: bool = false
var _store_visuals: Array[MeshInstance3D] = []
var _registry: TargetRegistry
## Загрузка задания вместо штатной; пусто — штатная (default_weapons самолёта).
var _loadout: Array[WeaponDefinition] = []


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
	stores = loadout_list()
	selected_index = 0
	_clear_designation()
	_refresh_visuals()


## Загрузка по точкам подвески (элемент i — точка i, null — пусто): задания (set_loadout)
## или штатная.
func loadout_list() -> Array[WeaponDefinition]:
	if not _loadout.is_empty():
		return fit_loadout(aircraft.definition.hardpoints, _loadout)
	return default_stores(aircraft.definition)


## Штатная подвеска самолёта по точкам (элемент i — точка i, null — пусто).
static func default_stores(definition: AircraftDefinition) -> Array[WeaponDefinition]:
	var result: Array[WeaponDefinition] = []
	for index in definition.hardpoints.size():
		var weapon: WeaponDefinition = null
		if index < definition.default_weapons.size() and definition.hardpoints[index].accepts(definition.default_weapons[index]):
			weapon = definition.default_weapons[index]
		result.append(weapon)
	return result


## Раскладывает список оснащения по точкам подвески: каждый элемент — на первую свободную
## точку, которая его принимает. Что не поместилось, не подвешивается.
static func fit_loadout(hardpoints: Array[HardpointDefinition], weapons: Array[WeaponDefinition]) -> Array[WeaponDefinition]:
	var result: Array[WeaponDefinition] = []
	result.resize(hardpoints.size())
	for weapon in weapons:
		if weapon == null:
			continue
		for index in hardpoints.size():
			if result[index] == null and hardpoints[index].accepts(weapon):
				result[index] = weapon
				break
	return result


## Своя загрузка для задания: список оснащения, который раскладывается по подходящим
## точкам подвески самолёта; пустой список — штатная. Подвеска сразу перезаряжается.
func set_loadout(weapons: Array[WeaponDefinition]) -> void:
	_loadout = weapons.duplicate()
	reset()


## Типы на подвеске (снаряды и бомбы), которые ещё не израсходованы, без повторов, по порядку точек.
func available_types() -> Array[WeaponDefinition]:
	var result: Array[WeaponDefinition] = []
	for weapon in stores:
		if weapon != null and (weapon.is_tracking() or weapon.is_bomb()) and not result.has(weapon):
			result.append(weapon)
	return result


## Выбранный тип на подвеске или null, если всё израсходовано.
func selected_weapon() -> WeaponDefinition:
	var available := available_types()
	if available.is_empty():
		return null
	return available[clampi(selected_index, 0, available.size() - 1)]


## Режим по выбранному типу: бомба — «ЗЕМЛЯ», иначе «ВОЗДУХ».
func mode() -> Mode:
	return Mode.GROUND if selected_bomb() != null else Mode.AIR


func selected_bomb() -> WeaponDefinition:
	var weapon := selected_weapon()
	return weapon if weapon != null and weapon.is_bomb() else null


## Предусмотрены ли бомбы в загрузке, даже если уже все сброшены.
func carries_bombs() -> bool:
	for weapon in loadout_list():
		if weapon != null and weapon.is_bomb():
			return true
	return false


## Бомбы всех типов, которые ещё висят.
func bomb_count() -> int:
	var count := 0
	for weapon in stores:
		if weapon != null and weapon.is_bomb():
			count += 1
	return count


## Типы снарядов, которые ещё есть на подвеске, без повторов.
func available_projectiles() -> Array[WeaponDefinition]:
	var result: Array[WeaponDefinition] = []
	for weapon in stores:
		if weapon != null and weapon.is_tracking() and not result.has(weapon):
			result.append(weapon)
	return result


## Предусмотрены ли у самолёта самонаводящиеся снаряды (по штатной загрузке), даже если уже все пущены.
func carries_projectiles() -> bool:
	for weapon in loadout_list():
		if weapon != null and weapon.is_tracking():
			return true
	return false


func count_of(weapon: WeaponDefinition) -> int:
	return stores.count(weapon)


## Выбранный тип, если это снаряд; при выбранной бомбе — null (захват не нужен).
func selected_projectile() -> WeaponDefinition:
	var weapon := selected_weapon()
	return weapon if weapon != null and weapon.is_tracking() else null


## Откуда и с какой скоростью упадёт следующая бомба выбранного типа: {"start", "velocity"}
## или пустой словарь, если бомба не выбрана.
func next_release() -> Dictionary:
	var bomb := selected_bomb()
	if bomb == null:
		return {}
	var slot := stores.find(bomb)
	var transform := aircraft.global_transform
	return {"start": transform * aircraft.definition.hardpoints[slot].position,
			"velocity": aircraft.linear_velocity + Bomb.RELEASE_PUSH}


## Расчётная точка падения следующей бомбы: {"point", "time"} или пустой словарь
## (бомба не выбрана или за минуту падения ни во что не попадает).
func predict_bomb_impact() -> Dictionary:
	var release := next_release()
	if release.is_empty() or not aircraft.is_inside_tree():
		return {}
	var exclude: Array[RID] = [aircraft.get_rid()]
	return Bomb.predict_impact(aircraft.get_world_3d().direct_space_state, release["start"], release["velocity"], exclude)


func stores_mass() -> float:
	var total := 0.0
	for weapon in stores:
		if weapon != null:
			total += weapon.mass
	return total


## Точка прицеливания пушки с упреждением по выбранной цели или null, если цели нет.
func lead_point() -> Variant:
	if designated == null or not is_instance_valid(designated):
		return null
	return lead_point_for(designated)


## Цель для помощи в прицеливании пушки: выбранная, иначе ближайшая чужая, чьё упреждение
## в круге помощи (gun_definition.aim_assist_deg) и ближе aim_assist_range. Нет — null.
func gun_assist_target() -> Trackable:
	# Помощь в прицеливании — подсказка для человека; AI-пилот целится сам.
	if gun_definition == null or gun_definition.aim_assist_deg <= 0.0 or not aircraft.is_player:
		return null
	var candidates: Array[Trackable] = []
	if designated != null and is_instance_valid(designated):
		candidates.append(designated)
	if _registry != null:
		for target in _registry.hostiles_of(aircraft.trackable.side, aircraft.global_position):
			if not candidates.has(target):
				candidates.append(target)
	for target in candidates:
		if gun_assist_direction(target) != Vector3.ZERO:
			return target
	return null


## Направление очереди на упреждение цели, если оно в круге помощи и в пределах дальности;
## иначе Vector3.ZERO.
func gun_assist_direction(target: Trackable) -> Vector3:
	if target == null or not is_instance_valid(target) or gun_definition == null:
		return Vector3.ZERO
	var origin := aircraft.global_transform * GUN_OFFSET
	if origin.distance_to(target.world_position()) > gun_definition.aim_assist_range:
		return Vector3.ZERO
	var lead: Variant = lead_point_for(target)
	if lead == null:
		return Vector3.ZERO
	var desired := ((lead as Vector3) - origin).normalized()
	var forward := -aircraft.global_transform.basis.z
	if forward.angle_to(desired) > deg_to_rad(gun_definition.aim_assist_deg):
		return Vector3.ZERO
	return desired


## Точка прицеливания пушки с упреждением по цели (с учётом тяжести) или null.
func lead_point_for(target: Trackable) -> Variant:
	if target == null or gun_definition == null or not is_instance_valid(target):
		return null
	var origin := aircraft.global_position
	var relative_position := target.world_position() - origin
	var relative_velocity := target.velocity - aircraft.linear_velocity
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
	_forget_eliminated_target()

	if control.consume(ControlInput.WEAPON_NEXT):
		var count := available_types().size()
		if count > 0:
			selected_index = (selected_index + 1) % count
	if control.consume(ControlInput.TARGET_NEXT):
		_designate_next()
	if control.consume(ControlInput.TARGET_CLEAR):
		_clear_designation()

	_update_lock()
	_update_gun(delta, control.fire_gun)
	if control.consume(ControlInput.FIRE_WEAPON):
		if selected_bomb() != null:
			_drop_bomb()
		else:
			_launch_projectile()


## Выбор цели: ближайший маркер в конусе перед носом. Повторное нажатие берёт следующий
## по удалённости маркер из того же конуса. Нет маркеров в конусе — выбор сбрасывается.
func _designate_next() -> void:
	var candidates := targets_in_cone(markers(), aircraft.global_position,
			-aircraft.global_transform.basis.z, SELECT_CONE_DEG, DESIGNATION_RANGE)
	if candidates.is_empty():
		_clear_designation()
		return
	_forget_eliminated_target()
	var index := candidates.find(designated) if designated != null else -1
	designated = candidates[(index + 1) % candidates.size()]


## Назначить цель напрямую (AI-пилот): то же, что выбор кнопкой, но без конуса перед носом.
func designate(target: Trackable) -> void:
	if target == designated:
		return
	designated = target
	_update_lock()


## Выбранная цель выбыла из игры (узел освобождён): забываем её до любых обращений к ней,
## иначе поиск по типизированному массиву целей падает на освобождённом объекте.
func _forget_eliminated_target() -> void:
	if is_instance_valid(designated):
		return
	designated = null
	if locked:
		locked = false
		EventBus.lock_lost.emit(aircraft)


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
	_forget_eliminated_target()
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
	var aim := -transform.basis.z
	var assist := gun_assist_direction(gun_assist_target()) if _gun_budget >= 1.0 else Vector3.ZERO
	if assist != Vector3.ZERO:
		aim = assist
	while _gun_budget >= 1.0 and gun_ammo > 0:
		_gun_budget -= 1.0
		gun_ammo -= 1
		var direction := aim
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


func _drop_bomb() -> void:
	var weapon := selected_bomb()
	if weapon == null:
		return
	var release := next_release()
	var slot := stores.find(weapon)
	var bomb := Bomb.new()
	bomb.name = "Bomb"
	bomb.drop_setup(weapon, aircraft, release["start"], release["velocity"])
	aircraft.get_parent().add_child(bomb)
	stores[slot] = null
	_refresh_visuals()
	EventBus.weapon_fired.emit(aircraft, weapon.id)


# --- Подвесные снаряды и бомбы на модели ---

func _build_visuals() -> void:
	var model := aircraft.get_node_or_null("Model") as Node3D
	if model == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.TEXT
	material.metallic = 0.3
	for hardpoint in aircraft.definition.hardpoints:
		var visual := MeshInstance3D.new()
		visual.material_override = material
		visual.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		visual.position = hardpoint.position
		model.add_child(visual)
		_store_visuals.append(visual)


func _refresh_visuals() -> void:
	for index in _store_visuals.size():
		var weapon: WeaponDefinition = stores[index] if index < stores.size() else null
		var visual := _store_visuals[index]
		visual.visible = weapon != null
		if weapon == null:
			continue
		var mesh := visual.mesh as CapsuleMesh
		if mesh == null:
			mesh = CapsuleMesh.new()
			visual.mesh = mesh
		# Бомба толще и короче снаряда.
		mesh.radius = 0.22 if weapon.is_bomb() else 0.09
		mesh.height = 2.2 if weapon.is_bomb() else 2.9
