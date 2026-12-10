class_name AircraftCard
extends PanelGauge
## Карточка самолёта в левой колонке: контур вида сверху, точки подвески (заполненные —
## бирюзовые, выбранный снаряд — зелёный, пустые — серые) и подпись «самолёт / режим РЛС».

const PIXELS_PER_METER := 18.0

const FUSELAGE: Array[Vector2] = [Vector2(0, -78), Vector2(9, -56), Vector2(11, 42), Vector2(7, 64),
		Vector2(-7, 64), Vector2(-11, 42), Vector2(-9, -56)]
const WINGS: Array[Vector2] = [Vector2(11, -6), Vector2(96, 12), Vector2(96, 26), Vector2(11, 28),
		Vector2(-11, 28), Vector2(-96, 26), Vector2(-96, 12), Vector2(-11, -6)]
const TAIL: Array[Vector2] = [Vector2(7, 44), Vector2(36, 56), Vector2(36, 64), Vector2(7, 62),
		Vector2(-7, 62), Vector2(-36, 64), Vector2(-36, 56), Vector2(-7, 44)]


func _init() -> void:
	style = Style.CARD


func _draw_content() -> void:
	var inner := inner_rect()
	var center := Vector2(inner.get_center().x, inner.position.y + 112.0)
	var line_color := Palette.TURQUOISE_BRIGHT

	for shape: Array[Vector2] in [WINGS, TAIL, FUSELAGE]:
		var points := PackedVector2Array()
		for point in shape:
			points.append(center + point)
		draw_colored_polygon(points, Palette.SCREEN)
		points.append(points[0])
		draw_polyline(points, line_color, 2.0, true)
	draw_arc(center + Vector2(0.0, -46.0), 6.0, 0.0, TAU, 16, line_color, 2.0, true)

	# Выноски по бокам, как на эскизе: декоративные линии от крыльев.
	var callout := Color(line_color, 0.7)
	for side: float in [-1.0, 1.0]:
		for y: float in [-60.0, -51.0, 46.0, 55.0]:
			var length := 22.0 if absf(y) > 52.0 else 30.0
			draw_line(center + Vector2(side * 88.0, y), center + Vector2(side * (88.0 + length), y), callout, 1.5)
		draw_line(center + Vector2(side * 58.0, 4.0), center + Vector2(side * 86.0, -48.0), callout, 1.5)
		draw_line(center + Vector2(side * 30.0, 50.0), center + Vector2(side * 86.0, 44.0), callout, 1.5)

	var weapons := aircraft.weapon_system
	var selected := weapons.selected_projectile()
	var hardpoints := aircraft.definition.hardpoints
	for index in hardpoints.size():
		var position := center + Vector2(hardpoints[index].position.x * PIXELS_PER_METER, 14.0 + hardpoints[index].position.z * 8.0)
		var weapon: WeaponDefinition = weapons.stores[index] if index < weapons.stores.size() else null
		var color := Palette.PANEL_BORDER
		if weapon != null:
			color = Palette.OK if weapon == selected else line_color
		var rect := Rect2(position - Vector2(4.0, 11.0), Vector2(8.0, 22.0))
		draw_rect(rect, color if weapon != null else Palette.SCREEN)
		draw_rect(rect, color, false, 1.5)

	var radar_text := " / РЛС %s" % aircraft.radar.mode_name() if aircraft.radar != null else ""
	text(Vector2(inner.get_center().x, inner.end.y - 14.0), aircraft.definition.display_name.to_upper() + radar_text,
			HORIZONTAL_ALIGNMENT_CENTER, 17, line_color)
