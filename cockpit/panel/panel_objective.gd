class_name PanelObjective
extends PanelGauge
## Цель задания во второй строке верхней полосы: название и счёт мишеней.
## Вне задания пусто.


func _init() -> void:
	style = Style.NONE


func _draw_content() -> void:
	var runner := get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner
	if runner == null or runner.definition == null:
		return
	var title := runner.definition.display_name.to_upper()
	text(Vector2(4.0, size.y - 8.0), title, HORIZONTAL_ALIGNMENT_LEFT, 20, Palette.TURQUOISE)
	var color := Palette.OK if runner.state == MissionRunner.State.SUCCESS else Palette.TURQUOISE_BRIGHT
	text(Vector2(text_width(title, 20) + 36.0, size.y - 8.0), runner.objective_text(), HORIZONTAL_ALIGNMENT_LEFT, 22, color)
