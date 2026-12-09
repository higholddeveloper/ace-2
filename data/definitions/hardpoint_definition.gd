class_name HardpointDefinition
extends Resource
## Точка подвески самолёта: положение, допустимые теги оружия и предельная масса.

@export var id: StringName
## Положение в осях самолёта (нос — −Z).
@export var position: Vector3 = Vector3.ZERO
## Оружие подходит, если хотя бы один его тег есть в этом списке; пустой список — подходит любое.
@export var allowed_tags: PackedStringArray = PackedStringArray()
@export var max_mass: float = 200.0  ## кг


func accepts(weapon: WeaponDefinition) -> bool:
	if weapon == null or weapon.mass > max_mass:
		return false
	if allowed_tags.is_empty():
		return true
	for tag in weapon.tags:
		if allowed_tags.has(tag):
			return true
	return false
