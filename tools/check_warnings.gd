extends Node
## Проверка системы предупреждений без графики: малая высота, пикирование на землю, сваливание.
## Запускается как сцена, чтобы были доступны автозагрузки. Из папки проекта:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_warnings.tscn
## Код выхода: 0 — всё в порядке, 1 — есть проваленные проверки.

var _aircraft: Aircraft
var _raised: Array[StringName] = []
var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	add_child(TestTerrain.new())
	add_child(TargetRegistry.new())
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = load("res://data/aircraft/striker_s1.tres") as AircraftDefinition
	add_child(_aircraft)
	EventBus.warning_raised.connect(_on_warning_raised)
	EventBus.warning_cleared.connect(func(id: StringName) -> void: print("    - ", id))

	var low := await _scenario("Ровный полёт на 250 м над землёй, 160 м/с", Transform3D(Basis.IDENTITY, Vector3(0, 250, 0)), 160.0, 1.0, 6.0, 0.0)
	var dive := await _scenario("Пикирование 30° с 900 м, 220 м/с", Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-30.0)), Vector3(0, 900, 0)), 220.0, 1.0, 5.0, 0.0)
	var stall := await _scenario("Малая скорость 75 м/с на высоте, ручка на себя", Transform3D(Basis.IDENTITY, Vector3(0, 4000, 0)), 75.0, 0.0, 3.0, 1.0)

	print("\n== Проверки")
	_check(low.has(&"low_altitude"), "ровный полёт на 250 м: «малая высота»")
	_check(dive.has(&"pull_up"), "пикирование на землю: «выводи»")
	_check(stall.has(&"stall"), "малая скорость с ручкой на себя: «сваливание»")

	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _on_warning_raised(id: StringName, level: int) -> void:
	_raised.append(id)
	print("    + ", id, " уровень ", level)


## Возвращает список предупреждений, выданных за время сценария.
func _scenario(title: String, spawn: Transform3D, speed: float, throttle: float, seconds: float, pitch: float) -> Array:
	print("\n== ", title)
	_raised.clear()
	_aircraft.launch(spawn, speed, throttle)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_aircraft.control_input.pitch = pitch
	var elapsed := 0.0
	while elapsed < seconds and _aircraft.alive:
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
	print("  радиовысота %.0f м, vy %.0f м/с, жив: %s, активные: %s" % [
			_aircraft.warning_system.radar_altitude, _aircraft.linear_velocity.y, _aircraft.alive,
			_aircraft.warning_system.active])
	return _raised.duplicate()


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
