class_name MissionRunner
extends Node
## Ход задания: таймер, счёт сбитых мишеней, выполнение или провал, очки.
## Сцена задания сообщает о событиях (register_hit, register_eliminated); HUD и панель
## находят раннер через группу GROUP и показывают цель задания, время и итог.

signal finished(success: bool)

const GROUP := &"mission_runner"

enum State { IDLE, RUNNING, SUCCESS, FAILED }
enum FailReason { NONE, TIME_OUT, ELIMINATED }

var definition: MissionDefinition
var state: State = State.IDLE
var fail_reason: FailReason = FailReason.NONE
var elapsed: float = 0.0
var hits: int = 0


func _enter_tree() -> void:
	add_to_group(GROUP)


func start(mission: MissionDefinition) -> void:
	definition = mission
	state = State.RUNNING
	fail_reason = FailReason.NONE
	elapsed = 0.0
	hits = 0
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
	if hits >= definition.required_hits():
		_finish(true, FailReason.NONE)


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
	return score_for(definition, hits, time_left(), state == State.SUCCESS)


## Очки: за каждую сбитую мишень и, при выполнении, за оставшееся время.
static func score_for(mission: MissionDefinition, hit_count: int, seconds_left: float, success: bool) -> int:
	var total := hit_count * mission.points_per_target
	if success:
		total += int(seconds_left) * mission.points_per_second_left
	return total


## Строка цели задания для HUD и панели.
func objective_text() -> String:
	if definition == null:
		return ""
	return "МИШЕНИ  %d/%d" % [hits, definition.required_hits()]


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
	return ""


## Итоги для экрана результатов (кладутся в GameSession.results).
func results() -> Dictionary:
	return {
		"mission_id": definition.id,
		"title": definition.display_name,
		"success": state == State.SUCCESS,
		"fail_reason": fail_reason_text(fail_reason),
		"hits": hits,
		"required": definition.required_hits(),
		"elapsed": elapsed,
		"time_left": time_left(),
		"time_limit": definition.time_limit,
		"points_targets": hits * definition.points_per_target,
		"points_time": score() - hits * definition.points_per_target,
		"score": score(),
	}


func _finish(success: bool, reason: FailReason) -> void:
	state = State.SUCCESS if success else State.FAILED
	fail_reason = reason
	EventBus.mission_ended.emit(success)
	finished.emit(success)
