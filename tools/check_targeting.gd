extends Node
## Проверка выбора цели без графики: ближайший маркер радара в конусе перед самолётом.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_targeting.tscn

const START := Vector3(0.0, 2000.0, 0.0)

var _aircraft: Aircraft
var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_check_cone_function()
	await _check_in_flight()
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Чистая функция: порядок, конус, дальность, цели позади.
func _check_cone_function() -> void:
	print("\n== targets_in_cone на синтетических маркерах")
	var near := Trackable.new()
	var far := Trackable.new()
	var side := Trackable.new()
	var behind := Trackable.new()
	var distant := Trackable.new()
	var markers := {
		far: START + Vector3(0.0, 0.0, -12000.0),
		near: START + Vector3(200.0, 0.0, -6000.0),
		side: START + Vector3(5200.0, 0.0, -3000.0),
		behind: START + Vector3(0.0, 0.0, 4000.0),
		distant: START + Vector3(0.0, 0.0, -40000.0),
	}
	var found := WeaponSystem.targets_in_cone(markers, START, Vector3.FORWARD, 25.0, 15000.0)
	_check(found.size() == 2, "в конусе две цели из пяти (найдено %d)" % found.size())
	_check(found.size() == 2 and found[0] == near and found[1] == far, "ближняя идёт первой")
	_check(not found.has(side), "цель сбоку (60° от носа) не попала")
	_check(not found.has(behind), "цель позади не попала")
	_check(not found.has(distant), "цель дальше предельной дальности не попала")
	_check(WeaponSystem.targets_in_cone({}, START, Vector3.FORWARD, 25.0, 15000.0).is_empty(), "пустой набор маркеров даёт пустой результат")
	for node in [near, far, side, behind, distant]:
		node.free()


## Выбор на борту: цели видны только через радар, повторное нажатие листает конус.
func _check_in_flight() -> void:
	print("\n== Выбор цели на борту по контактам радара")
	add_child(TargetRegistry.new())
	_aircraft = (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	_aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	add_child(_aircraft)
	await _frames(3)
	_aircraft.launch(Transform3D(Basis.IDENTITY, START), 200.0, 0.7)
	await _frames(3)

	var near := _drone(START + Vector3(0.0, 0.0, -6000.0))
	var far := _drone(START + Vector3(500.0, 0.0, -12000.0))
	var side := _drone(START + Vector3(5200.0, 0.0, -3000.0))
	var radar := _aircraft.radar
	await _seconds(radar.definition.scan_period * 2.0)
	_check(radar.contact_for(near) != null and radar.contact_for(far) != null, "радар видит обе цели в конусе")

	var weapons := _aircraft.weapon_system
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == near, "первое нажатие: ближняя цель в конусе")
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == far, "второе нажатие: следующая по удалённости")
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == near, "третье нажатие: возврат к ближней")
	_check(weapons.designated != side, "цель сбоку никогда не выбирается")
	_aircraft.control_input.pulse(ControlInput.TARGET_CLEAR)
	await _frames(2)
	_check(weapons.designated == null, "сброс снимает выбор")

	# Выбранная цель выбывает из игры, и в тот же кадр нажат Tab: выбор переходит к следующей
	# цели без обращения к освобождённому объекту (раньше это давало ошибку движка).
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == near, "снова выбрана ближняя цель")
	near.body.free()
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == far, "выбранная цель выбыла, Tab сразу берёт следующую")
	far.body.free()
	await _frames(2)
	_check(weapons.designated == null and not weapons.locked, "выбранная цель выбыла без нажатий: выбор и захват сняты")

	await _seconds(radar.definition.contact_memory + radar.definition.scan_period)
	_aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await _frames(2)
	_check(weapons.designated == null, "в конусе нет маркеров: цель не выбрана")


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
