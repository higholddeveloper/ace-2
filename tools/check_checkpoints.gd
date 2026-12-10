extends Node
## Проверка контрольных точек без графики: порядок прохождения, пролёт не по порядку,
## завершение маршрута, перезапуск, сигналы. Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_checkpoints.tscn

const A := Vector3(0.0, 2000.0, -3000.0)
const B := Vector3(1800.0, 2000.0, -6000.0)
const C := Vector3(0.0, 1800.0, -9000.0)
const RADIUS := 300.0

var _failures: int = 0
var _bus_events: Array[StringName] = []
var _progress_events: int = 0
var _completed_events: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var player := Node3D.new()
	add_child(player)
	player.global_position = Vector3(0.0, 2000.0, 0.0)
	var route := CheckpointRoute.new()
	add_child(route)
	route.add_point(A, RADIUS)
	route.add_point(B, RADIUS)
	route.add_point(C, RADIUS)
	route.progressed.connect(func(_count: int, _total: int) -> void: _progress_events += 1)
	route.completed.connect(func() -> void: _completed_events += 1)
	EventBus.checkpoint_reached.connect(func(id: StringName, _by: Node3D) -> void: _bus_events.append(id))
	route.start(player)
	await _frames(3)

	print("== Старт маршрута")
	_check(route.point_count() == 3, "в маршруте три точки")
	_check(route.active() == route.points[0], "активна первая точка")
	_check(route.points[1].state == Checkpoint.State.WAITING, "вторая точка ждёт")
	_check(route.reached_count() == 0, "пройдено 0")

	print("\n== Вне радиуса и не по порядку")
	player.global_position = A + Vector3(RADIUS + 50.0, 0.0, 0.0)
	await _frames(3)
	_check(route.reached_count() == 0, "рядом, но вне радиуса: не засчитана")
	player.global_position = B
	await _frames(3)
	_check(route.reached_count() == 0, "пролёт второй точки раньше первой не засчитан")
	_check(route.points[1].state == Checkpoint.State.WAITING, "вторая точка осталась в ожидании")

	print("\n== Прохождение по порядку")
	player.global_position = A + Vector3(RADIUS - 50.0, 0.0, 0.0)
	await _frames(3)
	_check(route.reached_count() == 1, "первая точка засчитана")
	_check(route.points[0].state == Checkpoint.State.DONE, "первая точка в состоянии DONE")
	_check(route.active() == route.points[1], "активной стала вторая")
	player.global_position = B
	await _frames(3)
	_check(route.reached_count() == 2 and route.active() == route.points[2], "вторая засчитана, активна третья")
	_check(not route.is_complete(), "маршрут ещё не пройден")
	player.global_position = C
	await _frames(3)
	_check(route.is_complete(), "маршрут пройден")
	_check(route.active() == null, "активных точек нет")
	_check(_completed_events == 1, "сигнал completed пришёл один раз")
	_check(_progress_events == 3, "сигнал progressed пришёл по разу на точку (%d)" % _progress_events)
	_check(_bus_events.size() == 3 and _bus_events[0] == &"checkpoint_1" and _bus_events[1] == &"checkpoint_2" \
			and _bus_events[2] == &"checkpoint_3", "EventBus.checkpoint_reached пришёл по порядку (%d)" % _bus_events.size())

	print("\n== Перезапуск")
	player.global_position = Vector3(0.0, 2000.0, 0.0)
	route.restart()
	await _frames(3)
	_check(route.reached_count() == 0 and not route.is_complete(), "после restart пройдено 0")
	_check(route.active() == route.points[0], "снова активна первая точка")
	_check(_completed_events == 1, "completed повторно не пришёл")

	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
