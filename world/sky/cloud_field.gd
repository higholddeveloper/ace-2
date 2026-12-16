class_name CloudField
extends Node3D
## Кучевые облака: CLUSTERS скоплений клубов на высоте BASE_MIN–BASE_MAX над квадратом
## ±FIELD_HALF_SIZE. Расклад один и тот же при каждом вылете (хеш WorldNoise), облака не мешают
## полёту и не закрывают маркеры целей (маркеры рисует HUD поверх). Высокий слой облаков —
## в шейдере неба. Скопление — один MultiMesh (один вызов отрисовки на всё скопление, а не на клуб);
## оттенок клуба передаётся в шейдер через пользовательские данные экземпляра. Узлы облаков в headless
## не строятся, а карта теней на земле (shadow_map) считается всегда: по ней шейдер местности
## затемняет землю под облаками.

const CLUSTERS := 90
const FIELD_HALF_SIZE := 60000.0
const BASE_MIN := 2600.0
const BASE_MAX := 3600.0
## Над стартовой точкой облаков нет: первые секунды полёта небо чистое.
const CLEAR_RADIUS := 5000.0
const SHADOW_MAP_SIZE := 1024
const SHADOW_MAP_HALF_SIZE := 65000.0
## Средняя высота нижней кромки облаков: от неё считается сдвиг тени при косом солнце.
const SHADOW_HEIGHT := 3100.0
const SHADER := preload("res://world/sky/cloud_puff.gdshader")
## Оттенок клуба по ярусу (0 — светлый, 1 — серый): верхний ярус светлее нижнего.
const TIER_SHADE: Array[float] = [0.85, 0.45, 0.0]

## Погода (WeatherPreset): число скоплений, цвета и плотность клубов. Задаётся до add_child().
var preset: WeatherPreset = WeatherPreset.get_preset(WeatherPreset.CLEAR)

## Карта теней облаков: R8, 1 — под плотным облаком, 0 — чистое небо. Покрывает квадрат
## ±SHADOW_MAP_HALF_SIZE вокруг центра мира; шейдер местности берёт её с поправкой на солнце.
var shadow_image: Image
var shadow_map: ImageTexture

var _material: ShaderMaterial
var _quad := QuadMesh.new()


func _ready() -> void:
	_rasterize_shadows()
	if not EffectKit.visuals_enabled():
		return
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"light_color", preset.puff_light)
	_material.set_shader_parameter(&"shadow_color", preset.puff_shadow)
	_material.set_shader_parameter(&"opacity", preset.puff_opacity)
	for index in cluster_count():
		_build_cluster(index)


## Сколько скоплений строится при этой погоде. Расклад не меняется: при меньшем числе
## остаются первые по номеру, при большем добавляются новые.
func cluster_count() -> int:
	return roundi(CLUSTERS * preset.cumulus)


## Расклад скопления по номеру: центр (x, z), высота нижней кромки, ширина и клубы
## [{offset: Vector3, size: float, layer: int}]. Одни и те же числа строят и облака, и тени.
static func layout(index: int) -> Dictionary:
	var r := func(salt: int) -> float: return WorldNoise.hash_cell(index * 13 + salt, index * 7 + salt * 3)
	var center := Vector2((r.call(1) * 2.0 - 1.0) * FIELD_HALF_SIZE, (r.call(2) * 2.0 - 1.0) * FIELD_HALF_SIZE)
	if center.length() < CLEAR_RADIUS:
		center = center.normalized() * CLEAR_RADIUS if center.length() > 1.0 else Vector2(CLEAR_RADIUS, 0.0)
	var base := lerpf(BASE_MIN, BASE_MAX, r.call(3))
	var width := lerpf(900.0, 2200.0, r.call(4))
	var count := 6 + int(r.call(5) * 7.0)
	var puffs: Array[Dictionary] = []
	for puff in count:
		var a := WorldNoise.hash_cell(index * 31 + puff, puff * 17 + 5)
		var b := WorldNoise.hash_cell(puff * 23 + 9, index * 11 + puff)
		var c := WorldNoise.hash_cell(index + puff * 41, index * 3 + 77)
		var layer := 0 if puff < count / 2 else (1 if c < 0.6 else 2)
		var offset := Vector3((a - 0.5) * width, 0.0, (b - 0.5) * width * 0.6)
		var size := lerpf(500.0, 900.0, c)
		match layer:
			0:
				offset.y = c * 80.0
				size *= 1.2
			1:
				offset.y = 220.0 + c * 200.0
				offset.x *= 0.7
			2:
				offset.y = 420.0 + c * 260.0
				offset.x *= 0.45
				offset.z *= 0.5
				size *= 0.8
		puffs.append({"offset": offset, "size": size, "layer": layer})
	return {"center": center, "base": base, "width": width, "puffs": puffs}


## Скопление: нижний ярус широких затенённых клубов и верхние светлые.
func _build_cluster(index: int) -> void:
	var shape := layout(index)
	var center: Vector2 = shape["center"]
	var puffs: Array = shape["puffs"]
	var cluster := Node3D.new()
	cluster.name = "Cloud%d" % index
	cluster.position = Vector3(center.x, shape["base"], center.y)
	add_child(cluster)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _quad
	multimesh.instance_count = puffs.size()
	var reach := 0.0
	for puff in puffs.size():
		var offset: Vector3 = puffs[puff]["offset"]
		var size: float = puffs[puff]["size"]
		multimesh.set_instance_transform(puff, Transform3D(Basis.from_scale(Vector3.ONE * size), offset))
		multimesh.set_instance_custom_data(puff, Color(TIER_SHADE[puffs[puff]["layer"]], 0.0, 0.0, 0.0))
		reach = maxf(reach, maxf(absf(offset.x), maxf(offset.y, absf(offset.z))) + size)
	# Клуб — повёрнутый к камере квадрат со стороной size: габарит скопления с запасом.
	multimesh.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	var instance := MultiMeshInstance3D.new()
	instance.name = "Puffs"
	instance.multimesh = multimesh
	instance.material_override = _material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cluster.add_child(instance)


## Рисует тени клубов на карту: мягкий диск на каждый клуб, где перекрываются — плотнее.
func _rasterize_shadows() -> void:
	var texel := SHADOW_MAP_HALF_SIZE * 2.0 / SHADOW_MAP_SIZE
	var density := PackedFloat32Array()
	density.resize(SHADOW_MAP_SIZE * SHADOW_MAP_SIZE)
	for index in cluster_count():
		var shape := layout(index)
		var center: Vector2 = shape["center"]
		for puff: Dictionary in shape["puffs"]:
			var offset: Vector3 = puff["offset"]
			var at := center + Vector2(offset.x, offset.z)
			var radius: float = puff["size"] * 0.5
			var weight := 0.8 if puff["layer"] == 0 else 0.55
			var x0 := maxi(floori((at.x - radius + SHADOW_MAP_HALF_SIZE) / texel), 0)
			var x1 := mini(ceili((at.x + radius + SHADOW_MAP_HALF_SIZE) / texel), SHADOW_MAP_SIZE - 1)
			var y0 := maxi(floori((at.y - radius + SHADOW_MAP_HALF_SIZE) / texel), 0)
			var y1 := mini(ceili((at.y + radius + SHADOW_MAP_HALF_SIZE) / texel), SHADOW_MAP_SIZE - 1)
			for y in range(y0, y1 + 1):
				for x in range(x0, x1 + 1):
					var from_center := Vector2((x + 0.5) * texel - SHADOW_MAP_HALF_SIZE, (y + 0.5) * texel - SHADOW_MAP_HALF_SIZE).distance_to(at) / radius
					if from_center < 1.0:
						var cell := y * SHADOW_MAP_SIZE + x
						density[cell] = minf(density[cell] + weight * (1.0 - from_center * from_center), 1.0)
	var bytes := PackedByteArray()
	bytes.resize(density.size())
	for cell in density.size():
		bytes[cell] = int(density[cell] * 255.0)
	shadow_image = Image.create_from_data(SHADOW_MAP_SIZE, SHADOW_MAP_SIZE, false, Image.FORMAT_R8, bytes)
	shadow_map = ImageTexture.create_from_image(shadow_image)


## Плотность тени облаков под точкой мира (x, z): 0..1 по карте теней.
func shadow_at(world_xz: Vector2) -> float:
	if shadow_image == null:
		return 0.0
	var pixel := (world_xz + Vector2.ONE * SHADOW_MAP_HALF_SIZE) / (SHADOW_MAP_HALF_SIZE * 2.0) * SHADOW_MAP_SIZE
	if pixel.x < 0.0 or pixel.y < 0.0 or pixel.x >= SHADOW_MAP_SIZE or pixel.y >= SHADOW_MAP_SIZE:
		return 0.0
	return shadow_image.get_pixel(int(pixel.x), int(pixel.y)).r
