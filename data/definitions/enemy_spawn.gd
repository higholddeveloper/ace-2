class_name EnemySpawn
extends Resource
## Самолёт с AI-пилотом в задании: какой самолёт, какой пилот, где и как появляется, что делает.
## Обычно вражеский; так же описан и свой ведомый в задании на сопровождение.
## Игрок стартует в (0, высота старта, 0) курсом на −Z (на север).

enum Attack { PLAYER, ESCORTED }

@export var aircraft_id: StringName = &"striker_s1"
## Уровень пилота: id из data/ai/ (cadet, veteran, ace).
@export var pilot_id: StringName = &"veteran"
@export var position: Vector3 = Vector3(0.0, 2000.0, -10000.0)
## Курс, градусов: 0 — на −Z (как игрок), 180 — навстречу игроку.
@export_range(0.0, 360.0) var heading_deg: float = 180.0
@export var speed: float = 220.0  ## м/с; для задачи TRANSIT — и скорость полёта по маршруту
## Оснащение; пусто — штатная загрузка самолёта.
@export var loadout: Array[WeaponDefinition] = []
## FIGHT — атакует игрока; TRANSIT — летит к destination (x, z) на своей высоте, в бой не вступает.
@export var task: AiPilotSource.Task = AiPilotSource.Task.FIGHT
@export var destination: Vector2 = Vector2.ZERO
## Сбить его нужно для выполнения задания. Необязательный (прикрытие) даёт только очки.
@export var required: bool = true
## Кого атакует (задача FIGHT): игрока или ведомого в задании на сопровождение.
@export var attacks: Attack = Attack.PLAYER
## Через сколько секунд от начала задания появляется (волны атак). При trigger_point — через
## сколько секунд после пролёта этой точки.
@export var delay: float = 0.0
## Патрулирование: появляется, когда игрок прошёл точку маршрута с этим номером (1 — первая);
## 0 — по времени от начала задания.
@export var trigger_point: int = 0
## false — только пушка, даже если профиль пилота пускает снаряды (снаряд сбивает ведомого
## почти сразу; без снарядов у игрока есть время прийти на помощь).
@export var uses_projectiles: bool = true


func spawn_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-heading_deg)), position)


func is_transit() -> bool:
	return task == AiPilotSource.Task.TRANSIT


## Точка назначения в мире: высота — высота появления.
func destination_point() -> Vector3:
	return Vector3(destination.x, position.y, destination.y)


## Профиль пилота с поправками этого появления (без снарядов — копия профиля).
func pilot_for_spawn() -> AiPilotProfile:
	var profile := pilot()
	if profile != null and not uses_projectiles and profile.uses_projectiles:
		profile = profile.duplicate()
		profile.uses_projectiles = false
	return profile


func pilot() -> AiPilotProfile:
	return ContentRegistry.get_definition(&"ai", pilot_id) as AiPilotProfile


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if ContentRegistry.get_definition(&"aircraft", aircraft_id) == null:
		problems.append("противник: нет самолёта «%s»" % aircraft_id)
	if pilot() == null:
		problems.append("противник: нет пилота «%s» в data/ai/" % pilot_id)
	if speed <= 0.0:
		problems.append("противник: скорость должна быть больше нуля")
	if position.y <= 0.0:
		problems.append("противник: высота появления должна быть больше нуля")
	if trigger_point < 0:
		problems.append("противник: trigger_point не может быть меньше нуля")
	if delay < 0.0:
		problems.append("противник: delay не может быть меньше нуля")
	return problems
