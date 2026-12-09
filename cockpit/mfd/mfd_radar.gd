class_name MfdRadar
extends MfdPage
## Страница «РАДАР»: развёртка «азимут — дальность». Нос самолёта внизу по центру, дальность
## растёт вверх, азимут — слева направо. Метки контактов тускнеют с возрастом, пока луч
## не пройдёт через цель снова.

const FRAME := Rect2(36.0, 92.0, 440.0, 350.0)
const MARK_SIZE := Vector2(12.0, 8.0)


func _init() -> void:
	title = "РАДАР"


func _draw() -> void:
	if aircraft == null:
		return
	var radar := aircraft.radar
	if radar == null:
		_text(Vector2(256.0, 260.0), "РЛС НЕ УСТАНОВЛЕНА", HORIZONTAL_ALIGNMENT_CENTER, Palette.TEXT_DIM)
		return
	var half_sector := deg_to_rad(radar.definition.azimuth_deg)
	var range_m := radar.range_scale_m()

	draw_rect(FRAME, Color(Palette.GRAPHITE, 0.6))
	# Линии дальности через четверть масштаба и линии азимута через 30°.
	for quarter in range(1, 4):
		var y := FRAME.end.y - FRAME.size.y * quarter / 4.0
		draw_line(Vector2(FRAME.position.x, y), Vector2(FRAME.end.x, y), Color(Palette.TURQUOISE_DIM, 0.45), 1.0)
		_text(Vector2(FRAME.end.x - 4.0, y - 4.0), "%d" % roundi(range_m * quarter / 4000.0),
				HORIZONTAL_ALIGNMENT_RIGHT, Palette.TEXT_DIM, 14)
	for degrees in range(-int(radar.definition.azimuth_deg), int(radar.definition.azimuth_deg) + 1, 30):
		var x := _azimuth_to_x(deg_to_rad(degrees), half_sector)
		draw_line(Vector2(x, FRAME.position.y), Vector2(x, FRAME.end.y), Color(Palette.TURQUOISE_DIM, 0.45), 1.0)

	# Границы конуса выбора цели: в нём Tab берёт ближайший маркер.
	var weapons := aircraft.weapon_system
	var cone := deg_to_rad(WeaponSystem.SELECT_CONE_DEG)
	if cone < half_sector:
		for side_sign: float in [-1.0, 1.0]:
			var cone_x := _azimuth_to_x(cone * side_sign, half_sector)
			draw_line(Vector2(cone_x, FRAME.position.y), Vector2(cone_x, FRAME.end.y), Color(Palette.CAUTION, 0.35), 1.0)

	# Луч.
	var beam_x := _azimuth_to_x(radar.beam_azimuth, half_sector)
	draw_line(Vector2(beam_x, FRAME.position.y), Vector2(beam_x, FRAME.end.y), Color(Palette.TURQUOISE_BRIGHT, 0.8), 2.0)

	# Контакты: положение пересчитывается относительно самолёта сейчас.
	var to_local := aircraft.global_transform.affine_inverse()
	var nearest: RadarContact = null
	var nearest_distance := INF
	for contact in radar.contacts:
		var local := to_local * contact.estimated_position(radar.time)
		var distance := local.length()
		var azimuth := atan2(local.x, -local.z)
		if distance > range_m or absf(azimuth) > half_sector:
			continue
		var fade := 1.0 - clampf(contact.age(radar.time) / radar.definition.contact_memory, 0.0, 1.0)
		var at := Vector2(_azimuth_to_x(azimuth, half_sector), FRAME.end.y - FRAME.size.y * distance / range_m)
		var color := Color(Palette.TURQUOISE_BRIGHT, 0.25 + 0.75 * fade)
		draw_rect(Rect2(at - MARK_SIZE * 0.5, MARK_SIZE), color)
		if contact.target == weapons.designated:
			# Выбранная цель в рамке: зелёной при захвате, жёлтой без него.
			var frame_color := Palette.OK if weapons.locked else Palette.CAUTION
			draw_rect(Rect2(at - MARK_SIZE * 1.1, MARK_SIZE * 2.2), frame_color, false, 2.0)
		# Короткая черта показывает направление движения цели относительно носа.
		var heading := Vector2(contact.velocity.x, contact.velocity.z)
		if heading.length() > 1.0:
			var own := Vector2(aircraft.global_transform.basis.x.x, aircraft.global_transform.basis.x.z)
			var forward := Vector2(-aircraft.global_transform.basis.z.x, -aircraft.global_transform.basis.z.z)
			var direction := Vector2(heading.dot(own), -heading.dot(forward)).normalized()
			draw_line(at, at + direction * 16.0, color, 2.0)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = contact
	draw_rect(FRAME, Palette.TURQUOISE_DIM, false, 1.5)

	_text(Vector2(36.0, 66.0), "РЛС  %s" % radar.mode_name(), HORIZONTAL_ALIGNMENT_LEFT, Palette.TURQUOISE_BRIGHT, 18)
	_text(Vector2(476.0, 66.0), "±%d°   %d км" % [roundi(radar.definition.azimuth_deg), roundi(range_m / 1000.0)],
			HORIZONTAL_ALIGNMENT_RIGHT, Palette.TEXT_DIM, 18)
	var selected := radar.contact_for(weapons.designated) if weapons.designated != null else null
	if selected != null:
		var selected_position := selected.estimated_position(radar.time)
		_text(Vector2(36.0, 466.0), "ЦЕЛЬ  %.1f км   В %d м   %s" % [
				aircraft.global_position.distance_to(selected_position) / 1000.0, roundi(selected_position.y),
				"ЗАХВАТ" if weapons.locked else "ВЫБРАНА"],
				HORIZONTAL_ALIGNMENT_LEFT, Palette.OK if weapons.locked else Palette.CAUTION, 16)
	elif nearest != null:
		var position := nearest.estimated_position(radar.time)
		_text(Vector2(36.0, 466.0), "БЛИЖАЙШАЯ  %.1f км   В %d м" % [nearest_distance / 1000.0, roundi(position.y)],
				HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT, 16)
	else:
		_text(Vector2(36.0, 466.0), "КОНТАКТОВ НЕТ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)


func _azimuth_to_x(azimuth: float, half_sector: float) -> float:
	return FRAME.position.x + FRAME.size.x * (0.5 + 0.5 * azimuth / half_sector)
