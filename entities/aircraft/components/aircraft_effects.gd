class_name AircraftEffects
extends Node3D
## Видимая жизнь самолёта: пламя сопел (длина и цвет зависят от режима двигателя, на
## форсаже длинный язык с голубой сердцевиной) и дым с огнём от повреждений. Сопла берутся
## из модели: любой узел с именем Nozzle*, так что подойдёт любая модель. Без сопел пламя
## ставится в хвост. Дым и огонь продолжаются на обломках.

const SMOKE_START := 0.55  ## доля прочности, ниже которой пошёл дым
const FIRE_START := 0.3  ## ниже — ещё и огонь
const FALLBACK_NOZZLE := Vector3(0.0, 0.0, 6.5)
const NOZZLE_FLAME_SHARE := 1.25  ## радиус пламени от радиуса сопла

const IDLE_LENGTH := 0.8
const MILITARY_LENGTH := 2.8
const AFTERBURNER_LENGTH := 7.0
const CORE_SHARE := 0.55

const FLAME_OUTER := Color(1.0, 0.45, 0.12, 0.9)
const FLAME_OUTER_AFTERBURNER := Color(1.0, 0.55, 0.2, 1.0)
const FLAME_CORE := Color(0.45, 0.65, 1.0, 1.0)
const FLAME_CORE_AFTERBURNER := Color(0.55, 0.75, 1.0, 1.0)

var _aircraft: Aircraft
var _flames: Array[Dictionary] = []  ## {outer, core, radius}
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _length: float = 0.0
var _time: float = 0.0


## Строит эффекты. Вызывается после того, как модель вставлена в самолёт.
func setup(aircraft: Aircraft) -> void:
	_aircraft = aircraft
	name = "AircraftEffects"
	if not EffectKit.visuals_enabled():
		set_process(false)
		return
	_build_flames()
	_build_damage()


func _build_flames() -> void:
	var positions: Array[Vector3] = []
	var radii: Array[float] = []
	var model := _aircraft.get_node_or_null("Model")
	if model != null:
		for node in model.find_children("Nozzle*", "Node3D", true, false):
			var spot := node as Node3D
			var radius := 0.5
			var visual := spot as VisualInstance3D
			if visual != null:
				var box := visual.get_aabb().size
				radius = maxf(minf(box.x, box.y) * 0.5, 0.2)
			positions.append(_aircraft.to_local(spot.global_position) + Vector3(0.0, 0.0, 0.12))
			radii.append(radius)
	if positions.is_empty():
		positions.append(FALLBACK_NOZZLE)
		radii.append(0.7)
	# Пламя живёт в модели: когда камера внутри кабины, модель скрыта, и язык не торчит в кадр.
	var parent: Node = model if model != null else self
	for index in positions.size():
		var radius := radii[index] * NOZZLE_FLAME_SHARE
		var outer := EffectKit.flame_cone(radius, FLAME_OUTER, 1.0)
		var core := EffectKit.flame_cone(radius * 0.55, FLAME_CORE, 1.0)
		outer.position = positions[index]
		core.position = positions[index]
		outer.name = "Flame%d" % index
		core.name = "FlameCore%d" % index
		parent.add_child(outer)
		parent.add_child(core)
		_flames.append({"outer": outer, "core": core, "radius": radius})


func _build_damage() -> void:
	_smoke = EffectKit.particles(40, 3.2, false)
	_smoke.name = "DamageSmoke"
	_smoke.emitting = false
	_smoke.direction = Vector3.UP
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 1.5
	_smoke.initial_velocity_max = 4.0
	_smoke.gravity = Vector3(0.0, 1.6, 0.0)
	_smoke.scale_amount_min = 3.0
	_smoke.scale_amount_max = 5.0
	_smoke.scale_amount_curve = EffectKit.size_curve(0.25, 0.8, 1.6, 0.4)
	_smoke.color_ramp = EffectKit.ramp(Effects.SMOKE_COLORS)
	_smoke.position = Vector3(0.0, 0.2, 3.0)
	add_child(_smoke)

	_fire = EffectKit.particles(30, 0.7, true)
	_fire.name = "DamageFire"
	_fire.emitting = false
	_fire.direction = Vector3(0.0, 0.3, 1.0)
	_fire.spread = 20.0
	_fire.initial_velocity_min = 3.0
	_fire.initial_velocity_max = 8.0
	_fire.scale_amount_min = 1.6
	_fire.scale_amount_max = 2.6
	_fire.scale_amount_curve = EffectKit.size_curve(0.6, 1.0, 0.1, 0.25)
	_fire.color_ramp = EffectKit.ramp(Effects.FIRE_COLORS)
	_fire.position = Vector3(0.0, 0.1, 2.0)
	add_child(_fire)


func _process(delta: float) -> void:
	if _aircraft == null or not _aircraft.is_inside_tree():
		return
	_time += delta
	_update_flames(delta)
	_update_damage()


## Режим двигателя → длина и цвет пламени.
func _update_flames(delta: float) -> void:
	var target := 0.0
	var afterburner := false
	if _aircraft.alive and _aircraft.propulsion != null and _aircraft.propulsion.fuel > 0.0:
		var power := _aircraft.propulsion.power
		afterburner = _aircraft.propulsion.afterburner_active
		target = lerpf(IDLE_LENGTH, MILITARY_LENGTH, clampf(power, 0.0, 1.0))
		if afterburner:
			target = AFTERBURNER_LENGTH
	_length = lerpf(_length, target, clampf(delta * 8.0, 0.0, 1.0))
	var visible_flame := _length > 0.15
	var flicker := 1.0 + 0.1 * sin(_time * 53.0) + 0.06 * sin(_time * 91.0 + 1.3)
	var outer_color := FLAME_OUTER_AFTERBURNER if afterburner else FLAME_OUTER
	var core_color := FLAME_CORE_AFTERBURNER if afterburner else FLAME_CORE
	for flame: Dictionary in _flames:
		var outer := flame["outer"] as Node3D
		var core := flame["core"] as Node3D
		var radius: float = flame["radius"]
		outer.visible = visible_flame
		core.visible = visible_flame
		if not visible_flame:
			continue
		var length := _length * flicker
		var width := radius * (1.2 + 0.7 * (_length / AFTERBURNER_LENGTH))
		outer.scale = Vector3(width, width, length)
		core.scale = Vector3(width, width, length * CORE_SHARE)
		EffectKit.set_flame_look(outer, outer_color, 1.1 if afterburner else 0.8)
		EffectKit.set_flame_look(core, core_color, 0.8 if afterburner else 0.6)


## Дым и огонь по доле прочности; на обломках горит, пока цел узел.
func _update_damage() -> void:
	var health := 1.0
	if _aircraft.damage_model != null:
		health = _aircraft.damage_model.fraction()
	var wrecked := not _aircraft.alive
	_smoke.emitting = wrecked or health < SMOKE_START
	_fire.emitting = wrecked or health < FIRE_START
	var worse := clampf(1.0 - health / SMOKE_START, 0.0, 1.0)
	_smoke.scale_amount_max = 8.0 if wrecked else 5.0 + 3.0 * worse
