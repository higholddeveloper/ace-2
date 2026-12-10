class_name MissionDefinition
extends ContentDefinition
## Задание: брифинг, условия и очки. Лежит в data/missions/ и появляется в списке
## заданий автоматически. Пока есть один вид — мишени на полигоне: сбить нужное число
## дронов, пока не вышло время.

enum Kind { TARGET_RANGE }

@export var kind: Kind = Kind.TARGET_RANGE
## Место в списке заданий (меньше — выше).
@export var order: int = 0
@export var aircraft_id: StringName = &"striker_s1"
## Текст брифинга: что делать и на что обратить внимание.
@export_multiline var briefing: String

@export_group("Условия")
@export var time_limit: float = 240.0  ## с
## Сколько мишеней сбить; 0 — все.
@export var targets_required: int = 0
@export var drone_orbits: Array[DroneOrbit] = []

@export_group("Старт")
@export var spawn_altitude: float = 2000.0  ## м
@export var spawn_speed: float = 200.0  ## м/с

@export_group("Очки")
@export var points_per_target: int = 100
## Бонус за каждую оставшуюся секунду, только при выполнении задания.
@export var points_per_second_left: int = 2


## Сколько мишеней нужно сбить для выполнения.
func required_hits() -> int:
	if targets_required <= 0:
		return drone_orbits.size()
	return mini(targets_required, drone_orbits.size())


func validate() -> PackedStringArray:
	var problems := super.validate()
	if briefing.strip_edges().is_empty():
		problems.append("не задан текст брифинга")
	if String(aircraft_id).is_empty():
		problems.append("не задан aircraft_id")
	if time_limit <= 0.0:
		problems.append("time_limit должен быть больше нуля")
	if drone_orbits.is_empty():
		problems.append("нет ни одной мишени (drone_orbits)")
	if targets_required > drone_orbits.size():
		problems.append("targets_required (%d) больше числа мишеней (%d)" % [targets_required, drone_orbits.size()])
	for orbit: DroneOrbit in drone_orbits:
		if orbit == null:
			problems.append("пустая запись в drone_orbits")
			continue
		problems.append_array(orbit.validate())
	return problems
