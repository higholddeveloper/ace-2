class_name TargetTracker
extends RefCounted
## Слежение снаряда за целью. Держит текущую цель и выбирает самый яркий источник свечения
## в узком конусе вокруг неё. Вспышка, оказавшаяся рядом с целью и ярче её, перетягивает
## снаряд на себя; чем выше flash_resistance, тем сильнее вспышка «приглушается». Яркость
## источников падает с квадратом расстояния.

var params: SteeringParams
var target: Trackable

var _own_side: StringName


func _init(steering: SteeringParams, own_side: StringName, initial_target: Trackable) -> void:
	params = steering
	_own_side = own_side
	target = initial_target


## Обновляет захват и возвращает текущую цель (null — снаряд потерял цель).
func update(registry: TargetRegistry, position: Vector3, forward: Vector3) -> Trackable:
	if registry == null:
		return target
	var has_target := target != null and is_instance_valid(target) and target.is_inside_tree()
	var los_direction := forward
	if has_target:
		los_direction = (target.world_position() - position).normalized()
	var view_limit := deg_to_rad(params.view_limit_deg)
	var cone := deg_to_rad(params.focus_cone_deg)

	var best: Trackable = null
	var best_score := 0.0
	for candidate in registry.all():
		if candidate.side == _own_side:
			continue
		var offset := candidate.world_position() - position
		var distance := offset.length()
		if distance < 1.0:
			continue
		var direction := offset / distance
		if direction.angle_to(forward) > view_limit:
			continue
		if has_target and candidate != target and direction.angle_to(los_direction) > cone:
			continue
		var intensity := candidate.glow_towards(position)
		if candidate.is_flash:
			intensity *= 1.0 - params.flash_resistance
		var score := intensity / (distance * distance)
		if candidate == target:
			score *= 1.25  # небольшой гистерезис: цель не бросают из-за пустяка
		if score > best_score:
			best_score = score
			best = candidate
	target = best
	return target
