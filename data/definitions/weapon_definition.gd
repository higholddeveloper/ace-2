class_name WeaponDefinition
extends ContentDefinition
## Описание оснащения: пушка, снаряд, бомба. Поля пушки и снаряда лежат в одном классе,
## каждая категория использует свои и проверяет их в validate().

enum Category { GUN, TRACKING_GLOW, TRACKING_SIGNAL, BOMB, AIR_GROUND }

@export var category: Category = Category.TRACKING_GLOW
## Теги совместимости с точками подвески: air, glow, short_range…
@export var tags: PackedStringArray = PackedStringArray()
@export var mass: float = 0.0  ## кг
## Сцена снаряда: для снарядов — Projectile.
@export var scene: PackedScene
@export var steering: SteeringParams
@export var min_range: float = 0.0  ## м
@export var max_range: float = 0.0  ## м
@export var damage: float = 0.0
@export var blast_radius: float = 0.0  ## м

@export_group("Пушка")
@export var muzzle_velocity: float = 1050.0  ## м/с
@export var fire_rate: float = 100.0  ## выстрелов в секунду
@export var ammo: int = 0
@export var spread_deg: float = 0.12  ## разброс, градусов
@export var tracer_every: int = 5  ## каждый N-й снаряд — трассирующий
@export var projectile_lifetime: float = 2.5  ## с


func is_tracking() -> bool:
	return category == Category.TRACKING_GLOW or category == Category.TRACKING_SIGNAL


## Бомба свободного падения: сбрасывается без захвата цели и падает по дуге.
func is_bomb() -> bool:
	return category == Category.BOMB


func validate() -> PackedStringArray:
	var problems := super.validate()
	if damage <= 0.0:
		problems.append("damage должен быть больше нуля")
	match category:
		Category.GUN:
			if muzzle_velocity <= 0.0 or fire_rate <= 0.0 or ammo <= 0:
				problems.append("пушка: muzzle_velocity, fire_rate и ammo должны быть больше нуля")
		Category.TRACKING_GLOW, Category.TRACKING_SIGNAL:
			if scene == null:
				problems.append("снаряд: не задана scene")
			if steering == null:
				problems.append("снаряд: не заданы параметры steering")
			else:
				problems.append_array(steering.validate())
			if blast_radius <= 0.0 or max_range <= min_range:
				problems.append("снаряд: проверьте blast_radius, min_range и max_range")
			if mass <= 0.0:
				problems.append("снаряд: не задана масса")
		Category.BOMB:
			if mass <= 0.0 or blast_radius <= 0.0:
				problems.append("бомба: mass и blast_radius должны быть больше нуля")
	return problems
