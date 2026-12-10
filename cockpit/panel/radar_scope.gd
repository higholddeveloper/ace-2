class_name RadarScope
extends PanelGauge
## Круглый экран «НАВ / РЛС»: вид сверху, курс вверх, самолёт в центре. Кольца делят масштаб
## радара на трети. Показывает сектор и луч радара, контакты, выбранную цель и контрольные
## точки маршрута (активная — зелёная метка, за краем прижимается к кольцу).

const CONTACT_COLOR := Palette.NAV_BLUE


func _draw_content() -> void:
	var inner := inner_rect()
	var radius := inner.size.y * 0.44
	var center := Vector2(inner.position.x + inner.size.x * 0.56, inner.get_center().y)
	var radar := aircraft.radar
	var range_m := radar.range_scale_m() if radar != null else 20000.0

	for ring in range(1, 4):
		var ring_color := Color(Palette.TURQUOISE, 0.85 if ring == 3 else 0.35)
		draw_arc(center, radius * ring / 3.0, 0.0, TAU, 64, ring_color, 2.0 if ring == 3 else 1.5, true)
	draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), Color(Palette.TURQUOISE, 0.35), 1.5)
	draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), Color(Palette.TURQUOISE, 0.35), 1.5)

	var weapons := aircraft.weapon_system
	if radar != null:
		var half_sector := deg_to_rad(radar.definition.azimuth_deg)
		for side: float in [-1.0, 1.0]:
			draw_line(center, center + _direction(half_sector * side) * radius, Color(Palette.TURQUOISE, 0.25), 1.5)
		draw_line(center, center + _direction(radar.beam_azimuth) * radius, Color(Palette.TURQUOISE_BRIGHT, 0.85), 2.0, true)

		var to_local := aircraft.global_transform.affine_inverse()
		for contact in radar.contacts:
			var local := to_local * contact.estimated_position(radar.time)
			var flat := Vector2(local.x, local.z)
			if flat.length() > range_m:
				continue
			var at := center + flat / range_m * radius
			if contact.target == weapons.designated:
				draw_pin(at, Palette.OK if weapons.locked else Palette.CAUTION)
			else:
				var fade := 1.0 - clampf(contact.age(radar.time) / radar.definition.contact_memory, 0.0, 1.0)
				draw_circle(at, 6.0, Color(CONTACT_COLOR, 0.3 + 0.7 * fade))
	_draw_route(center, radius, range_m)

	# Самолёт в центре, нос вверх.
	draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -22.0), center + Vector2(14.0, 14.0),
			center + Vector2(0.0, 6.0), center + Vector2(-14.0, 14.0)]), Palette.TURQUOISE_BRIGHT)

	var label_x := inner.position.x + 16.0
	text(Vector2(label_x, inner.end.y - 44.0), "НАВ / РЛС", HORIZONTAL_ALIGNMENT_LEFT, 17, Palette.TEXT)
	var scale_text := "%d КМ" % roundi(range_m / 1000.0) if radar != null else "РЛС НЕТ"
	text(Vector2(label_x, inner.end.y - 14.0), scale_text, HORIZONTAL_ALIGNMENT_LEFT, 24, Color.WHITE)


func _draw_route(center: Vector2, radius: float, range_m: float) -> void:
	var route := get_tree().get_first_node_in_group(CheckpointRoute.GROUP) as CheckpointRoute
	if route == null:
		return
	var to_local := aircraft.global_transform.affine_inverse()
	for point in route.points:
		var local := to_local * point.global_position
		var flat := Vector2(local.x, local.z) / range_m * radius
		if point.state == Checkpoint.State.ACTIVE:
			if flat.length() > radius:
				flat = flat.normalized() * radius
			draw_pin(center + flat, Palette.OK)
		elif flat.length() <= radius:
			var done := point.state == Checkpoint.State.DONE
			draw_arc(center + flat, 5.0, 0.0, TAU, 16, Color(Palette.OK, 0.35) if done else Color(Palette.OK, 0.8), 2.0, true)


## Направление на экране для азимута относительно носа (0 — вверх, вправо положительный).
static func _direction(azimuth: float) -> Vector2:
	return Vector2(sin(azimuth), -cos(azimuth))
