class_name EffectKit
extends RefCounted
## Общие заготовки частиц: мягкий круглый спрайт, материалы дыма и огня, настроенный
## CPUParticles3D и градиент. Всё создаётся без ассетов и кэшируется, чтобы взрывы и дым
## не плодили ресурсы. CPUParticles3D, а не GPUParticles3D: работает во всех рендерерах
## и в headless, а частиц на эффект десятки, не тысячи.

const FLAME_SHADER := preload("res://entities/effects/flame.gdshader")

static var _cache: Dictionary = {}
## Проверки включают эффекты и в headless, чтобы убедиться, что узлы собираются.
static var force_visuals: bool = false


## Частицы нужны только там, где есть что рисовать: в headless их не строят.
static func visuals_enabled() -> bool:
	return force_visuals or DisplayServer.get_name() != "headless"


## Белый круг с мягким краем; альфа убывает от центра.
static func soft_texture() -> Texture2D:
	if _cache.has(&"soft"):
		return _cache[&"soft"]
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	_cache[&"soft"] = texture
	return texture


## Материал спрайтов частиц: цвет берётся из частицы. additive — огонь и искры (складывается
## с фоном), иначе дым (обычное смешивание).
static func puff_material(additive: bool) -> StandardMaterial3D:
	var key := &"puff_add" if additive else &"puff_mix"
	if _cache.has(key):
		return _cache[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.albedo_texture = soft_texture()
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	_cache[key] = material
	return material


## Квадрат 1 × 1 для спрайтов; один на всех.
static func puff_mesh(additive: bool) -> QuadMesh:
	var key := &"mesh_add" if additive else &"mesh_mix"
	if _cache.has(key):
		return _cache[key]
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = puff_material(additive)
	_cache[key] = mesh
	return mesh


## Градиент по цветам, равномерно по времени жизни частицы.
static func ramp(colors: Array[Color]) -> Gradient:
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var count := colors.size()
	for index in count:
		offsets.append(float(index) / float(count - 1))
	gradient.offsets = offsets
	gradient.colors = PackedColorArray(colors)
	return gradient


## Кривая размера по времени жизни: от start через peak (в момент peak_at) к finish.
static func size_curve(start: float, peak: float, finish: float, peak_at: float = 0.3) -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, start))
	curve.add_point(Vector2(peak_at, peak))
	curve.add_point(Vector2(1.0, finish))
	return curve


## Заготовка CPUParticles3D с мягкими спрайтами; остальное настраивает вызывающий.
static func particles(amount: int, lifetime: float, additive: bool) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.amount = GraphicsQuality.scaled_amount(amount)
	emitter.lifetime = lifetime
	emitter.mesh = puff_mesh(additive)
	emitter.local_coords = false
	emitter.gravity = Vector3.ZERO
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return emitter


## Конус пламени: основание в начале координат, острие на +Z длиной 1 (длину задают
## масштабом по Z у возвращённого узла). Нос самолёта — −Z, сопла смотрят на +Z.
static func flame_cone(radius: float, tint: Color, intensity: float) -> Node3D:
	var pivot := Node3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := ShaderMaterial.new()
	material.shader = FLAME_SHADER
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"intensity", intensity)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	instance.position = Vector3(0.0, 0.0, 0.5)
	pivot.add_child(instance)
	return pivot


## Цвет и яркость конуса пламени.
static func set_flame_look(pivot: Node3D, tint: Color, intensity: float) -> void:
	var material := (pivot.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"intensity", intensity)
