extends Node3D
## Временная модель истребителя из примитивов (нос — −Z). Заменяется настоящей моделью
## из assets/ без правки кода: достаточно указать другую model_scene в AircraftDefinition.


func _ready() -> void:
	var hull := _material(Palette.GRAPHITE_LIGHT.lightened(0.15), 0.4)
	var accent := _material(Palette.TURQUOISE, 0.3)
	accent.emission_enabled = true
	accent.emission = Palette.TURQUOISE
	accent.emission_energy_multiplier = 0.6

	_add_capsule("Fuselage", Vector3(0, 0, 0), 0.85, 13.5, hull)
	_add_capsule("Nose", Vector3(0, 0, -6.6), 0.45, 3.0, hull)
	_add_box("Wings", Vector3(0, -0.1, 1.2), Vector3(9.4, 0.14, 3.6), hull)
	_add_box("Tailplanes", Vector3(0, -0.05, 5.6), Vector3(5.6, 0.12, 1.8), hull)
	_add_box("Fin", Vector3(0, 1.7, 5.0), Vector3(0.14, 2.6, 2.6), hull)
	_add_box("Intake", Vector3(0, -0.85, -2.6), Vector3(1.3, 0.8, 2.2), hull)
	_add_box("Canopy", Vector3(0, 0.75, -3.0), Vector3(0.8, 0.5, 2.6), _material(Palette.BG_DEEP, 0.1))
	# Цветные законцовки помогают читать крен и курс в погоне.
	_add_box("TipLeft", Vector3(-4.75, -0.1, 1.9), Vector3(0.3, 0.2, 1.4), _material(Palette.DANGER, 0.3, true))
	_add_box("TipRight", Vector3(4.75, -0.1, 1.9), Vector3(0.3, 0.2, 1.4), _material(Palette.OK, 0.3, true))
	_add_box("Spine", Vector3(0, 0.62, 2.4), Vector3(0.5, 0.2, 6.0), accent)


func _material(color: Color, roughness: float, glow: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.35
	if glow:
		material.emission_enabled = true
		material.emission = color
	return material


func _add_box(node_name: String, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(node_name, at, mesh, material, Vector3.ZERO)


func _add_capsule(node_name: String, at: Vector3, radius: float, length: float, material: Material) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	_add_mesh(node_name, at, mesh, material, Vector3(90.0, 0.0, 0.0))


func _add_mesh(node_name: String, at: Vector3, mesh: Mesh, material: Material, rotation_deg: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation_degrees = rotation_deg
	add_child(instance)
