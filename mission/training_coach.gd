class_name TrainingCoach
extends Node
## Инструктор задания-обучения: ведёт игрока по шагам урока (TrainingStep) и сам засчитывает
## шаг, когда условие выполнено. Полётные условия (высота, скорость, курс) надо удержать hold
## секунд. Для шага «кольца» ставит перед носом свой маршрут из колец. HUD находит инструктора
## через группу GROUP и показывает текущий шаг, подсказку и ход выполнения.

signal step_completed(index: int)

const GROUP := &"training_coach"
## С: сколько на стекле горит «ГОТОВО» после выполненного шага.
const DONE_FLASH := 1.5
## М: кольца не ниже этой высоты.
const RING_MIN_ALTITUDE := 800.0
## М: кольца по очереди смещаются вбок на столько.
const RING_SIDE_STEP := 600.0

var steps: Array[TrainingStep] = []
var aircraft: Aircraft
var runner: MissionRunner
## Номер текущего шага; равен steps.size(), когда урок пройден.
var index: int = 0
## Маршрут колец текущего шага, иначе null.
var route: CheckpointRoute

var _active: bool = false
var _held: float = 0.0
var _done_left: float = 0.0
var _start_hits: int = 0
var _start_flares: int = 0
var _launches: int = 0
var _bombs: int = 0
var _gun_bursts: int = 0


func _enter_tree() -> void:
	add_to_group(GROUP)
	EventBus.weapon_fired.connect(_on_weapon_fired)


func _exit_tree() -> void:
	if EventBus.weapon_fired.is_connected(_on_weapon_fired):
		EventBus.weapon_fired.disconnect(_on_weapon_fired)


## Начинает урок с первого шага.
func begin() -> void:
	index = 0
	_active = true
	_enter_step()


func current() -> TrainingStep:
	return steps[index] if _active and index < steps.size() else null


func is_complete() -> bool:
	return index >= steps.size()


## Доля удержания полётного условия, 0..1 (для полоски на стекле).
func hold_fraction() -> float:
	var step := current()
	if step == null or step.hold <= 0.0:
		return 0.0
	return clampf(_held / step.hold, 0.0, 1.0)


## Только что выполнен шаг: на стекле — «ГОТОВО».
func is_flashing_done() -> bool:
	return _done_left > 0.0


## Текущее значение для полётных шагов и счётчик для остальных («СЕЙЧАС 2450 М», «КОЛЬЦА 1/3»).
func status_text() -> String:
	var step := current()
	if step == null or aircraft == null:
		return ""
	match step.goal:
		TrainingStep.Goal.ALTITUDE:
			return "СЕЙЧАС  %d М" % roundi(aircraft.flight_model.altitude)
		TrainingStep.Goal.SPEED:
			return "СЕЙЧАС  %d КМ/Ч" % roundi(Units.ms_to_kmh(aircraft.flight_model.airspeed))
		TrainingStep.Goal.HEADING:
			return "СЕЙЧАС  %03d" % (roundi(heading()) % 360)
		TrainingStep.Goal.RINGS:
			return "КОЛЬЦА  %d/%d" % [route.reached_count() if route != null else 0, step.count]
		TrainingStep.Goal.DESTROY:
			return "СБИТО  %d/%d" % [_progress_hits(), step.count]
		TrainingStep.Goal.DESTROY_ALL:
			return "ОСТАЛОСЬ  %d" % maxi(runner.definition.target_count() - runner.hits, 0)
		TrainingStep.Goal.LAUNCH:
			return "ПУСКИ  %d/%d" % [_launches, step.count]
		TrainingStep.Goal.DROP_BOMB:
			return "СБРОШЕНО  %d/%d" % [_bombs, step.count]
	return ""


## Курс самолёта, градусов (0 — север, 90 — восток).
func heading() -> float:
	var forward := -aircraft.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)


func _physics_process(delta: float) -> void:
	_done_left = maxf(_done_left - delta, 0.0)
	var step := current()
	if step == null or aircraft == null or not aircraft.alive:
		return
	if runner != null and not runner.is_running():
		return
	if step.is_flight_goal():
		_held = _held + delta if _condition(step) else 0.0
		if _held >= step.hold:
			_complete()
	elif _condition(step):
		_complete()


func _condition(step: TrainingStep) -> bool:
	var weapons := aircraft.weapon_system
	match step.goal:
		TrainingStep.Goal.ALTITUDE:
			return absf(aircraft.flight_model.altitude - step.value) <= step.tolerance
		TrainingStep.Goal.SPEED:
			return absf(Units.ms_to_kmh(aircraft.flight_model.airspeed) - step.value) <= step.tolerance
		TrainingStep.Goal.HEADING:
			return absf(angle_difference(deg_to_rad(heading()), deg_to_rad(step.value))) <= deg_to_rad(step.tolerance)
		TrainingStep.Goal.RINGS:
			return route != null and route.is_complete()
		TrainingStep.Goal.SELECT_TARGET:
			return weapons.designated != null
		TrainingStep.Goal.LOCK:
			return weapons.locked
		TrainingStep.Goal.LAUNCH:
			return _launches >= step.count
		TrainingStep.Goal.GUN:
			return _gun_bursts >= step.count
		TrainingStep.Goal.DESTROY:
			return _progress_hits() >= step.count
		TrainingStep.Goal.DESTROY_ALL:
			return runner != null and runner.hits >= runner.definition.target_count()
		TrainingStep.Goal.FLARES:
			return aircraft.shield_flash.charges < _start_flares
		TrainingStep.Goal.MODE_GROUND:
			return weapons.mode() == WeaponSystem.Mode.GROUND
		TrainingStep.Goal.DROP_BOMB:
			return _bombs >= step.count
	return false


func _progress_hits() -> int:
	return (runner.hits if runner != null else 0) - _start_hits


func _complete() -> void:
	var done := index
	_clear_route()
	index += 1
	_done_left = DONE_FLASH
	step_completed.emit(done)
	if runner != null:
		runner.register_training_step(index)
	if not is_complete():
		_enter_step()


func _enter_step() -> void:
	var step := current()
	if step == null:
		return
	_held = 0.0
	_start_hits = runner.hits if runner != null else 0
	_start_flares = aircraft.shield_flash.charges if aircraft != null else 0
	_launches = 0
	_bombs = 0
	_gun_bursts = 0
	if step.goal == TrainingStep.Goal.RINGS:
		_build_rings(step)


## Кольца перед носом: по курсу самолёта через каждые value м, со сдвигом то вправо, то влево.
func _build_rings(step: TrainingStep) -> void:
	route = CheckpointRoute.new()
	route.name = "TrainingRings"
	get_parent().add_child(route)
	var forward := -aircraft.global_transform.basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	if forward == Vector3.ZERO:
		forward = Vector3.FORWARD
	var right := forward.cross(Vector3.UP)
	var altitude := maxf(aircraft.global_position.y, RING_MIN_ALTITUDE)
	var previous := aircraft.global_position
	for ring in step.count:
		var side := 0.0 if ring == 0 else (RING_SIDE_STEP if ring % 2 == 1 else -RING_SIDE_STEP)
		var point := Vector3(aircraft.global_position.x, altitude, aircraft.global_position.z) \
				+ forward * step.value * float(ring + 1) + right * side
		var course := point - previous
		route.add_point(point, step.tolerance, -rad_to_deg(atan2(course.x, -course.z)))
		previous = point
	route.start(aircraft)


func _clear_route() -> void:
	if route != null:
		route.remove_from_group(CheckpointRoute.GROUP)
		route.queue_free()
		route = null


func _on_weapon_fired(shooter: Node3D, weapon_id: StringName) -> void:
	if shooter != aircraft:
		return
	var weapon := ContentRegistry.get_definition(&"weapons", weapon_id) as WeaponDefinition
	if weapon == null:
		return
	if weapon.category == WeaponDefinition.Category.GUN:
		_gun_bursts += 1
	elif weapon.is_bomb():
		_bombs += 1
	else:
		_launches += 1
