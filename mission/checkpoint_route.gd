class_name CheckpointRoute
extends Node
## Маршрут из контрольных точек: активна одна, остальные ждут. Пролёт точки не по порядку не
## засчитывается. Маршрут один на сцену; HUD и карта находят его через группу GROUP.

signal progressed(reached_count: int, total: int)
signal completed

const GROUP := &"checkpoint_route"

var points: Array[Checkpoint] = []

var _watched: Node3D
var _reached_count: int = 0


func _ready() -> void:
	add_to_group(GROUP)


## Добавляет точку в конец маршрута и возвращает её.
func add_point(world_position: Vector3, radius: float = 300.0, facing_yaw_deg: float = 0.0) -> Checkpoint:
	var point := Checkpoint.new()
	point.name = "Checkpoint%d" % (points.size() + 1)
	point.checkpoint_id = StringName("checkpoint_%d" % (points.size() + 1))
	point.radius = radius
	point.facing_yaw_deg = facing_yaw_deg
	point.position = world_position
	point.reached.connect(_on_reached)
	add_child(point)
	points.append(point)
	return point


## Начинает маршрут сначала: наблюдается указанный самолёт, активна первая точка.
func start(watched: Node3D) -> void:
	_watched = watched
	_reached_count = 0
	for index in points.size():
		var point := points[index]
		point.watched = watched
		point.state = Checkpoint.State.ACTIVE if index == 0 else Checkpoint.State.WAITING


func restart() -> void:
	start(_watched)


## Активная точка или null, если маршрут пройден.
func active() -> Checkpoint:
	return null if is_complete() else points[_reached_count]


func reached_count() -> int:
	return _reached_count


func point_count() -> int:
	return points.size()


func is_complete() -> bool:
	return not points.is_empty() and _reached_count >= points.size()


func _on_reached(point: Checkpoint) -> void:
	_reached_count += 1
	EventBus.checkpoint_reached.emit(point.checkpoint_id, _watched)
	if is_complete():
		completed.emit()
	else:
		points[_reached_count].state = Checkpoint.State.ACTIVE
	progressed.emit(_reached_count, points.size())
