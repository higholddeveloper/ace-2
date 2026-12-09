class_name ControlInput
extends RefCounted
## Команды управления самолётом. Самолёт принимает только эту структуру, поэтому её одинаково
## заполняют игрок, ИИ, повтор боя или второй игрок.

## Ручка на себя (+1) — нос вверх.
var pitch: float = 0.0
## Ручка вправо (+1) — правый крен.
var roll: float = 0.0
## Правая педаль (+1) — нос вправо.
var yaw: float = 0.0
## Положение РУД: 0 — малый газ, 1 — максимальный форсаж.
var throttle: float = 0.7
## Спуск пушки: true, пока кнопка удерживается.
var fire_gun: bool = false

# Одноразовые команды (нажатия): источник вызывает pulse(), компонент забирает через consume().
# Так команда доходит ровно один раз независимо от порядка обновления узлов.
const FIRE_WEAPON := &"fire_weapon"
const WEAPON_NEXT := &"weapon_next"
const TARGET_NEXT := &"target_next"
const TARGET_CLEAR := &"target_clear"
const RELEASE_FLASH := &"release_flash"
const RADAR_RANGE := &"radar_range"

var _pulses: Dictionary[StringName, bool] = {}


func pulse(command: StringName) -> void:
	_pulses[command] = true


## true, если команда была подана с прошлого вызова; сбрасывает её.
func consume(command: StringName) -> bool:
	if _pulses.get(command, false):
		_pulses[command] = false
		return true
	return false


func reset(throttle_value: float = 0.7) -> void:
	pitch = 0.0
	roll = 0.0
	yaw = 0.0
	throttle = throttle_value
	fire_gun = false
	_pulses.clear()
