class_name TargetRegistry
extends Node
## Реестр всего, что можно обнаружить (Trackable): самолёты, мишени, вспышки.
## Через него работают слежение снарядов, захват цели и ИИ: снаряд не ищет самолёты
## в дереве сцены. Реестр один на сцену боя; сущности находят его через TargetRegistry.find().

const GROUP := &"target_registry"

var _targets: Array[Trackable] = []


func _ready() -> void:
	add_to_group(GROUP)


static func find(from: Node) -> TargetRegistry:
	return from.get_tree().get_first_node_in_group(GROUP) as TargetRegistry


func register(target: Trackable) -> void:
	if not _targets.has(target):
		_targets.append(target)


func unregister(target: Trackable) -> void:
	_targets.erase(target)


## Все зарегистрированные объекты (включая вспышки).
func all() -> Array[Trackable]:
	return _targets


## Настоящие цели других сторон: без вспышек, отсортированы по расстоянию до точки.
func hostiles_of(side: StringName, from: Vector3) -> Array[Trackable]:
	var result: Array[Trackable] = []
	for target in _targets:
		if target.side != side and not target.is_flash:
			result.append(target)
	result.sort_custom(func(a: Trackable, b: Trackable) -> bool:
		return a.world_position().distance_squared_to(from) < b.world_position().distance_squared_to(from))
	return result
