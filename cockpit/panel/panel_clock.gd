class_name PanelClock
extends PanelGauge
## Таймер полёта в верхней полосе, мм:сс. Обнуляется при каждом новом вылете (самолёт
## снова в строю после выбывания). В задании показывает оставшееся время: жёлтым
## с 30 секунд, красным с 10.

var _elapsed: float = 0.0
var _was_alive: bool = true


func _init() -> void:
	style = Style.NONE


func _process(delta: float) -> void:
	if aircraft != null:
		if aircraft.alive and not _was_alive:
			_elapsed = 0.0
		_was_alive = aircraft.alive
		if aircraft.alive:
			_elapsed += delta
	super._process(delta)


func _draw_content() -> void:
	var seconds := int(_elapsed)
	var color := Color.WHITE
	var runner := get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner
	if runner != null and runner.definition != null:
		seconds = ceili(runner.time_left())
		if seconds <= 10:
			color = Palette.DANGER
		elif seconds <= 30:
			color = Palette.CAUTION
	text(Vector2(size.x - 8.0, size.y * 0.5 + 15.0), "%02d:%02d" % [seconds / 60, seconds % 60],
			HORIZONTAL_ALIGNMENT_RIGHT, 42, color)
