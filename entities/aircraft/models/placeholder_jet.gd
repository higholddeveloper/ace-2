extends Node3D
## Временная модель самолёта из примитивов (нос — −Z). Размеры и компоновка задаются
## свойствами, поэтому разные самолёты — это разные .tscn с этим же скриптом
## (striker: placeholder_jet.tscn, остальные — models/<id>_jet.tscn).
## Заменяется настоящей моделью из assets/ без правки кода: достаточно указать другую
## model_scene в AircraftDefinition.

@export_group("Фюзеляж")
@export var fuselage_length: float = 13.5
@export var fuselage_radius: float = 0.85
@export var nose_length: float = 3.0
@export var canopy_z: float = -3.0

@export_group("Крыло")
@export var wing_span: float = 9.4
@export var wing_root_chord: float = 4.4
@export var wing_tip_chord: float = 1.4
@export var wing_sweep_deg: float = 32.0
@export var wing_z: float = 1.2
## Наплыв крыла вдоль фюзеляжа к кабине, м по длине (0 — нет).
@export var lerx_length: float = 3.0

@export_group("Оперение")
@export var tail_span: float = 5.6
@export var tail_z: float = 5.6
## Два киля (с развалом наружу) или один по оси.
@export var twin_fins: bool = true
@export var fin_height: float = 2.4
@export var fin_offset_x: float = 1.4
@export var fin_z: float = 4.8

@export_group("Двигатели")
## 1 — один двигатель в фюзеляже, 2 — две гондолы по бокам.
@export_range(1, 2) var engines: int = 2
@export var engine_offset_x: float = 1.3
@export var engine_radius: float = 0.55
@export var engine_length: float = 7.0
@export var engine_z: float = 2.6

@export_group("Окраска")
@export var hull_color: Color = Color("#5a6670")
@export var accent_color: Color = Color("#39d0c8")


func _ready() -> void:
	var hull := _material(hull_color, 0.4)
	var accent := _material(accent_color, 0.3)
	accent.emission_enabled = true
	accent.emission = accent_color
	accent.emission_energy_multiplier = 0.6

	_add_capsule("Fuselage", Vector3(0.0, 0.0, 0.0), fuselage_radius, fuselage_length, hull)
	_add_capsule("Nose", Vector3(0.0, 0.0, -fuselage_length * 0.5 + 0.2), fuselage_radius * 0.55, nose_length, hull)
	_add_box("Canopy", Vector3(0.0, fuselage_radius * 0.85, canopy_z), Vector3(fuselage_radius, 0.5, 2.6),
			_material(Palette.BG_DEEP, 0.1))
	for side: float in [-1.0, 1.0]:
		_add_wing(side, hull)
		_add_tailplane(side, hull)
	if engines == 2:
		for side: float in [-1.0, 1.0]:
			_add_capsule("Engine", Vector3(side * engine_offset_x, -0.15, engine_z), engine_radius, engine_length, hull)
			_add_box("Nozzle", Vector3(side * engine_offset_x, -0.15, engine_z + engine_length * 0.5),
					Vector3(engine_radius * 1.5, engine_radius * 1.5, 0.3), _material(Palette.METAL_DARK, 0.6))
	else:
		_add_box("Nozzle", Vector3(0.0, 0.0, fuselage_length * 0.5), Vector3(fuselage_radius * 1.4, fuselage_radius * 1.4, 0.3),
				_material(Palette.METAL_DARK, 0.6))
	if twin_fins:
		for side: float in [-1.0, 1.0]:
			var fin := _add_box("Fin", Vector3(side * fin_offset_x, fuselage_radius * 0.5 + fin_height * 0.5, fin_z),
					Vector3(0.14, fin_height, 2.6), hull)
			fin.rotation_degrees = Vector3(0.0, 0.0, -side * 12.0)
	else:
		_add_box("Fin", Vector3(0.0, fuselage_radius * 0.6 + fin_height * 0.5, fin_z), Vector3(0.14, fin_height, 2.8), hull)
	if lerx_length > 0.0:
		for side: float in [-1.0, 1.0]:
			var lerx := _add_box("Lerx", Vector3(side * fuselage_radius * 1.1, -0.05, wing_z - wing_root_chord * 0.5 - lerx_length * 0.5),
					Vector3(fuselage_radius * 1.2, 0.12, lerx_length), hull)
			lerx.rotation_degrees = Vector3(0.0, -side * 18.0, 0.0)
	# Цветные законцовки помогают читать крен и курс в погоне.
	var root_x := fuselage_radius * 0.8
	var tip_z := wing_z - wing_root_chord * 0.5 + _sweep_offset(wing_span * 0.5 - root_x) + wing_tip_chord * 0.5
	_add_box("TipLeft", Vector3(-wing_span * 0.5 - 0.1, -0.17, tip_z), Vector3(0.3, 0.3, maxf(wing_tip_chord, 1.0)),
			_material(Palette.DANGER, 0.3, true))
	_add_box("TipRight", Vector3(wing_span * 0.5 + 0.1, -0.17, tip_z), Vector3(0.3, 0.3, maxf(wing_tip_chord, 1.0)),
			_material(Palette.OK, 0.3, true))
	_add_box("Spine", Vector3(0.0, fuselage_radius * 0.75, fuselage_length * 0.18), Vector3(0.5, 0.2, fuselage_length * 0.45), accent)


## Половина крыла: трапеция со стреловидностью, плоская призма.
func _add_wing(side: float, material: Material) -> void:
	var half := wing_span * 0.5
	var root_x := fuselage_radius * 0.8
	var root_front := wing_z - wing_root_chord * 0.5
	var tip_front := root_front + _sweep_offset(half - root_x)
	var outline := PackedVector2Array([
		Vector2(root_x, root_front), Vector2(half, tip_front),
		Vector2(half, tip_front + wing_tip_chord), Vector2(root_x, root_front + wing_root_chord),
	])
	_add_plate("Wing", outline, side, -0.1, 0.14, material)


func _add_tailplane(side: float, material: Material) -> void:
	var half := tail_span * 0.5
	var root_x := fuselage_radius * 0.7
	var outline := PackedVector2Array([
		Vector2(root_x, tail_z - 1.2), Vector2(half, tail_z + 0.2), Vector2(half, tail_z + 1.0), Vector2(root_x, tail_z + 1.0),
	])
	_add_plate("Tailplane", outline, side, -0.05, 0.12, material)


func _sweep_offset(distance: float) -> float:
	return tan(deg_to_rad(wing_sweep_deg)) * distance


## Плоская деталь по контуру в плоскости XZ (x ≥ 0, зеркалится по side), толщиной thickness.
func _add_plate(node_name: String, outline: PackedVector2Array, side: float, y: float, thickness: float, material: Material) -> void:
	var points := PackedVector2Array()
	for point in outline:
		points.append(Vector2(point.x * side, point.y))
	var polygon := CSGPolygon3D.new()
	polygon.name = node_name
	# CSGPolygon3D выдавливает контур XY по оси Z, поэтому кладём его в плоскость XZ поворотом.
	polygon.polygon = points
	polygon.depth = thickness
	polygon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	polygon.position = Vector3(0.0, y + thickness * 0.5, 0.0)
	polygon.material = material
	add_child(polygon)


func _material(color: Color, roughness: float, glow: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.35
	if glow:
		material.emission_enabled = true
		material.emission = color
	return material


func _add_box(node_name: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(node_name, at, mesh, material, Vector3.ZERO)


func _add_capsule(node_name: String, at: Vector3, radius: float, length: float, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	return _add_mesh(node_name, at, mesh, material, Vector3(90.0, 0.0, 0.0))


func _add_mesh(node_name: String, at: Vector3, mesh: Mesh, material: Material, rotation_deg: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation_degrees = rotation_deg
	add_child(instance)
	return instance
