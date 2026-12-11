class_name MissionDefinition
extends ContentDefinition
## Задание: брифинг, условия и очки. Лежит в data/missions/ и появляется в списке
## заданий автоматически. Виды: мишени на полигоне (дроны на орбитах) и наземные мишени
## (неподвижные блоки на земле, под бомбы). Нужно выбить заданное число мишеней,
## пока не вышло время; в одном задании можно смешивать оба вида.

enum Kind { TARGET_RANGE, GROUND_RANGE }

@export var kind: Kind = Kind.TARGET_RANGE
## Место в списке заданий (меньше — выше).
@export var order: int = 0
## Самолёт по умолчанию; игрок может выбрать другой в ангаре (GameSession.aircraft_id).
@export var aircraft_id: StringName = &"striker_s1"
## Текст брифинга: что делать и на что обратить внимание.
@export_multiline var briefing: String

@export_group("Условия")
@export var time_limit: float = 240.0  ## с
## Сколько мишеней сбить; 0 — все.
@export var targets_required: int = 0
@export var drone_orbits: Array[DroneOrbit] = []
## Наземные мишени: точки (x, z) на карте, высоту даёт рельеф.
@export var ground_targets: PackedVector2Array = PackedVector2Array()

@export_group("Оснащение")
## Список оснащения: раскладывается по подходящим точкам подвески выбранного самолёта
## (каждый элемент — на первую свободную точку, что его принимает); пусто — штатная загрузка.
@export var loadout: Array[WeaponDefinition] = []

@export_group("Старт")
@export var spawn_altitude: float = 2000.0  ## м
@export var spawn_speed: float = 200.0  ## м/с

@export_group("Очки")
@export var points_per_target: int = 100
## Бонус за каждую оставшуюся секунду, только при выполнении задания.
@export var points_per_second_left: int = 2


## Всего мишеней в задании: дроны и наземные.
func target_count() -> int:
	return drone_orbits.size() + ground_targets.size()


## Сколько мишеней нужно выбить для выполнения.
func required_hits() -> int:
	if targets_required <= 0:
		return target_count()
	return mini(targets_required, target_count())


func validate() -> PackedStringArray:
	var problems := super.validate()
	if briefing.strip_edges().is_empty():
		problems.append("не задан текст брифинга")
	if String(aircraft_id).is_empty():
		problems.append("не задан aircraft_id")
	if time_limit <= 0.0:
		problems.append("time_limit должен быть больше нуля")
	if target_count() == 0:
		problems.append("нет ни одной мишени (drone_orbits, ground_targets)")
	if targets_required > target_count():
		problems.append("targets_required (%d) больше числа мишеней (%d)" % [targets_required, target_count()])
	for orbit: DroneOrbit in drone_orbits:
		if orbit == null:
			problems.append("пустая запись в drone_orbits")
			continue
		problems.append_array(orbit.validate())
	return problems
