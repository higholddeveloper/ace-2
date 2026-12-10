class_name StatusButtons
extends PanelGauge
## Две квадратные кнопки справа внизу: «СТАТУС» (галочка при норме, треугольник при
## предупреждении, цвет по самому важному) и «НАВ» (следующая контрольная точка).

const STATUS_RECT := Rect2(22.0, 20.0, 134.0, 118.0)
const NAV_RECT := Rect2(174.0, 20.0, 134.0, 118.0)


func _draw_content() -> void:
	_draw_status()
	_draw_nav()


func _draw_status() -> void:
	var level := aircraft.warning_system.highest_level() if aircraft.alive else Palette.Alert.WARNING
	var color := Palette.OK
	var label := "НОРМА"
	if not aircraft.alive:
		label = "ВЫБЫЛ"
		color = Palette.DANGER
	elif level >= Palette.Alert.WARNING:
		label = "ОПАСНО"
		color = Palette.DANGER
	elif level >= Palette.Alert.CAUTION:
		label = "ВНИМАНИЕ"
		color = Palette.CAUTION
	# Красное мигает, чтобы привлечь взгляд.
	var dim := level >= Palette.Alert.WARNING and (Time.get_ticks_msec() / 250) % 2 == 1
	draw_button(STATUS_RECT, Color(color, 0.12 if dim else 0.22), color, 3)
	var icon_at := STATUS_RECT.get_center() + Vector2(0.0, -14.0)
	if color == Palette.OK:
		draw_check_icon(icon_at, 1.4, color)
	else:
		draw_alert_icon(icon_at, 1.2, color)
	text(Vector2(STATUS_RECT.get_center().x, STATUS_RECT.end.y - 14.0), label, HORIZONTAL_ALIGNMENT_CENTER, 17, color)


func _draw_nav() -> void:
	var color := Palette.NAV_BLUE
	draw_button(NAV_RECT, Color(color, 0.18), color, 3)
	draw_antenna_icon(NAV_RECT.get_center() + Vector2(0.0, -26.0), color)
	text(Vector2(NAV_RECT.get_center().x, NAV_RECT.end.y - 34.0), "НАВ", HORIZONTAL_ALIGNMENT_CENTER, 19, color)
	var route := get_tree().get_first_node_in_group(CheckpointRoute.GROUP) as CheckpointRoute
	var detail := ""
	if route != null:
		if route.is_complete():
			detail = "МАРШРУТ ПРОЙДЕН"
		elif route.active() != null:
			var distance := aircraft.global_position.distance_to(route.active().global_position)
			detail = "Т%d/%d  %.1f км" % [route.reached_count() + 1, route.point_count(), distance / 1000.0]
	text(Vector2(NAV_RECT.get_center().x, NAV_RECT.end.y - 12.0), detail, HORIZONTAL_ALIGNMENT_CENTER, 13, Palette.TEXT)
