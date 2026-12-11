class_name AiPilotProfile
extends ContentDefinition
## Уровень AI-пилота: реакция, точность, манера стрельбы и защиты. Лежит в data/ai/.
## AiPilotSource читает только эти числа, поэтому «курсант» и «ас» — один и тот же код.

@export_group("Пилотирование")
## Задержка реакции на смену обстановки, с: насколько поздно пилот видит, куда ушла цель.
@export var reaction_time: float = 0.4
## Какую долю предельной перегрузки пилот использует в маневре (0…1).
@export_range(0.3, 1.0) var g_use: float = 0.85
## Ниже этой высоты над землёй пилот бросает атаку и уходит вверх, м.
@export var min_altitude: float = 500.0

@export_group("Пушка")
## Огонь открывается, когда упреждение ближе этого угла к носу, градусов.
@export var gun_fire_cone_deg: float = 2.0
## Блуждание точки прицеливания вокруг упреждения, градусов: чем больше, тем больше промахов.
@export var aim_wander_deg: float = 1.0
## Дальность открытия огня, м.
@export var gun_range: float = 900.0
## Длина очереди и пауза между очередями, с.
@export var burst_time: float = 0.5
@export var burst_pause: float = 1.5

@export_group("Снаряды")
## Пускать ли самонаводящиеся снаряды.
@export var uses_projectiles: bool = true
## Минимальный интервал между пусками, с.
@export var projectile_interval: float = 8.0
## Пуск только с дальности не больше этой доли от наибольшей дальности снаряда.
@export_range(0.2, 1.0) var projectile_range_fraction: float = 0.6

@export_group("Защита")
## Ставит ли вспышки при пуске по нему и через сколько секунд после пуска.
@export var uses_flashes: bool = true
@export var flash_delay: float = 0.8
## Уходит ли в разворот поперёк снаряда (иначе только вспышки).
@export var evades_projectiles: bool = true


func validate() -> PackedStringArray:
	var problems := super.validate()
	if reaction_time < 0.0:
		problems.append("reaction_time не может быть отрицательным")
	if gun_fire_cone_deg <= 0.0:
		problems.append("gun_fire_cone_deg должен быть больше нуля")
	if gun_range <= 0.0:
		problems.append("gun_range должен быть больше нуля")
	if burst_time <= 0.0:
		problems.append("burst_time должен быть больше нуля")
	return problems
