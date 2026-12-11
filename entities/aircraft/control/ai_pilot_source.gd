class_name AiPilotSource
extends Node
## AI-пилот. Как и PlayerInputSource, заполняет ControlInput самолёта: ручку, педали, РУД и
## кнопки. Физика и оружие у него те же, что у игрока. Уровень мастерства берётся из AiPilotProfile.
##
## Порядок решений каждый кадр:
##   1. Земля близко или скоро — выход вверх, всё остальное ждёт.
##   2. По самолёту летит снаряд — вспышки и разворот поперёк снаряда.
##   3. Задача TRANSIT — полёт к точке назначения (перехват: бомбардировщик идёт к объекту).
##   4. Иначе погоня за целью: дальняя — пуск снаряда при захвате, ближняя — пушка с упреждением.

## Дошёл до точки назначения (задача TRANSIT); дальше кружит над ней.
signal destination_reached

enum State { PATROL, PURSUIT, EVADE, RECOVER, TRANSIT }
## FIGHT — искать чужих и атаковать; TRANSIT — лететь к destination, не ввязываясь в бой.
enum Task { FIGHT, TRANSIT }

const RECOVER_LOOKAHEAD := 6.0  ## с: прогноз высоты при снижении
const RECOVER_EXIT_MARGIN := 300.0  ## м над min_altitude, чтобы выйти из набора
const FINE_AIM_DEG := 8.0  ## ближе этого угла пилот доводит нос рулями точно
const ROLL_GAIN := 2.2  ## 1/рад: ошибка крена → доля предельной скорости крена
const FINE_PITCH_GAIN := 7.0
const FINE_ROLL_GAIN := 5.0
const FINE_YAW_GAIN := 9.0
const PULL_FULL_DEG := 25.0  ## при такой ошибке по тангажу — полная (по профилю) перегрузка
const CORNER_SPEED := 230.0  ## м/с: медленнее — форсаж, чтобы не терять энергию
const LEAD_PURSUIT_RANGE := 3500.0
const PATROL_ORBIT_DEG := 25.0  ## крен в ожидании цели
const FLASH_RANGE := 2000.0  ## м: ближе этого снаряд уже видит вспышки рядом с целью
const FLASH_INTERVAL := 0.6  ## с между залпами вспышек
const BREAK_TURN_ENTER_DEG := 110.0  ## цель позади дальше этого угла — горизонтальный разворот
const BREAK_TURN_EXIT_DEG := 70.0
const FIRST_LAUNCH_DELAY := 6.0  ## с от начала боя до первого возможного пуска
const EVADE_THROTTLE := 0.35  ## РУД при уходе: без форсажа самолёт светится слабее вспышек
const TRANSIT_THROTTLE := 0.85
const CRUISE_THROTTLE_GAIN := 0.02  ## РУД на 1 м/с отклонения от cruise_speed
const TRANSIT_G := 0.45  ## доля перегрузки в спокойном полёте по маршруту

## Каким самолётом управляет пилот.
@export var aircraft: Aircraft
@export var profile: AiPilotProfile
@export var task: Task = Task.FIGHT
## Точка назначения для TRANSIT: x и z — место, y — высота полёта, м.
@export var destination: Vector3 = Vector3.ZERO
## Ближе этого по горизонтали точка считается достигнутой, м.
@export var arrive_radius: float = 1500.0
## Скорость полёта по маршруту (TRANSIT), м/с; 0 — постоянный РУД TRANSIT_THROTTLE.
@export var cruise_speed: float = 0.0
## Цель. Не задана — пилот берёт ближайшую чужую из TargetRegistry.
var target: Trackable
var arrived: bool = false

var state: State = State.PATROL

var _registry: TargetRegistry
var _aim_direction := Vector3.ZERO  ## направление, куда пилот «думает» нужно смотреть (с запаздыванием)
var _burst_left: float = 0.0
var _burst_pause: float = 0.0
var _launch_cooldown: float = 0.0
var _evade_since: float = -1.0
var _flash_wait: float = 0.0
var _evade_side: float = 1.0
var _clock: float = 0.0
var _wander_phase: float = 0.0
var _patrol_altitude: float = NAN
var _break_side: float = 0.0  ## 0 — нет разворота, ±1 — разворот вправо/влево


func _ready() -> void:
	if profile == null:
		profile = AiPilotProfile.new()
	_wander_phase = randf() * TAU
	# Первый пуск не сразу: дать игроку увидеть противника и приготовиться.
	_launch_cooldown = maxf(profile.projectile_interval * 0.35, FIRST_LAUNCH_DELAY)


func _physics_process(delta: float) -> void:
	if aircraft == null or not is_instance_valid(aircraft):
		return
	var input := aircraft.control_input
	if not aircraft.alive:
		input.fire_gun = false
		return
	if _registry == null:
		_registry = TargetRegistry.find(self)
	_clock += delta
	_launch_cooldown = maxf(_launch_cooldown - delta, 0.0)

	var current := _pick_target() if task == Task.FIGHT else null
	var incoming := aircraft.warning_system.incoming_projectiles()

	input.fire_gun = false
	if _needs_recovery():
		state = State.RECOVER
		_recover(input)
	elif not incoming.is_empty() and (profile.evades_projectiles or profile.uses_flashes):
		state = State.EVADE
		_evade(input, incoming, delta)
	elif task == Task.TRANSIT and not arrived:
		state = State.TRANSIT
		_evade_since = -1.0
		_transit(input)
	elif current != null:
		_patrol_altitude = NAN
		state = State.PURSUIT
		_evade_since = -1.0
		_pursue(input, current, delta)
	else:
		state = State.PATROL
		_evade_since = -1.0
		_patrol(input)


# --- Цель ---

func _pick_target() -> Trackable:
	if target != null and is_instance_valid(target) and _is_alive(target):
		return target
	target = null
	if _registry == null:
		return null
	for candidate in _registry.hostiles_of(aircraft.trackable.side, aircraft.global_position):
		if _is_alive(candidate):
			target = candidate
			return target
	return null


static func _is_alive(candidate: Trackable) -> bool:
	var body := candidate.body
	if body == null or not is_instance_valid(body):
		return false
	return not (body is Aircraft) or (body as Aircraft).alive


# --- Режимы ---

func _needs_recovery() -> bool:
	var altitude := aircraft.warning_system.radar_altitude
	if altitude == INF:
		altitude = aircraft.global_position.y
	var sink := -aircraft.linear_velocity.y
	var predicted := altitude - maxf(sink, 0.0) * RECOVER_LOOKAHEAD
	if state == State.RECOVER:
		return altitude < profile.min_altitude + RECOVER_EXIT_MARGIN or sink > 5.0
	return predicted < profile.min_altitude


func _recover(input: ControlInput) -> void:
	var forward := -aircraft.global_transform.basis.z
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.01:
		flat = Vector3(aircraft.global_transform.basis.y.x, 0.0, aircraft.global_transform.basis.y.z)
	var climb := (flat.normalized() + Vector3.UP * 0.8).normalized()
	_steer(input, climb, 1.0)
	input.throttle = 1.0


func _evade(input: ControlInput, incoming: Array[Node3D], delta: float) -> void:
	var threat := _nearest(incoming)
	var to_threat := threat.global_position - aircraft.global_position
	if _evade_since < 0.0:
		_evade_since = _clock
		_flash_wait = INF
		# Поворот в ту сторону, где снаряд уже ближе к борту: так он быстрее окажется сбоку.
		_evade_side = 1.0 if to_threat.dot(aircraft.global_transform.basis.x) >= 0.0 else -1.0

	# Вспышки: когда снаряд подошёл на дальность, где они его обманут, — с задержкой реакции,
	# затем залпами через FLASH_INTERVAL.
	if profile.uses_flashes:
		if _flash_wait == INF and to_threat.length() < FLASH_RANGE:
			_flash_wait = profile.flash_delay
		if _flash_wait != INF:
			_flash_wait -= delta
			if _flash_wait <= 0.0:
				input.pulse(ControlInput.RELEASE_FLASH)
				_flash_wait = FLASH_INTERVAL

	var direction: Vector3
	if profile.evades_projectiles:
		# Держать снаряд на траверзе: курс поперёк линии на снаряд, чуть со снижением.
		var across := to_threat.cross(Vector3.UP) * _evade_side
		if across.length_squared() < 0.01:
			across = aircraft.global_transform.basis.x * _evade_side
		direction = (across.normalized() + Vector3.DOWN * 0.15).normalized()
	else:
		direction = -aircraft.global_transform.basis.z
	_steer(input, direction, 1.0)
	input.throttle = EVADE_THROTTLE


func _pursue(input: ControlInput, current: Trackable, delta: float) -> void:
	var origin := aircraft.global_position
	var to_target := current.world_position() - origin
	var distance := to_target.length()
	var weapons := aircraft.weapon_system

	# Куда смотреть: на дистанции пушки и в ближней погоне — на упреждение, дальше — на цель.
	var aim_point := current.world_position()
	if distance < LEAD_PURSUIT_RANGE:
		var lead: Variant = weapons.lead_point_for(current)
		if lead != null:
			aim_point = lead
	var desired := (aim_point - origin).normalized()
	# Цель далеко позади — горизонтальный разворот: петля вверх съедает скорость.
	# Сторону разворота выбирают один раз и держат, пока цель не окажется впереди.
	var forward_now := -aircraft.global_transform.basis.z
	var off_axis := forward_now.angle_to(desired)
	if _break_side == 0.0 and off_axis > deg_to_rad(BREAK_TURN_ENTER_DEG):
		var right_now := aircraft.global_transform.basis.x
		_break_side = 1.0 if desired.dot(right_now) >= 0.0 else -1.0
	elif _break_side != 0.0 and off_axis < deg_to_rad(BREAK_TURN_EXIT_DEG):
		_break_side = 0.0
	if _break_side != 0.0:
		var heading := Vector3(forward_now.x, 0.0, forward_now.z)
		if heading.length_squared() < 0.01:
			heading = Vector3(desired.x, 0.0, desired.z)
		var turn := heading.normalized().cross(Vector3.UP) * _break_side
		desired = (turn + Vector3.UP * clampf(desired.y, -0.3, 0.3)).normalized()
	desired = _wander(desired)
	_aim_direction = _lagged(desired, delta)

	var g_scale := profile.g_use
	_steer(input, _aim_direction, g_scale)
	input.throttle = _throttle_for(current, distance)

	# Пушка: нос на упреждении в пределах конуса и дальности, очередями.
	_burst_pause = maxf(_burst_pause - delta, 0.0)
	var forward := -aircraft.global_transform.basis.z
	var solution := forward.angle_to(_aim_direction) <= deg_to_rad(profile.gun_fire_cone_deg)
	if _burst_left > 0.0:
		_burst_left -= delta
		input.fire_gun = distance <= profile.gun_range * 1.1
		if _burst_left <= 0.0:
			_burst_pause = profile.burst_pause
	elif solution and distance <= profile.gun_range and _burst_pause <= 0.0 and weapons.gun_ammo > 0:
		_burst_left = profile.burst_time
		input.fire_gun = true

	_try_launch(input, current, distance)


## Полёт к точке назначения на заданной высоте, плавными доворотами.
func _transit(input: ControlInput) -> void:
	var to_point := destination - aircraft.global_position
	var flat := Vector2(to_point.x, to_point.z)
	if flat.length() <= arrive_radius:
		arrived = true
		_patrol_altitude = destination.y
		destination_reached.emit()
		_patrol(input)
		return
	var climb := clampf((destination.y - aircraft.global_position.y) / 1500.0, -0.25, 0.25) \
			- aircraft.linear_velocity.y * 0.002
	var direction := (Vector3(flat.x, 0.0, flat.y).normalized() + Vector3.UP * climb).normalized()
	_steer(input, direction, TRANSIT_G)
	if cruise_speed > 0.0:
		var error := cruise_speed - aircraft.linear_velocity.length()
		input.throttle = clampf(TRANSIT_THROTTLE + error * CRUISE_THROTTLE_GAIN, 0.2, 1.0)
	else:
		input.throttle = TRANSIT_THROTTLE


func _patrol(input: ControlInput) -> void:
	# Ровный вираж с постоянным креном на высоте, где пилот остался без цели.
	if is_nan(_patrol_altitude):
		_patrol_altitude = maxf(aircraft.global_position.y, profile.min_altitude + 1000.0)
	var basis := aircraft.global_transform.basis
	var bank := atan2(-basis.x.y, basis.y.y)  # крен вправо — положительный
	var wanted_bank := deg_to_rad(PATROL_ORBIT_DEG)
	input.roll = clampf((wanted_bank - bank) * 2.0, -1.0, 1.0)
	# Перегрузка, чтобы в крене не терять высоту, плюс поправка на вертикальную скорость и высоту.
	var load := 1.0 / maxf(cos(bank), 0.3) \
			- aircraft.linear_velocity.y * 0.03 \
			+ clampf((_patrol_altitude - aircraft.global_position.y) * 0.002, -0.5, 0.5)
	var g_max := aircraft.definition.flight.g_max
	input.pitch = clampf((load - 1.0) / (g_max - 1.0), -0.3, 0.5)
	input.yaw = 0.0
	input.throttle = 0.75


# --- Оружие ---

func _try_launch(input: ControlInput, current: Trackable, distance: float) -> void:
	var weapons := aircraft.weapon_system
	if not profile.uses_projectiles or weapons.available_projectiles().is_empty():
		return
	if weapons.selected_projectile() == null:
		input.pulse(ControlInput.WEAPON_NEXT)  # выбрана бомба — переключиться на снаряд
		return
	weapons.designate(current)
	if _launch_cooldown > 0.0 or not weapons.locked:
		return
	var projectile := weapons.selected_projectile()
	if distance > projectile.max_range * profile.projectile_range_fraction or distance < projectile.min_range:
		return
	input.pulse(ControlInput.FIRE_WEAPON)
	_launch_cooldown = profile.projectile_interval


## РУД по сближению: нужная скорость сближения растёт с дистанцией до рубежа стрельбы.
## Отстаёт — форсаж, догоняет слишком быстро — РУД назад, чтобы не проскочить вперёд цели.
func _throttle_for(current: Trackable, distance: float) -> float:
	if aircraft.flight_model.airspeed < CORNER_SPEED:
		return 1.0
	var line := (current.world_position() - aircraft.global_position).normalized()
	var closing := (aircraft.linear_velocity - current.velocity).dot(line)
	var wanted := clampf((distance - profile.gun_range * 0.6) * 0.1, -20.0, 150.0)
	if closing < wanted - 10.0:
		return 1.0
	if closing > wanted + 30.0:
		return 0.3
	return 0.85


# --- Управление ---

## Повернуть нос к направлению: крупная ошибка — крен в плоскость цели и тянуть ручку;
## малая — точная доводка тангажом, педалями и небольшим креном.
func _steer(input: ControlInput, direction: Vector3, g_scale: float) -> void:
	var local := aircraft.global_transform.basis.inverse() * direction.normalized()
	var ahead := -local.z
	var off_axis := atan2(Vector2(local.x, local.y).length(), ahead)

	# Крупный маневр: ось «вверх» кабины должна смотреть на цель (bank-to-turn).
	var roll_error := atan2(local.x, local.y)
	var coarse_roll := clampf(roll_error * ROLL_GAIN, -1.0, 1.0)
	var in_plane := clampf(cos(roll_error), 0.0, 1.0)
	var coarse_pitch := clampf(off_axis / deg_to_rad(PULL_FULL_DEG), 0.0, 1.0) * g_scale * in_plane

	# Точная доводка рядом с осью.
	var pitch_error := atan2(local.y, ahead)
	var yaw_error := atan2(local.x, ahead)
	var fine_pitch := clampf(pitch_error * FINE_PITCH_GAIN, -0.35, g_scale)
	var fine_roll := clampf(yaw_error * FINE_ROLL_GAIN, -0.6, 0.6)
	var fine_yaw := clampf(yaw_error * FINE_YAW_GAIN, -1.0, 1.0)

	var blend := smoothstep(deg_to_rad(FINE_AIM_DEG * 0.4), deg_to_rad(FINE_AIM_DEG), off_axis)
	input.roll = lerpf(fine_roll, coarse_roll, blend)
	input.pitch = lerpf(fine_pitch, coarse_pitch, blend)
	input.yaw = lerpf(fine_yaw, 0.0, blend)


## Пилот видит смену обстановки с задержкой: направление прицела догоняет нужное плавно.
func _lagged(desired: Vector3, delta: float) -> Vector3:
	if _aim_direction == Vector3.ZERO or profile.reaction_time <= 0.0:
		return desired
	var weight := 1.0 - exp(-delta / profile.reaction_time)
	return _aim_direction.slerp(desired, weight).normalized()


## Неточность руки: прицел медленно гуляет вокруг нужного направления.
func _wander(direction: Vector3) -> Vector3:
	if profile.aim_wander_deg <= 0.0:
		return direction
	var amplitude := deg_to_rad(profile.aim_wander_deg)
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(direction).normalized()
	var offset := side * sin(_clock * 1.3 + _wander_phase) + up * cos(_clock * 0.9 + _wander_phase * 1.7)
	return (direction + offset * amplitude).normalized()


func _nearest(nodes: Array[Node3D]) -> Node3D:
	var best := nodes[0]
	var best_distance := INF
	for node in nodes:
		var distance := node.global_position.distance_squared_to(aircraft.global_position)
		if distance < best_distance:
			best = node
			best_distance = distance
	return best
