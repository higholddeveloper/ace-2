class_name ThrottleGauge
extends PanelGauge
## Ползунок тяги: ручка стоит на положении РУД, бирюзовая заливка в прорези — фактический
## режим двигателя (он догоняет РУД с задержкой). Деления выше порога форсажа жёлтые.

const TICKS := 8


func _draw_content() -> void:
	var inner := inner_rect()
	var throttle := aircraft.control_input.throttle
	var propulsion := aircraft.propulsion
	var threshold := propulsion.params.afterburner_threshold

	var slot := Rect2(Vector2(inner.position.x + inner.size.x * 0.40 - 15.0, inner.position.y + 26.0),
			Vector2(30.0, inner.size.y - 52.0))
	draw_button(slot.grow(4.0), Palette.METAL_DARK, Palette.METAL_LIGHT, 2)
	draw_rect(slot, Color.BLACK)
	var power_height := slot.size.y * propulsion.power
	draw_rect(Rect2(slot.position + Vector2(8.0, slot.size.y - power_height), Vector2(slot.size.x - 16.0, power_height)),
			Color(Palette.CAUTION if propulsion.afterburner_active else Palette.TURQUOISE, 0.6))

	# Шкала справа от прорези.
	var scale_x := slot.end.x + 22.0
	draw_line(Vector2(scale_x, slot.position.y), Vector2(scale_x, slot.end.y), Color.WHITE, 2.0)
	for index in TICKS + 1:
		var level := float(index) / TICKS
		var y := slot.end.y - slot.size.y * level
		var tick_color := Palette.CAUTION if level > threshold + 0.001 else Color.WHITE
		draw_line(Vector2(scale_x, y), Vector2(scale_x + (24.0 if index % 2 == 0 else 14.0), y), tick_color, 2.0)

	# Ручка.
	var handle_y := slot.end.y - slot.size.y * throttle
	var handle := Rect2(Vector2(slot.get_center().x - 30.0, handle_y - 13.0), Vector2(60.0, 26.0))
	draw_button(handle, Palette.METAL_LIGHT, Palette.METAL_DARK, 2)
	draw_line(Vector2(handle.position.x + 6.0, handle_y), Vector2(handle.end.x - 6.0, handle_y),
			Palette.CAUTION if propulsion.afterburner_active else Palette.SCREEN, 3.0)

	var value_color := Palette.CAUTION if propulsion.afterburner_active else Palette.TEXT
	text(Vector2(inner.end.x - 12.0, inner.end.y - 12.0), "%d%%" % roundi(throttle * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 18, value_color)
	if propulsion.afterburner_active:
		text(Vector2(inner.end.x - 12.0, inner.position.y + 22.0), "ФОРСАЖ", HORIZONTAL_ALIGNMENT_RIGHT, 15, Palette.CAUTION)
