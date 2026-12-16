class_name AircraftLights
extends Node3D
## Огни самолёта: красный и зелёный на законцовках крыла (узлы TipLeft и TipRight модели, горят
## ровно), белый проблесковый маяк в хвосте (два коротких вспыхивания) и красный маяк на брюхе
## (одна вспышка раз в секунду). У каждого огня есть мягкий ореол, который не уменьшается с
## расстоянием: самолёт виден точкой издалека, особенно на закате и в грозу. Яркость задаёт
## погода (WeatherPreset.nav_light). Лежат в модели, поэтому в кабине не видны; на обломках
## погашены.

const TIP_ENERGY := 1.6  ## свечение материала законцовки при яркости 1
const GLOW_NEAR := 0.9  ## наименьший размер ореола, м
const GLOW_PER_METER := 0.0065  ## размер ореола на метр расстояния до камеры (около 0,4% высоты кадра)
const GLOW_MAX := 28.0
const STROBE_PERIOD := 1.7
const STROBE_FLASHES: Array[float] = [0.0, 0.22]  ## начала вспышек, с
const STROBE_LENGTH := 0.07
const BEACON_PERIOD := 1.1
const BEACON_LENGTH := 0.14
const WHITE := Color(0.95, 0.97, 1.0)

## Яркость огней, 0 — не горят. Выставляет Weather при смене погоды.
static var intensity: float = 1.0

var strobe_on: bool = false
var beacon_on: bool = false
var time: float = 0.0

var _aircraft: Aircraft
var _lights: Array[Dictionary] = []  ## {glow, color, kind, node}
var _tips: Array[StandardMaterial3D] = []


## Строит огни. Вызывается после того, как модель вставлена в самолёт.
func setup(aircraft: Aircraft) -> void:
	_aircraft = aircraft
	name = "AircraftLights"
	if not EffectKit.visuals_enabled():
		set_process(false)
		return
	var model := aircraft.get_node_or_null("Model") as Node3D
	var parent: Node3D = model if model != null else self
	var bounds := _model_bounds(model)
	_build_tip(parent, "TipLeft", Palette.DANGER, Vector3(-bounds.size.x * 0.5, 0.0, 0.0))
	_build_tip(parent, "TipRight", Palette.OK, Vector3(bounds.size.x * 0.5, 0.0, 0.0))
	_build_lamp(parent, "Strobe", WHITE, &"strobe",
			Vector3(0.0, bounds.end.y * 0.85, bounds.end.z - 0.5))
	_build_lamp(parent, "Beacon", Palette.DANGER, &"beacon",
			Vector3(0.0, bounds.position.y + 0.15, bounds.get_center().z))
	set_process(true)


## Габарит модели в осях самолёта (по сеткам; без сеток — типичный истребитель).
func _model_bounds(model: Node3D) -> AABB:
	var result := AABB()
	var first := true
	if model != null:
		var to_aircraft := _aircraft.global_transform.affine_inverse()
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.name.begins_with("Flame") or mesh.name.begins_with("Tip"):
				continue
			var box := to_aircraft * mesh.global_transform * mesh.get_aabb()
			result = box if first else result.merge(box)
			first = false
	if first:
		result = AABB(Vector3(-4.5, -0.8, -7.0), Vector3(9.0, 2.2, 14.0))
	return result


func _build_tip(parent: Node3D, node_name: String, color: Color, fallback: Vector3) -> void:
	var tip := parent.find_child(node_name, true, false) as Node3D
	var at := fallback
	if tip != null:
		at = parent.to_local(tip.global_position)
		var mesh := tip as MeshInstance3D
		if mesh != null:
			var material := mesh.get_active_material(0) as StandardMaterial3D
			if material != null:
				_tips.append(material)
	_lights.append({"glow": _glow(parent, node_name + "Glow", color, at), "color": color, "kind": &"steady"})


func _build_lamp(parent: Node3D, node_name: String, color: Color, kind: StringName, at: Vector3) -> void:
	var lamp := MeshInstance3D.new()
	lamp.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	sphere.radial_segments = 8
	sphere.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	sphere.material = material
	lamp.mesh = sphere
	lamp.position = at
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.visible = false
	parent.add_child(lamp)
	var glow := _glow(parent, node_name + "Glow", color, at)
	_lights.append({"glow": glow, "color": color, "kind": kind, "node": lamp})


## Ореол: светящаяся точка, всегда повёрнутая к камере, складывается с фоном.
func _glow(parent: Node3D, node_name: String, color: Color, at: Vector3) -> MeshInstance3D:
	var glow := MeshInstance3D.new()
	glow.name = node_name
	glow.mesh = EffectKit.puff_mesh(true)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_texture = EffectKit.soft_texture()
	material.albedo_color = color
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.disable_receive_shadows = true
	material.no_depth_test = false
	glow.material_override = material
	glow.position = at
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glow)
	return glow


func _process(delta: float) -> void:
	step(delta)
	_scale_glows()


## Один шаг: маяки мигают по таймеру, при intensity 0 и на обломках всё гаснет.
func step(delta: float) -> void:
	time += delta
	var lit := intensity > 0.0 and (_aircraft == null or _aircraft.alive)
	var in_strobe := false
	for start in STROBE_FLASHES:
		var t := fposmod(time, STROBE_PERIOD) - start
		in_strobe = in_strobe or (t >= 0.0 and t < STROBE_LENGTH)
	strobe_on = lit and in_strobe
	beacon_on = lit and fposmod(time, BEACON_PERIOD) < BEACON_LENGTH
	for tip in _tips:
		tip.emission_energy_multiplier = TIP_ENERGY * intensity if lit else 0.0
	for light in _lights:
		var kind: StringName = light["kind"]
		var on := lit if kind == &"steady" else (strobe_on if kind == &"strobe" else beacon_on)
		(light["glow"] as MeshInstance3D).visible = on
		if light.has("node"):
			(light["node"] as MeshInstance3D).visible = on


## Ореол растёт с расстоянием, чтобы оставаться видимой точкой.
func _scale_glows() -> void:
	var camera := get_viewport().get_camera_3d()
	for light in _lights:
		var glow := light["glow"] as MeshInstance3D
		if not glow.visible:
			continue
		var distance := camera.global_position.distance_to(glow.global_position) if camera != null else 50.0
		glow.scale = Vector3.ONE * clampf(distance * GLOW_PER_METER * clampf(intensity, 0.5, 2.5), GLOW_NEAR, GLOW_MAX)
