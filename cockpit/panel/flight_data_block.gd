class_name FlightDataBlock
extends PanelGauge
## Цифровой блок: скорость (км/ч) и высота (м) крупно, ниже полоски топлива и прочности.


func _draw_content() -> void:
	var inner := inner_rect()
	var model := aircraft.flight_model
	var left := inner.position.x + 18.0
	var number_right := inner.end.x - 82.0
	var unit_x := inner.end.x - 74.0
	var color := Palette.TURQUOISE_BRIGHT

	var speed_y := inner.position.y + 58.0
	text(Vector2(number_right, speed_y), "%d" % roundi(Units.ms_to_kmh(model.airspeed)), HORIZONTAL_ALIGNMENT_RIGHT, 46, color)
	text(Vector2(unit_x, speed_y), "км/ч", HORIZONTAL_ALIGNMENT_LEFT, 22, Color.WHITE)
	text(Vector2(left, speed_y - 4.0), "M %.2f" % model.mach, HORIZONTAL_ALIGNMENT_LEFT, 16, Palette.TEXT_DIM)
	_separator(inner, inner.position.y + 76.0)

	var altitude_y := inner.position.y + 132.0
	text(Vector2(number_right, altitude_y), "%d" % roundi(model.altitude), HORIZONTAL_ALIGNMENT_RIGHT, 46, color)
	text(Vector2(unit_x, altitude_y), "м", HORIZONTAL_ALIGNMENT_LEFT, 22, Color.WHITE)
	text(Vector2(left, altitude_y - 4.0), "G %.1f" % model.load_factor, HORIZONTAL_ALIGNMENT_LEFT, 16, Palette.TEXT_DIM)
	_separator(inner, inner.position.y + 150.0)

	var bar_x := inner.position.x + 76.0
	var bar_width := inner.size.x - 76.0 - 92.0
	var fuel := aircraft.propulsion.fuel_fraction()
	var fuel_y := inner.position.y + 196.0
	var fuel_color := Palette.stock_color(fuel, Palette.OK, 0.25)
	draw_fuel_icon(Vector2(inner.position.x + 36.0, fuel_y), Color.WHITE)
	bar(Rect2(bar_x, fuel_y - 15.0, bar_width, 30.0), fuel, fuel_color)
	text(Vector2(inner.end.x - 16.0, fuel_y + 9.0), "%d%%" % roundi(fuel * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 24, Color.WHITE)

	var health := aircraft.damage_model.fraction()
	var health_y := inner.position.y + 252.0
	draw_gear_icon(Vector2(inner.position.x + 36.0, health_y), Color.WHITE)
	segmented_bar(Rect2(bar_x, health_y - 15.0, bar_width, 30.0), health, 6, 4)
	text(Vector2(inner.end.x - 16.0, health_y + 9.0), "%d%%" % roundi(health * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 24, Color.WHITE)


func _separator(inner: Rect2, y: float) -> void:
	draw_line(Vector2(inner.position.x + 12.0, y), Vector2(inner.end.x - 12.0, y), Color(Palette.TEXT_DIM, 0.6), 1.5)
