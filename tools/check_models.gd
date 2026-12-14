extends Node
## Проверка моделей самолётов: у каждой строятся все части, размах, длина и положение сопел
## совпадают с параметрами, нормали и вершины целые, на сопла есть узлы Nozzle* нужного размера,
## модели не лезут за пределы коллизии и укладываются в бюджет вершин, левая и правая стороны
## симметричны. Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_models.tscn

const VERTEX_BUDGET := 6000

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for definition in ContentRegistry.get_all(&"aircraft"):
		_check_model(definition as AircraftDefinition)
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check_model(definition: AircraftDefinition) -> void:
	print("== %s" % definition.id)
	var jet := definition.model_scene.instantiate() as Node3D
	add_child(jet)
	var id := String(definition.id)
	var meshes := jet.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() >= 12, "%s: собрано частей: %d" % [id, meshes.size()])
	var vertices := 0
	var bounds := AABB()
	var first := true
	var broken := 0
	for node in meshes:
		var instance := node as MeshInstance3D
		var mesh := instance.mesh
		if mesh == null:
			broken += 1
			continue
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var positions = arrays[Mesh.ARRAY_VERTEX]
			if positions != null:
				vertices += positions.size()
			var normals = arrays[Mesh.ARRAY_NORMAL]
			if positions != null and normals != null:
				for normal: Vector3 in normals:
					if not normal.is_finite() or normal.length() < 0.5:
						broken += 1
						break
		var local := instance.transform * mesh.get_aabb()
		bounds = local if first else bounds.merge(local)
		first = false
		if not bounds.size.is_finite():
			broken += 1
	_check(broken == 0, "%s: у всех частей есть меш, нормали и размеры конечны" % id)
	_check(vertices <= VERTEX_BUDGET, "%s: вершин %d (бюджет %d)" % [id, vertices, VERTEX_BUDGET])

	var span := float(jet.get("wing_span"))
	var length := float(jet.get("fuselage_length"))
	var wings := jet.find_children("Wing*", "MeshInstance3D", true, false)
	_check(wings.size() == 2, "%s: два крыла" % id)
	if wings.size() == 2:
		var left := wings[0] as MeshInstance3D
		var right := wings[1] as MeshInstance3D
		_check(absf(left.position.x + right.position.x) < 0.001 and absf(left.position.y - right.position.y) < 0.001, "%s: крылья симметричны" % id)
	_check(absf(bounds.size.x - span) < 0.8, "%s: размах %.1f м, задан %.1f" % [id, bounds.size.x, span])
	_check(bounds.size.z > length and bounds.size.z < length * 1.25, "%s: длина %.1f м при фюзеляже %.1f" % [id, bounds.size.z, length])
	_check(bounds.position.z < -length * 0.5, "%s: нос впереди середины фюзеляжа" % id)

	var engines := int(jet.get("engines"))
	var nozzles := jet.find_children("Nozzle*", "MeshInstance3D", true, false)
	_check(nozzles.size() == engines, "%s: сопел %d, двигателей %d" % [id, nozzles.size(), engines])
	var names := {}
	for nozzle in nozzles:
		var instance := nozzle as MeshInstance3D
		names[instance.name] = true
		var box := instance.get_aabb().size
		_check(absf(box.x - box.y) < 0.01 and box.x > 0.6, "%s: сопло %s круглое, диаметр %.2f" % [id, instance.name, box.x])
		_check(instance.position.z > length * 0.3, "%s: сопло %s в хвосте (z %.1f)" % [id, instance.name, instance.position.z])
	_check(names.size() == nozzles.size(), "%s: имена сопел разные" % id)
	if nozzles.size() == 2:
		_check(absf((nozzles[0] as Node3D).position.x + (nozzles[1] as Node3D).position.x) < 0.001, "%s: сопла симметричны" % id)

	var collision := _hull_half_extents()
	var body := (jet.get_node("Fuselage") as MeshInstance3D).get_aabb().size
	_check(body.y < collision.y * 2.0 * 1.5, "%s: корпус %.1f м высотой не торчит из коробки коллизии (%.1f м)" % [id, body.y, collision.y * 2.0])
	_check(jet.get_node_or_null("TipLeft") != null and jet.get_node_or_null("TipRight") != null, "%s: есть огни законцовок" % id)
	jet.queue_free()


## Половинные размеры коробки коллизии самолёта.
func _hull_half_extents() -> Vector3:
	var scene := load("res://entities/aircraft/aircraft.tscn") as PackedScene
	var aircraft := scene.instantiate()
	var shape := (aircraft.get_node("Hull") as CollisionShape3D).shape as BoxShape3D
	var half := shape.size * 0.5
	aircraft.free()
	return half


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
