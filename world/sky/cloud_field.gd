class_name CloudField
extends Node3D
## Кучевые облака: CLUSTERS скоплений клубов на высоте BASE_MIN–BASE_MAX над квадратом
## ±FIELD_HALF_SIZE. Расклад один и тот же при каждом вылете (хеш WorldNoise), облака не мешают
## полёту и не закрывают маркеры целей (маркеры рисует HUD поверх). Высокий слой облаков —
## в шейдере неба. В headless не строится.

const CLUSTERS := 90
const FIELD_HALF_SIZE := 60000.0
const BASE_MIN := 2600.0
const BASE_MAX := 3600.0
## Над стартовой точкой облаков нет: первые секунды полёта небо чистое.
const CLEAR_RADIUS := 5000.0
const SHADER := preload("res://world/sky/cloud_puff.gdshader")
const SHADES: Array[float] = [0.0, 0.45, 0.85]

var _materials: Array[ShaderMaterial] = []
var _quad := QuadMesh.new()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for shade in SHADES:
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"shade", shade)
		_materials.append(material)
	for index in CLUSTERS:
		_build_cluster(index)


## Скопление: нижний ярус широких затенённых клубов и верхние светлые.
func _build_cluster(index: int) -> void:
	var r := func(salt: int) -> float: return WorldNoise.hash_cell(index * 13 + salt, index * 7 + salt * 3)
	var center := Vector2((r.call(1) * 2.0 - 1.0) * FIELD_HALF_SIZE, (r.call(2) * 2.0 - 1.0) * FIELD_HALF_SIZE)
	if center.length() < CLEAR_RADIUS:
		center = center.normalized() * CLEAR_RADIUS if center.length() > 1.0 else Vector2(CLEAR_RADIUS, 0.0)
	var base := lerpf(BASE_MIN, BASE_MAX, r.call(3))
	var width := lerpf(900.0, 2200.0, r.call(4))
	var cluster := Node3D.new()
	cluster.name = "Cloud%d" % index
	cluster.position = Vector3(center.x, base, center.y)
	add_child(cluster)
	var puffs := 6 + int(r.call(5) * 7.0)
	for puff in puffs:
		var a := WorldNoise.hash_cell(index * 31 + puff, puff * 17 + 5)
		var b := WorldNoise.hash_cell(puff * 23 + 9, index * 11 + puff)
		var c := WorldNoise.hash_cell(index + puff * 41, index * 3 + 77)
		var layer := 0 if puff < puffs / 2 else (1 if c < 0.6 else 2)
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
		var instance := MeshInstance3D.new()
		instance.mesh = _quad
		instance.material_override = _materials[0 if layer == 2 else (1 if layer == 1 else 2)]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position = offset
		instance.scale = Vector3.ONE * size
		instance.extra_cull_margin = size
		cluster.add_child(instance)
