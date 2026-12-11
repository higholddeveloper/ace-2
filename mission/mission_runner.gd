class_name MissionRunner
extends Node
## Ход задания: таймер, счёт сбитых мишеней, состояние ведомого, выполнение или провал, очки.
## Сцена задания сообщает о событиях (register_hit, register_eliminated); HUD и панель
## находят раннер через группу GROUP и показывают цель задания, время и итог.

signal finished(success: bool)

const GROUP := &"mission_runner"
## Очки за целого ведомого при выполнении сопровождения (пропорционально прочности).
const ESCORT_HEALTH_POINTS := 500.0
## Очки за целый объект при выполнении защиты зоны (пропорционально оставшейся прочности).
const ZONE_POINTS := 600.0

enum State { IDLE, RUNNING, SUCCESS, FAILED }
enum FailReason { NONE, TIME_OUT, ELIMINATED, BREACHED, ESCORT_LOST, ZONE_DESTROYED }

var definition: MissionDefinition
var state: State = State.IDLE
var fail_reason: FailReason = FailReason.NONE
var elapsed: float = 0.0
var hits: int = 0
## Сбитые необязательные цели (прикрытие): только очки.
var bonus_hits: int = 0
## Сопровождение: прочность ведомого (0..1) и расстояние до его точки назначения, м
## (сцена обновляет каждый кадр; −1 — нет ведомого).
var escort_health: float = 1.0
var escort_distance: float = -1.0
## Патрулирование: сколько точек маршрута пройдено.
var route_reached: int = 0
## Сколько самолётов дошло до охраняемого объекта.
var breaches: int = 0
## Обучение: сколько шагов урока выполнено.
var training_done: int = 0


func _enter_tree() -> void:
	add_to_group(GROUP)


func start(mission: MissionDefinition) -> void:
	definition = mission
	state = State.RUNNING
	fail_reason = FailReason.NONE
	elapsed = 0.0
	hits = 0
	bonus_hits = 0
	escort_health = 1.0
	escort_distance = -1.0
	route_reached = 0
	breaches = 0
	training_done = 0
	EventBus.mission_started.emit(definition.id)


func _physics_process(delta: float) -> void:
	if state != State.RUNNING:
		return
	elapsed = minf(elapsed + delta, definition.time_limit)
	if time_left() <= 0.0:
		_finish(false, FailReason.TIME_OUT)


func register_hit() -> void:
	if state != State.RUNNING:
		return
	hits += 1
	_check_goals()


## Патрулирование: пройдена ещё одна точка маршрута.
func register_route_point(reached: int) -> void:
	if state != State.RUNNING:
		return
	route_reached = reached
	_check_goals()


## Выполнено, когда сбиты нужные цели и (если есть маршрут) пройдены все точки. При защите зоны
## прорвавшийся к объекту штурмовик тоже «отработан»: волна отражена, если каждый сбит или прорвался.
func _check_goals() -> void:
	if definition.is_training():
		if training_done >= definition.training_steps.size():
			_finish(true, FailReason.NONE)
		return
	if hits + breaches < definition.required_hits():
		return
	if definition.has_route() and route_reached < definition.route_points.size():
		return
	_finish(true, FailReason.NONE)


func register_bonus_hit() -> void:
	if state == State.RUNNING:
		bonus_hits += 1


## Самолёт дошёл до охраняемого объекта. Перехват — сразу провал; защита зоны — минус единица
## прочности, без прочности объект разрушен.
func register_breach() -> void:
	if state != State.RUNNING:
		return
	breaches += 1
	if breaches >= definition.breach_limit():
		_finish(false, FailReason.ZONE_DESTROYED if definition.is_defense() else FailReason.BREACHED)
	else:
		_check_goals()


## Обучение: выполнено столько шагов урока (сбитые мишени задание не завершают — только шаги).
func register_training_step(done_count: int) -> void:
	if state != State.RUNNING:
		return
	training_done = done_count
	_check_goals()


## Защита зоны: оставшаяся прочность объекта, 0..1.
func zone_fraction() -> float:
	if definition == null or not definition.is_defense():
		return 0.0
	var limit := definition.breach_limit()
	return clampf(float(limit - breaches) / float(limit), 0.0, 1.0)


## Защита зоны: номер текущей волны (сколько волн уже появилось) и всего волн.
func wave() -> int:
	var count := 0
	for delay in definition.wave_delays():
		if delay <= elapsed + 0.001:
			count += 1
	return count


## Ведомый дошёл до точки назначения.
func register_delivered() -> void:
	if state == State.RUNNING:
		_finish(true, FailReason.NONE)


func register_escort_lost() -> void:
	if state == State.RUNNING:
		escort_health = 0.0
		_finish(false, FailReason.ESCORT_LOST)


func register_eliminated() -> void:
	if state == State.RUNNING:
		_finish(false, FailReason.ELIMINATED)


func is_running() -> bool:
	return state == State.RUNNING


func is_finished() -> bool:
	return state == State.SUCCESS or state == State.FAILED


func time_left() -> float:
	if definition == null:
		return 0.0
	return maxf(definition.time_limit - elapsed, 0.0)


func score() -> int:
	return score_for(definition, hits + bonus_hits, time_left(), state == State.SUCCESS, escort_health, zone_fraction())


## Очки: за каждую сбитую цель (и прикрытие тоже) и, при выполнении, за оставшееся время;
## при сопровождении — ещё за уцелевшую прочность ведомого, при защите зоны — за прочность объекта.
static func score_for(mission: MissionDefinition, hit_count: int, seconds_left: float, success: bool,
		escort_left: float = 0.0, zone_left: float = 0.0) -> int:
	var total := hit_count * mission.points_per_target
	if success:
		total += int(seconds_left) * mission.points_per_second_left
		if mission.is_escort():
			total += roundi(escort_left * ESCORT_HEALTH_POINTS)
		if mission.is_defense():
			total += roundi(zone_left * ZONE_POINTS)
	return total


## Очки за уцелевшего ведомого (только при выполнении сопровождения).
func escort_points() -> int:
	if state != State.SUCCESS or not definition.is_escort():
		return 0
	return roundi(escort_health * ESCORT_HEALTH_POINTS)


## Очки за уцелевший объект (только при выполнении защиты зоны).
func zone_points() -> int:
	if state != State.SUCCESS or not definition.is_defense():
		return 0
	return roundi(zone_fraction() * ZONE_POINTS)


## Строка цели задания для HUD и панели.
func objective_text() -> String:
	if definition == null:
		return ""
	var label := "МИШЕНИ"
	match definition.kind:
		MissionDefinition.Kind.DUEL:
			label = "ПРОТИВНИК"
		MissionDefinition.Kind.INTERCEPT:
			label = "ПЕРЕХВАТ"
		MissionDefinition.Kind.PATROL:
			return "ТОЧКИ  %d/%d   ПРОТИВНИК  %d/%d" % [route_reached, definition.route_points.size(),
					hits, definition.required_hits()]
		MissionDefinition.Kind.TRAINING:
			return "ШАГ  %d/%d" % [mini(training_done + 1, definition.training_steps.size()),
					definition.training_steps.size()]
		MissionDefinition.Kind.DEFENSE:
			var limit := definition.breach_limit()
			return "ОБЪЕКТ  %d/%d   ВОЛНА  %d/%d   СБИТО  %d/%d" % [maxi(limit - breaches, 0), limit,
					wave(), definition.wave_delays().size(), hits, definition.required_hits()]
		MissionDefinition.Kind.ESCORT:
			var text := "ВЕДОМЫЙ  %d%%" % roundi(escort_health * 100.0)
			if escort_distance >= 0.0:
				text += "   ДО ЦЕЛИ %.0f КМ" % ceilf(escort_distance / 1000.0)
			return text
	return "%s  %d/%d" % [label, hits, definition.required_hits()]


## Крупная надпись по итогам; пустая, пока задание идёт. Причину провала даёт fail_reason_text().
func banner_text() -> String:
	match state:
		State.SUCCESS:
			return "ЗАДАНИЕ ВЫПОЛНЕНО"
		State.FAILED:
			return "ЗАДАНИЕ НЕ ВЫПОЛНЕНО"
	return ""


static func fail_reason_text(reason: FailReason) -> String:
	match reason:
		FailReason.TIME_OUT:
			return "ВРЕМЯ ВЫШЛО"
		FailReason.ELIMINATED:
			return "САМОЛЁТ ВЫБЫЛ"
		FailReason.BREACHED:
			return "ЦЕЛЬ ДОШЛА ДО ОБЪЕКТА"
		FailReason.ESCORT_LOST:
			return "ВЕДОМЫЙ СБИТ"
		FailReason.ZONE_DESTROYED:
			return "ОБЪЕКТ РАЗРУШЕН"
	return ""


## Итоги для экрана результатов (кладутся в GameSession.results).
func results() -> Dictionary:
	return {
		"mission_id": definition.id,
		"title": definition.display_name,
		"duel": definition.is_duel(),
		"kind": definition.kind,
		"bonus_hits": bonus_hits,
		"escort": definition.is_escort(),
		"route_reached": route_reached,
		"route_total": definition.route_points.size(),
		"escort_health": escort_health,
		"defense": definition.is_defense(),
		"training": definition.is_training(),
		"training_done": training_done,
		"training_total": definition.training_steps.size(),
		"breaches": breaches,
		"zone_strength": definition.breach_limit() - breaches,
		"zone_total": definition.breach_limit(),
		"points_zone": zone_points(),
		"success": state == State.SUCCESS,
		"fail_reason": fail_reason_text(fail_reason),
		"hits": hits,
		"required": definition.required_hits(),
		"elapsed": elapsed,
		"time_left": time_left(),
		"time_limit": definition.time_limit,
		"points_targets": (hits + bonus_hits) * definition.points_per_target,
		"points_escort": escort_points(),
		"points_time": score() - (hits + bonus_hits) * definition.points_per_target - escort_points() - zone_points(),
		"score": score(),
	}


func _finish(success: bool, reason: FailReason) -> void:
	state = State.SUCCESS if success else State.FAILED
	fail_reason = reason
	EventBus.mission_ended.emit(success)
	finished.emit(success)
