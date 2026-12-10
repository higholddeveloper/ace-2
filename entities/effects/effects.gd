class_name Effects
extends RefCounted
## Простые визуальные эффекты боя: взрыв и искры попадания. Эффекты создаются как отдельные
## узлы в корне текущей сцены и сами удаляются; звук делает AudioManager по сигналу EventBus.impact, настоящие частицы придут позже.


static func explosion(context: Node, position: Vector3, radius: float) -> void:
	EventBus.impact.emit(position, &"explosion")
	var root := _effects_root(context)
	if root == null:
		return
	var fireball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	fireball.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffb020")
	material.emission_enabled = true
	material.emission = Color("#ff7a20")
	material.emission_energy_multiplier = 3.0
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fireball.material_override = material
	fireball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fireball)
	fireball.global_position = position
	fireball.scale = Vector3.ONE * radius * 0.2

	var light := OmniLight3D.new()
	light.light_color = Color("#ffb060")
	light.light_energy = 6.0
	light.omni_range = radius * 12.0
	fireball.add_child(light)

	var tween := fireball.create_tween()
	tween.set_parallel(true)
	tween.tween_property(fireball, "scale", Vector3.ONE * radius, 0.5).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.7)
	tween.tween_property(light, "light_energy", 0.0, 0.5)
	tween.chain().tween_callback(fireball.queue_free)


static func spark(context: Node, position: Vector3) -> void:
	EventBus.impact.emit(position, &"spark")
	var root := _effects_root(context)
	if root == null:
		return
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	flash.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffe9a0")
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flash)
	flash.global_position = position
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3.ZERO, 0.12)
	tween.tween_callback(flash.queue_free)


static func _effects_root(context: Node) -> Node:
	if context == null or not context.is_inside_tree():
		return null
	return context.get_tree().current_scene
