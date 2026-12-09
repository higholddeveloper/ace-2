class_name MfdAttitude
extends MfdPage
## Страница «ПИЛОТАЖ»: искусственный горизонт, лента скорости вектора и числа полёта.

const HORIZON_CENTER := Vector2(256.0, 250.0)
const HORIZON_RADIUS := 150.0
const PIXELS_PER_DEGREE := 5.0


func _init() -> void:
	title = "ПИЛОТАЖ"


func _draw() -> void:
	if aircraft == null or aircraft.flight_model == null:
		return
	var basis := aircraft.global_transform.basis
	var forward := -basis.z
	var pitch := rad_to_deg(asin(clampf(forward.y, -1.0, 1.0)))
	# Крен: угол между правым крылом и горизонтальной плоскостью.
	var roll := rad_to_deg(atan2(-basis.x.y, basis.y.y))

	# Всё, что в круге, рисуется в системе координат, повёрнутой на крен.
	draw_set_transform(HORIZON_CENTER, deg_to_rad(roll), Vector2.ONE)
	var offset := pitch * PIXELS_PER_DEGREE
	var reach := HORIZON_RADIUS * 2.0
	var sky := PackedVector2Array([Vector2(-reach, -reach + offset), Vector2(reach, -reach + offset),
			Vector2(reach, offset), Vector2(-reach, offset)])
	var ground := PackedVector2Array([Vector2(-reach, offset), Vector2(reach, offset),
			Vector2(reach, reach + offset), Vector2(-reach, reach + offset)])
	draw_colored_polygon(sky, Color("#1d4f63"))
	draw_colored_polygon(ground, Color("#4a3a2a"))
	draw_line(Vector2(-reach, offset), Vector2(reach, offset), Palette.TURQUOISE_BRIGHT, 2.0)
	for elevation in range(-30, 31, 10):
		if elevation == 0:
			continue
		var y := offset - elevation * PIXELS_PER_DEGREE
		draw_line(Vector2(-30.0, y), Vector2(30.0, y), Palette.TURQUOISE_BRIGHT, 1.5)
		_text(Vector2(36.0, y + 6.0), str(absi(elevation)), HORIZONTAL_ALIGNMENT_LEFT, Palette.TURQUOISE_BRIGHT, 14)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Маска вокруг круга: перекрываем лишнее цветом фона.
	_mask_outside_circle()
	draw_arc(HORIZON_CENTER, HORIZON_RADIUS, 0.0, TAU, 64, Palette.TURQUOISE, 2.0, true)
	# Силуэт самолёта.
	draw_line(HORIZON_CENTER + Vector2(-50.0, 0.0), HORIZON_CENTER + Vector2(-14.0, 0.0), Palette.CAUTION, 3.0)
	draw_line(HORIZON_CENTER + Vector2(14.0, 0.0), HORIZON_CENTER + Vector2(50.0, 0.0), Palette.CAUTION, 3.0)
	draw_circle(HORIZON_CENTER, 4.0, Palette.CAUTION)

	var model := aircraft.flight_model
	_text(Vector2(40.0, 440.0), "СКОР %d уз" % roundi(Units.ms_to_knots(model.airspeed)))
	_text(Vector2(40.0, 470.0), "ВЫС  %d фт" % roundi(Units.m_to_feet(model.altitude)))
	_text(Vector2(300.0, 440.0), "M  %.2f" % model.mach)
	_text(Vector2(300.0, 470.0), "G  %.1f" % model.load_factor)
	_text(Vector2(HORIZON_CENTER.x, 62.0), "КРЕН %d°   ТАНГАЖ %d°" % [roundi(roll), roundi(pitch)],
			HORIZONTAL_ALIGNMENT_CENTER, Palette.TEXT_DIM, 16)


func _mask_outside_circle() -> void:
	var steps := 48
	for index in steps:
		var angle_a := TAU * index / steps
		var angle_b := TAU * (index + 1) / steps
		var outer := HORIZON_RADIUS * 2.0
		var polygon := PackedVector2Array([
			HORIZON_CENTER + Vector2.from_angle(angle_a) * HORIZON_RADIUS,
			HORIZON_CENTER + Vector2.from_angle(angle_a) * outer,
			HORIZON_CENTER + Vector2.from_angle(angle_b) * outer,
			HORIZON_CENTER + Vector2.from_angle(angle_b) * HORIZON_RADIUS,
		])
		draw_colored_polygon(polygon, Palette.BG_DEEP)
