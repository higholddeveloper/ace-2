class_name MfdWarnings
extends MfdPage
## Список активных предупреждений: самые важные сверху, цвет по уровню.
## Выводится на маленький экран-табло на приборной доске и не входит в переключаемые страницы.


func _init() -> void:
	title = "ТАБЛО"


func _draw() -> void:
	if aircraft == null or aircraft.warning_system == null:
		return
	var warnings := aircraft.warning_system
	var ids := warnings.sorted_active()
	if ids.is_empty():
		_text(Vector2(256.0, 270.0), "НОРМА", HORIZONTAL_ALIGNMENT_CENTER, Palette.OK, 36)
		return
	var flash_on := (Time.get_ticks_msec() / 300) % 2 == 0
	for index in mini(ids.size(), 8):
		var level := warnings.active[ids[index]]
		var color := Palette.alert_color(level as Palette.Alert)
		var row := Rect2(Vector2(24.0, 70.0 + index * 52.0), Vector2(464.0, 44.0))
		var lit := level < Palette.Alert.WARNING or flash_on
		draw_rect(row, Color(color, 0.35 if lit else 0.08))
		draw_rect(row, color, false, 2.0)
		_text(row.position + Vector2(row.size.x * 0.5, 31.0), warnings.text_for(ids[index]), HORIZONTAL_ALIGNMENT_CENTER, color, 26)
