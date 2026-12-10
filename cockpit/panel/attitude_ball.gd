class_name AttitudeBall
extends PanelGauge
## Круглый авиагоризонт: небо и земля поворачиваются на крен и сдвигаются на тангаж,
## силуэт самолёта неподвижен. Небо и землю обрезает круг, поэтому маска не нужна.

const DEGREES_IN_RADIUS := 40.0  ## сколько градусов тангажа помещается от центра до края


func _draw_content() -> void:
	var inner := inner_rect()
	var center := inner.get_center()
	var radius := minf(inner.size.x, inner.size.y) * 0.44
	var basis := aircraft.global_transform.basis
	var forward := -basis.z
	var pitch := rad_to_deg(asin(clampf(forward.y, -1.0, 1.0)))
	var roll := rad_to_deg(atan2(-basis.x.y, basis.y.y))
	var pixels_per_degree := radius / DEGREES_IN_RADIUS

	# Круг в собственной системе координат: поворот на крен его не меняет.
	var circle := PackedVector2Array()
	for index in 72:
		circle.append(Vector2.from_angle(TAU * index / 72.0) * radius)

	draw_set_transform(center, deg_to_rad(roll), Vector2.ONE)
	var offset := pitch * pixels_per_degree
	var reach := radius * 2.0
	var ground := PackedVector2Array([Vector2(-reach, offset), Vector2(reach, offset), Vector2(reach, reach), Vector2(-reach, reach)])
	draw_colored_polygon(circle, Palette.GAUGE_SKY)
	for part in Geometry2D.intersect_polygons(ground, circle):
		draw_colored_polygon(part, Palette.GAUGE_GROUND)
	if absf(offset) < radius:
		var half_chord := sqrt(radius * radius - offset * offset)
		draw_line(Vector2(-half_chord, offset), Vector2(half_chord, offset), Color.WHITE, 3.0)
	for elevation in range(-30, 31, 5):
		if elevation == 0:
			continue
		var y := offset - elevation * pixels_per_degree
		if absf(y) > radius * 0.8:
			continue
		var half := 34.0 if elevation % 10 == 0 else 14.0
		var line_color := Color(Color.WHITE, 0.9)
		draw_line(Vector2(-half, y), Vector2(half, y), line_color, 2.0)
		if elevation % 10 == 0:
			var hook := 6.0 if elevation > 0 else -6.0
			draw_line(Vector2(-half, y), Vector2(-half, y + hook), line_color, 2.0)
			draw_line(Vector2(half, y), Vector2(half, y + hook), line_color, 2.0)
	# Стрелки вверх и вниз по оси шкалы, как на эскизе.
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(0.0, offset + side * radius * 0.82)
		if absf(tip.y) > radius * 0.9:
			continue
		draw_line(tip, tip - Vector2(0.0, side * 12.0), Color.WHITE, 2.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5.0, -side * 7.0), tip + Vector2(5.0, -side * 7.0)]), Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_arc(center, radius, 0.0, TAU, 72, Palette.TURQUOISE, 2.5, true)

	# Силуэт: крылья и шеврон.
	for side: float in [-1.0, 1.0]:
		var rect := Rect2(center + Vector2(side * 48.0 - 22.0, -5.0), Vector2(44.0, 10.0))
		draw_rect(rect, Color.WHITE)
		draw_rect(rect, Palette.SCREEN, false, 2.0)
	var chevron := PackedVector2Array([center + Vector2(-20.0, 8.0), center + Vector2(0.0, -10.0), center + Vector2(20.0, 8.0)])
	draw_polyline(chevron, Palette.SCREEN, 8.0, true)
	draw_polyline(chevron, Color.WHITE, 4.0, true)
