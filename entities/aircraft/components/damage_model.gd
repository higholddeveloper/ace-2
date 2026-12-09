class_name DamageModel
extends Node
## Прочность объекта: очки живучести, получение урона, уничтожение. Подключается к самолёту
## или мишени дочерним узлом с именем DamageModel: так его находят пули и снаряды.

signal damaged(amount: float, source: Node3D)
signal destroyed(source: Node3D)

var max_hit_points: float = 100.0
var hit_points: float = 100.0
var is_destroyed: bool = false


func setup(points: float) -> void:
	max_hit_points = points
	reset()


func reset() -> void:
	hit_points = max_hit_points
	is_destroyed = false


func fraction() -> float:
	return clampf(hit_points / max_hit_points, 0.0, 1.0)


## source — кто нанёс урон (для зачёта уничтожения); может быть null.
func take_damage(amount: float, source: Node3D = null) -> void:
	if is_destroyed or amount <= 0.0:
		return
	hit_points = maxf(hit_points - amount, 0.0)
	damaged.emit(amount, source)
	if hit_points <= 0.0:
		is_destroyed = true
		destroyed.emit(source)
		var owner_body := get_parent() as Node3D
		EventBus.aircraft_destroyed.emit(owner_body, source)


## Находит DamageModel у объекта, в который попал снаряд.
static func of(node: Node) -> DamageModel:
	return node.get_node_or_null("DamageModel") as DamageModel
