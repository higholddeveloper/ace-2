class_name CompassRose
extends PanelGauge
## Компас: картушка поворачивается вслед за курсом, указатель неподвижен и смотрит вверх.
## Внизу — курс цифрами.

const LETTERS: Dictionary[int, String] = {0: "С", 90: "В", 180: "Ю", 270: "З"}


func _draw_content() -> void:
	var inner := inner_rect()
	var center := inner.get_center()
	var radius := minf(inner.size.x, inner.size.y) * 0.44
	var forward := -aircraft.global_transform.basis.z
	var heading := fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)

	draw_arc(center, radius, 0.0, TAU, 72, Palette.TURQUOISE, 2.5, true)
	for degrees in range(0, 360, 5):
		var direction := _direction(float(degrees) - heading)
		var length := 12.0 if degrees % 30 == 0 else (8.0 if degrees % 10 == 0 else 4.0)
		draw_line(center + direction * (radius - 3.0), center + direction * (radius - 3.0 - length),
				Palette.TURQUOISE_BRIGHT, 2.0 if degrees % 10 == 0 else 1.5, true)
	for degrees: int in LETTERS:
		var at := center + _direction(float(degrees) - heading) * (radius - 30.0)
		text(at + Vector2(0.0, 9.0), LETTERS[degrees], HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)

	# Неподвижный указатель курса.
	draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -radius * 0.5), center + Vector2(13.0, -radius * 0.18),
			center + Vector2(0.0, -radius * 0.26), center + Vector2(-13.0, -radius * 0.18)]), Palette.TURQUOISE_BRIGHT)

	var box := Rect2(center + Vector2(-40.0, radius * 0.12), Vector2(80.0, 38.0))
	draw_button(box, Palette.SCREEN, Color.WHITE, 2)
	text(box.get_center() + Vector2(0.0, 10.0), "%03d" % posmod(roundi(heading), 360), HORIZONTAL_ALIGNMENT_CENTER, 26, Color.WHITE)


## Направление на экране для угла от «вверх» по часовой стрелке, градусы.
static func _direction(degrees: float) -> Vector2:
	var angle := deg_to_rad(degrees)
	return Vector2(sin(angle), -cos(angle))
