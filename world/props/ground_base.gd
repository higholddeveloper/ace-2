class_name GroundBase
extends Node3D
## Постройки на земле из простых тел: аэродром в центре карты (полоса, рулёжка и стоянка
## нарисованы на рельефе) и база у охраняемого объекта или точки назначения. Только вид:
## столкновений нет, в счёт задания не входят. Каждое здание стоит на самой низкой точке своего
## основания и уходит в землю, чтобы на склоне не висеть в воздухе.

enum Style {AIRFIELD, DEPOT}

const RUNWAY_HALF_WIDTH := 30.0
const RUNWAY_HALF_LENGTH := 1600.0

var style: Style = Style.DEPOT
var terrain: TestTerrain

var _materials: Dictionary[String, StandardMaterial3D] = {}


## Аэродром вокруг точки (x, z): полоса вдоль оси Z, рулёжка и стоянка справа от неё.
static func airfield(on: TestTerrain, at: Vector2) -> GroundBase:
	var base := GroundBase.new()
	base.name = "Airfield"
	base.style = Style.AIRFIELD
	base.terrain = on
	base.position = Vector3(at.x, 0.0, at.y)
	on.add_clearing(at, 2600.0)
	on.set_grass_area(at + Vector2(150.0, 0.0), Vector2(550.0, 1900.0))
	on.set_runway(at, RUNWAY_HALF_WIDTH, RUNWAY_HALF_LENGTH)
	on.add_pad(at + Vector2(170.0, 0.0), Vector2(12.0, 1350.0))
	on.add_pad(at + Vector2(330.0, 0.0), Vector2(140.0, 420.0))
	return base


## База у охраняемого объекта: склады, ангары, баки и купол на бетонной площадке.
static func depot(on: TestTerrain, at: Vector2) -> GroundBase:
	var base := GroundBase.new()
	base.name = "Depot"
	base.style = Style.DEPOT
	base.terrain = on
	base.position = Vector3(at.x, 0.0, at.y)
	on.add_clearing(at, 500.0)
	on.add_pad(at, Vector2(260.0, 200.0))
	return base


func _ready() -> void:
	match style:
		Style.AIRFIELD:
			_build_airfield()
		Style.DEPOT:
			_build_depot()


func _build_airfield() -> void:
	for index in 4:
		_hangar(Vector2(420.0, -240.0 + index * 160.0), Vector2(70.0, 55.0), 22.0)
	_tower(Vector2(300.0, 470.0))
	for index in 3:
		_tank(Vector2(470.0 + index * 34.0, 520.0), 13.0, 14.0)
	_box(Vector2(280.0, -480.0), Vector2(60.0, 30.0), 9.0, "building")
	_box(Vector2(360.0, -500.0), Vector2(30.0, 30.0), 12.0, "building")
	# Стоящие самолёты-силуэты на стоянке — просто плоские фигуры, чтобы стоянка не пустовала.
	for index in 5:
		_parked_jet(Vector2(270.0, -300.0 + index * 120.0))


func _build_depot() -> void:
	_hangar(Vector2(-120.0, -90.0), Vector2(80.0, 50.0), 20.0)
	_hangar(Vector2(-120.0, 10.0), Vector2(80.0, 50.0), 20.0)
	_box(Vector2(40.0, -120.0), Vector2(90.0, 35.0), 11.0, "building")
	_box(Vector2(70.0, -40.0), Vector2(40.0, 40.0), 16.0, "building")
	for row in 2:
		for column in 3:
			_tank(Vector2(10.0 + column * 42.0, 70.0 + row * 42.0), 16.0, 15.0)
	_dome(Vector2(-150.0, 130.0), 24.0)
	_mast(Vector2(-60.0, 140.0), 45.0)


func _ground_under(center: Vector2, half: Vector2) -> float:
	if terrain == null:
		return 0.0
	var origin := Vector2(position.x, position.z) + center
	var lowest := INF
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2.ZERO]:
		var at: Vector2 = origin + corner * half
		lowest = minf(lowest, terrain.surface_height(at.x, at.y))
	return lowest


func _material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var colors := {
		"hangar": Color("#8a8f8c"), "roof": Color("#5d6a66"), "building": Color("#a59f92"),
		"tank": Color("#c8c6bc"), "tower": Color("#d0ccc0"), "glass": Color("#3c5a66"),
		"dome": Color("#e2e2dc"), "mast": Color("#b44a3a"), "jet": Color("#6f7a80"),
	}
	var material := StandardMaterial3D.new()
	material.albedo_color = colors.get(key, Color.GRAY)
	material.roughness = 0.15 if key == "glass" else 0.85
	_materials[key] = material
	return material


func _place(mesh: Mesh, material_key: String, center: Vector2, base_height: float, lift: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(material_key)
	instance.position = Vector3(center.x, base_height + lift, center.y)
	add_child(instance)
	return instance


## Прямоугольное здание: стены уходят на 6 м в землю.
func _box(center: Vector2, size: Vector2, height: float, material_key: String) -> void:
	var ground := _ground_under(center, size * 0.5)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, height + 6.0, size.y)
	_place(mesh, material_key, center, ground, (height + 6.0) * 0.5 - 6.0)


## Ангар: коробка с полукруглой крышей вдоль оси X.
func _hangar(center: Vector2, size: Vector2, height: float) -> void:
	var ground := _ground_under(center, size * 0.5)
	var walls := BoxMesh.new()
	walls.size = Vector3(size.x, height * 0.55 + 6.0, size.y)
	_place(walls, "hangar", center, ground, (height * 0.55 + 6.0) * 0.5 - 6.0)
	var roof := CylinderMesh.new()
	roof.top_radius = size.y * 0.5
	roof.bottom_radius = size.y * 0.5
	roof.height = size.x
	roof.radial_segments = 16
	var roof_instance := _place(roof, "roof", center, ground, height * 0.55)
	roof_instance.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	# После поворота локальная ось X смотрит вверх: сплющиваем крышу по высоте.
	roof_instance.scale = Vector3((height * 0.45) / (size.y * 0.5), 1.0, 1.0)


func _tank(center: Vector2, radius: float, height: float) -> void:
	var ground := _ground_under(center, Vector2(radius, radius))
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height + 4.0
	mesh.radial_segments = 16
	_place(mesh, "tank", center, ground, (height + 4.0) * 0.5 - 4.0)


func _tower(center: Vector2) -> void:
	var ground := _ground_under(center, Vector2(8.0, 8.0))
	var shaft := CylinderMesh.new()
	shaft.top_radius = 4.0
	shaft.bottom_radius = 5.0
	shaft.height = 34.0
	_place(shaft, "tower", center, ground, 15.0)
	var cab := CylinderMesh.new()
	cab.top_radius = 9.0
	cab.bottom_radius = 7.0
	cab.height = 6.0
	cab.radial_segments = 8
	_place(cab, "glass", center, ground, 35.0)


func _dome(center: Vector2, radius: float) -> void:
	var ground := _ground_under(center, Vector2(radius, radius))
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	_place(mesh, "dome", center, ground, radius * 0.35)


func _mast(center: Vector2, height: float) -> void:
	var ground := _ground_under(center, Vector2(3.0, 3.0))
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.6
	mesh.bottom_radius = 1.5
	mesh.height = height
	mesh.radial_segments = 6
	_place(mesh, "mast", center, ground, height * 0.5 - 2.0)


## Самолёт на стоянке: фюзеляж и крыло из двух плоских коробок, нос на полосу (−X).
func _parked_jet(center: Vector2) -> void:
	var ground := _ground_under(center, Vector2(10.0, 8.0))
	var body := BoxMesh.new()
	body.size = Vector3(18.0, 2.4, 2.4)
	_place(body, "jet", center, ground, 2.2)
	var wing := BoxMesh.new()
	wing.size = Vector3(6.0, 0.5, 13.0)
	_place(wing, "jet", center + Vector2(1.5, 0.0), ground, 2.0)
	var tail := BoxMesh.new()
	tail.size = Vector3(3.0, 0.4, 6.0)
	_place(tail, "jet", center + Vector2(7.5, 0.0), ground, 2.4)
