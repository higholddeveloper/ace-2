class_name MapZone
extends RefCounted
## Метка на полётной карте: район орбиты дрона-мишени (ORBIT), неподвижная наземная
## мишень (POINT), охраняемый объект задания на перехват (PROTECTED) или точка назначения
## ведомого при сопровождении (DESTINATION); последние две связаны со сценой.
## Метка связана с узлом мишени: пока он в игре, метка активна, после попадания — отработана.

enum Kind { ORBIT, POINT, PROTECTED, DESTINATION }

var kind: Kind = Kind.ORBIT
var center: Vector2 = Vector2.ZERO  ## мировые x и z, м
var radius: float = 0.0  ## м
var _target_id: int = 0


func _init(zone_center: Vector2, zone_radius: float, target: Node = null, zone_kind: Kind = Kind.ORBIT) -> void:
	center = zone_center
	radius = zone_radius
	kind = zone_kind
	attach(target)


## Привязывает зону к узлу мишени (при повторном появлении мишени узел новый).
func attach(target: Node) -> void:
	_target_id = target.get_instance_id() if target != null else 0


## Мишень этой зоны ещё в игре.
func is_active() -> bool:
	if _target_id == 0:
		return false
	var target := instance_from_id(_target_id) as Node
	return target != null and target.is_inside_tree() and not target.is_queued_for_deletion()
