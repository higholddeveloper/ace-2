extends Node
## Состояние текущего вылета: режим, самолёт, подвеска, миссия и итоги.
## Экраны ангара, вооружения и брифинга записывают сюда выбор игрока,
## боевая сцена читает его, а экран итогов — заполненные results.

var mode_id: StringName = &""
var aircraft_id: StringName = &""
## Точка подвески → id оружия.
var loadout: Dictionary[StringName, StringName] = {}
var mission_id: StringName = &""
var results: Dictionary = {}


func reset() -> void:
	mode_id = &""
	aircraft_id = &""
	loadout.clear()
	mission_id = &""
	results.clear()


func is_ready_for_mission() -> bool:
	return not aircraft_id.is_empty() and not mission_id.is_empty()
