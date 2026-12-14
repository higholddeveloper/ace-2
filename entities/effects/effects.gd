class_name Effects
extends RefCounted
## Визуальные эффекты боя: взрыв (вспышка, огненный шар, обломки, столб дыма) и искры
## попадания. Эффекты создаются отдельными узлами в корне текущей сцены и сами удаляются;
## звук делает AudioManager по сигналу EventBus.impact.

## Сколько секунд живёт узел взрыва: дым дольше всех частиц.
const EXPLOSION_LIFETIME := 9.0
const SPARK_LIFETIME := 0.6

const FIRE_COLORS: Array[Color] = [Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.65, 0.2, 0.95), Color(0.75, 0.25, 0.08, 0.7), Color(0.15, 0.1, 0.08, 0.0)]
const SMOKE_COLORS: Array[Color] = [Color(0.16, 0.15, 0.14, 0.0), Color(0.2, 0.19, 0.18, 0.75), Color(0.42, 0.42, 0.42, 0.45), Color(0.6, 0.62, 0.64, 0.0)]
const SPARK_COLORS: Array[Color] = [Color("#fff0b0"), Color("#ff9a30"), Color(0.9, 0.3, 0.08, 0.0)]


static func explosion(context: Node, position: Vector3, radius: float) -> void:
	EventBus.impact.emit(position, &"explosion")
	var root := _effects_root(context)
	if root == null or not EffectKit.visuals_enabled():
		return
	var blast := Node3D.new()
	blast.name = "Explosion"
	root.add_child(blast)
	blast.global_position = position

	blast.add_child(_flash(radius))
	blast.add_child(_light(radius))
	blast.add_child(_fireball(radius))
	blast.add_child(_debris(radius))
	blast.add_child(_smoke(radius))

	var tween := blast.create_tween()
	tween.tween_interval(EXPLOSION_LIFETIME)
	tween.tween_callback(blast.queue_free)


static func spark(context: Node, position: Vector3) -> void:
	EventBus.impact.emit(position, &"spark")
	var root := _effects_root(context)
	if root == null or not EffectKit.visuals_enabled():
		return
	var burst := EffectKit.particles(7, 0.3, true)
	burst.name = "Spark"
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.direction = Vector3.UP
	burst.initial_velocity_min = 12.0
	burst.initial_velocity_max = 38.0
	burst.gravity = Vector3(0.0, -25.0, 0.0)
	burst.scale_amount_min = 0.25
	burst.scale_amount_max = 0.5
	burst.scale_amount_curve = EffectKit.size_curve(1.0, 0.8, 0.0)
	burst.color_ramp = EffectKit.ramp(SPARK_COLORS)
	root.add_child(burst)
	burst.global_position = position
	burst.emitting = true
	var tween := burst.create_tween()
	tween.tween_interval(SPARK_LIFETIME)
	tween.tween_callback(burst.queue_free)


## Короткая яркая вспышка в момент взрыва.
static func _flash(radius: float) -> Node3D:
	var flash := EffectKit.particles(1, 0.14, true)
	flash.name = "Flash"
	flash.one_shot = true
	flash.explosiveness = 1.0
	flash.initial_velocity_max = 0.0
	flash.scale_amount_min = radius * 1.8
	flash.scale_amount_max = radius * 1.8
	flash.scale_amount_curve = EffectKit.size_curve(0.4, 1.0, 0.7, 0.4)
	flash.color_ramp = EffectKit.ramp([Color(1.0, 0.97, 0.85, 1.0), Color(1.0, 0.8, 0.4, 0.0)] as Array[Color])
	flash.emitting = true
	return flash


static func _light(radius: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color("#ffb060")
	light.light_energy = 6.0
	light.omni_range = radius * 12.0
	light.shadow_enabled = false
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.6)
	return light


static func _fireball(radius: float) -> Node3D:
	var fire := EffectKit.particles(int(clampf(18.0 + radius * 1.2, 18.0, 60.0)), 1.15, false)
	fire.name = "Fireball"
	fire.one_shot = true
	fire.explosiveness = 0.85
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = radius * 0.35
	fire.spread = 180.0
	fire.direction = Vector3.UP
	fire.initial_velocity_min = radius * 0.3
	fire.initial_velocity_max = radius * 1.1
	fire.damping_min = radius * 0.5
	fire.damping_max = radius * 0.9
	fire.gravity = Vector3(0.0, radius * 0.3, 0.0)
	fire.scale_amount_min = radius * 0.8
	fire.scale_amount_max = radius * 1.5
	fire.scale_amount_curve = EffectKit.size_curve(0.45, 1.0, 0.75, 0.3)
	fire.color_ramp = EffectKit.ramp(FIRE_COLORS)
	fire.emitting = true
	return fire


## Раскалённые обломки: быстрые искры, летят по дуге.
static func _debris(radius: float) -> Node3D:
	var debris := EffectKit.particles(int(clampf(16.0 + radius * 1.5, 16.0, 60.0)), 1.6, true)
	debris.name = "Debris"
	debris.one_shot = true
	debris.explosiveness = 1.0
	debris.spread = 180.0
	debris.direction = Vector3.UP
	debris.initial_velocity_min = radius * 1.2
	debris.initial_velocity_max = radius * 3.2
	debris.gravity = Vector3(0.0, -18.0, 0.0)
	debris.scale_amount_min = maxf(radius * 0.1, 0.5)
	debris.scale_amount_max = maxf(radius * 0.22, 1.0)
	debris.scale_amount_curve = EffectKit.size_curve(1.0, 0.9, 0.0, 0.5)
	debris.color_ramp = EffectKit.ramp(SPARK_COLORS)
	debris.emitting = true
	return debris


## Дым: поднимается и растёт, темнее у основания.
static func _smoke(radius: float) -> Node3D:
	var smoke := EffectKit.particles(int(clampf(22.0 + radius * 1.6, 22.0, 64.0)), 7.5, false)
	smoke.name = "Smoke"
	smoke.one_shot = true
	smoke.explosiveness = 0.3
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.5
	smoke.spread = 90.0
	smoke.direction = Vector3.UP
	smoke.initial_velocity_min = radius * 0.2
	smoke.initial_velocity_max = radius * 0.8
	smoke.damping_min = radius * 0.15
	smoke.damping_max = radius * 0.3
	smoke.gravity = Vector3(0.0, radius * 0.1, 0.0)
	smoke.scale_amount_min = radius * 1.0
	smoke.scale_amount_max = radius * 1.9
	smoke.scale_amount_curve = EffectKit.size_curve(0.35, 0.8, 1.4, 0.35)
	smoke.color_ramp = EffectKit.ramp(SMOKE_COLORS)
	smoke.emitting = true
	return smoke


static func _effects_root(context: Node) -> Node:
	if context == null or not context.is_inside_tree():
		return null
	return context.get_tree().current_scene
