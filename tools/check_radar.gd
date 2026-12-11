extends Node
## Проверка радара без графики. Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_radar.tscn

const START := Vector3(0.0, 2000.0, 0.0)

var _aircraft: Aircraft
var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	add_child(TargetRegistry.new())
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	add_child(_aircraft)
	await _frames(3)
	_aircraft.launch(Transform3D(Basis.IDENTITY, START), 200.0, 0.7)
	await _frames(3)

	var radar := _aircraft.radar
	_check(radar != null, "у striker_s1 есть радар")
	print("\n== Дальность обнаружения по размеру цели: 5 м² → %d км, 1 м² → %d км" % [
			radar.definition.detection_range(5.0) / 1000.0, radar.definition.detection_range(1.0) / 1000.0])
	_check(radar.definition.detection_range(1.0) < radar.definition.detection_range(5.0), "малая цель видна ближе")

	print("\n== Цель за пределами видимости (25 км прямо по курсу)")
	var ahead := _drone(Vector3(0.0, 2000.0, -25000.0))
	var behind := _drone(Vector3(0.0, 2000.0, 8000.0))
	var far := _drone(Vector3(0.0, 2000.0, -130000.0))
	var side := _drone(Vector3(30000.0, 2000.0, -5000.0))
	await _seconds(radar.definition.scan_period * 1.5)
	_check(radar.contact_for(ahead) != null, "цель впереди обнаружена")
	_check(radar.contact_for(behind) == null, "цель позади (вне сектора) не обнаружена")
	_check(radar.contact_for(far) == null, "цель дальше дальности радара не обнаружена")
	_check(radar.contact_for(side) == null, "цель сбоку (вне сектора) не обнаружена")

	print("\n== Контакт пропадает, когда цель исчезла из сектора")
	ahead.body.global_position = Vector3(0.0, 2000.0, 20000.0)
	await _seconds(radar.definition.contact_memory + radar.definition.scan_period)
	_check(radar.contact_for(ahead) == null, "контакт без обновлений удалён")

	print("\n== Рельеф закрывает цель")
	ahead.body.global_position = Vector3(0.0, 2000.0, -25000.0)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20000.0, 20000.0, 200.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 2000.0, -12000.0)
	add_child(wall)
	await _seconds(radar.definition.scan_period * 2.0 + radar.definition.contact_memory)
	_check(radar.contact_for(ahead) == null, "цель за стеной не видна")
	wall.queue_free()
	await _seconds(radar.definition.scan_period * 1.5)
	_check(radar.contact_for(ahead) != null, "после удаления стены цель снова видна")

	print("\n== Масштаб радара по команде")
	var before := radar.range_scale_m()
	_aircraft.control_input.pulse(ControlInput.RADAR_RANGE)
	await _frames(2)
	_check(radar.range_scale_m() != before, "масштаб сменился: %d → %d км" % [before / 1000.0, radar.range_scale_m() / 1000.0])

	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _drone(position: Vector3) -> Trackable:
	var body := Node3D.new()
	add_child(body)
	body.global_position = position
	var trackable := Trackable.new()
	trackable.side = &"enemy"
	body.add_child(trackable)
	return trackable


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(duration: float) -> void:
	await _frames(int(ceil(duration * Engine.physics_ticks_per_second)))
