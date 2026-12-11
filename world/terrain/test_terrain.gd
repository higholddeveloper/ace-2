class_name TestTerrain
extends StaticBody3D
## Тестовый рельеф для песочниц: холмы и горы из шума, ровная площадка вокруг начала координат.
## Меш и коллизия строятся при запуске, поэтому ассетов не требуется.

const CELLS := 256
const CELL_SIZE := 250.0  ## м; всего 64 × 64 км
const MAX_HEIGHT := 1200.0
const FLAT_RADIUS := 2500.0  ## вокруг начала координат рельефа нет
const BLEND_RADIUS := 4500.0
const SHADER := preload("res://world/terrain/terrain_grid.gdshader")

var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 20260
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 5
	_noise.frequency = 0.00004
	_build()


## Высота рельефа в точке, м.
func get_height(x: float, z: float) -> float:
	var distance := Vector2(x, z).length()
	var mask := smoothstep(FLAT_RADIUS, BLEND_RADIUS, distance)
	var value := clampf(_noise.get_noise_2d(x, z) * 1.6 + 0.1, 0.0, 1.0)
	return value * value * MAX_HEIGHT * mask


## Высота поверхности сетки рельефа в точке, м: как у треугольников меша и коллизии
## (get_height даёт гладкий шум, а сетка между узлами плоская). На ней стоят наземные мишени.
func surface_height(x: float, z: float) -> float:
	var half := CELLS * CELL_SIZE * 0.5
	var u := clampf((x + half) / CELL_SIZE, 0.0, CELLS - 0.001)
	var v := clampf((z + half) / CELL_SIZE, 0.0, CELLS - 0.001)
	var column := floori(u)
	var row := floori(v)
	var fu := u - column
	var fv := v - row
	var x0 := column * CELL_SIZE - half
	var z0 := row * CELL_SIZE - half
	var top_left := get_height(x0, z0)
	var top_right := get_height(x0 + CELL_SIZE, z0)
	var bottom_left := get_height(x0, z0 + CELL_SIZE)
	# Диагональ клетки идёт из верхнего правого узла в нижний левый, как в _build().
	if fu + fv <= 1.0:
		return top_left + (top_right - top_left) * fu + (bottom_left - top_left) * fv
	var bottom_right := get_height(x0 + CELL_SIZE, z0 + CELL_SIZE)
	return bottom_right + (bottom_left - bottom_right) * (1.0 - fu) + (top_right - bottom_right) * (1.0 - fv)


func _build() -> void:
	var count := CELLS + 1
	var half := CELLS * CELL_SIZE * 0.5
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(count * count)
	normals.resize(count * count)
	colors.resize(count * count)

	for row in count:
		for column in count:
			var x := column * CELL_SIZE - half
			var z := row * CELL_SIZE - half
			var height := get_height(x, z)
			var index := row * count + column
			vertices[index] = Vector3(x, height, z)
			var slope_x := get_height(x + CELL_SIZE, z) - get_height(x - CELL_SIZE, z)
			var slope_z := get_height(x, z + CELL_SIZE) - get_height(x, z - CELL_SIZE)
			normals[index] = Vector3(-slope_x, 2.0 * CELL_SIZE, -slope_z).normalized()
			colors[index] = _color_for(height, normals[index].y)

	var indices := PackedInt32Array()
	indices.resize(CELLS * CELLS * 6)
	var cursor := 0
	for row in CELLS:
		for column in CELLS:
			var top_left := row * count + column
			var top_right := top_left + 1
			var bottom_left := top_left + count
			var bottom_right := bottom_left + 1
			indices[cursor] = top_left
			indices[cursor + 1] = top_right
			indices[cursor + 2] = bottom_left
			indices[cursor + 3] = top_right
			indices[cursor + 4] = bottom_right
			indices[cursor + 5] = bottom_left
			cursor += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var material := ShaderMaterial.new()
	material.shader = SHADER
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = mesh.create_trimesh_shape()
	add_child(collision)


## Низины — тёмно-зелёные, склоны — серые, вершины — светлые.
func _color_for(height: float, normal_y: float) -> Color:
	var lowland := Color("#25382f")
	var rock := Color("#5b6366")
	var peak := Color("#c9d6d4")
	var color := lowland.lerp(rock, smoothstep(40.0, 500.0, height))
	color = color.lerp(peak, smoothstep(850.0, 1150.0, height))
	return color.lerp(rock, (1.0 - smoothstep(0.7, 0.9, normal_y)) * 0.7)
