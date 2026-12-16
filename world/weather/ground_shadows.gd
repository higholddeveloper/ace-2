class_name GroundShadows
extends Node
## Тени самолётов на земле: передаёт шейдеру местности положения самолётов, ближайших к
## камере. Тень нужна высоко: обычная тень солнца достаёт только на 1500 м от камеры, то есть
## до высоты около километра, а выше самолёт без тени казался бы висящим в пустоте. Шейдер
## местности проявляет эту тень выше 650 м, мягче и шире с высотой.

const MAX_CASTERS := 4
const REACH := 6000.0  ## дальше от камеры самолёты тени не бросают
const WING_HALF_SPAN := 12.0  ## радиус тени, м: крупнее самолёта (7 м), чтобы тень читалась с высоты

var terrain: TestTerrain
## Сколько теней передано в последний раз (для проверок).
var count: int = 0


func _process(_delta: float) -> void:
	update()


## Собирает самолёты в радиусе REACH от камеры, ближайшие первыми, и отдаёт шейдеру.
func update() -> void:
	if terrain == null:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var centre := camera.global_position if camera != null else Vector3.ZERO
	var found: Array[Aircraft] = []
	for node in get_tree().get_nodes_in_group(Aircraft.GROUP):
		var aircraft := node as Aircraft
		if aircraft != null and aircraft.alive and aircraft.is_visible_in_tree() \
				and aircraft.global_position.distance_to(centre) < REACH:
			found.append(aircraft)
	found.sort_custom(func(a: Aircraft, b: Aircraft) -> bool:
		return a.global_position.distance_squared_to(centre) < b.global_position.distance_squared_to(centre))
	count = mini(found.size(), MAX_CASTERS)
	for index in MAX_CASTERS:
		var value := Vector4.ZERO
		if index < count:
			var at := found[index].global_position
			value = Vector4(at.x, at.y, at.z, WING_HALF_SPAN)
		terrain.set_shader_value(StringName("shadow_caster_%d" % index), value)
