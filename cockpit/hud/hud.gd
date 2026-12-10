class_name Hud
extends Control
## HUD пилота: ленты скорости и высоты, лента курса, шкала тангажа, вектор скорости,
## перегрузка, угол атаки, режим двигателя, радиовысота и предупреждения.
## Шкала тангажа и маркеры привязаны к миру и проецируются активной камерой, поэтому
## индикация верна и из кабины, и в виде из-за самолёта. Свечение — второй, широкий и
## бледный проход под каждой линией и надписью.

const LADDER_STEP_DEG := 5
const LADDER_RANGE_DEG := 30.0
const LADDER_HALF_WIDTH_DEG := 3.0
const HORIZON_HALF_WIDTH_DEG := 12.0
const FONT_SIZE := 22
const SMALL_FONT_SIZE := 16
const TAPE_HALF_HEIGHT := 130.0
const TAPE_OFFSET := 330.0
const GLOW_ALPHA := 0.16
const GLOW_WIDTH := 4.0

@export var aircraft: Aircraft
@export var camera: Camera3D

var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = get_theme_default_font()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if aircraft == null or camera == null or aircraft.flight_model == null:
		return
	var model := aircraft.flight_model
	var center := size * 0.5
	var forward := -aircraft.global_transform.basis.z
	var heading := fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	var pitch := rad_to_deg(asin(clampf(forward.y, -1.0, 1.0)))
	var color := Palette.TURQUOISE_BRIGHT if aircraft.alive else Palette.DANGER

	_draw_ladder(heading, pitch, color)
	_draw_flight_path_marker(color)
	_draw_heading_tape(center, heading, color)

	var speed_knots := Units.ms_to_knots(model.airspeed)
	var altitude_feet := Units.m_to_feet(model.altitude)
	_draw_tape(Vector2(center.x - TAPE_OFFSET, center.y), speed_knots, 20.0, 5, 3.0, 1.0, color)
	_draw_tape(Vector2(center.x + TAPE_OFFSET, center.y), altitude_feet, 100.0, 5, 0.25, -1.0, color)
	_draw_readout_box(Vector2(center.x - TAPE_OFFSET - 70.0, center.y), "%d" % roundi(speed_knots), color)
	_draw_readout_box(Vector2(center.x + TAPE_OFFSET + 70.0, center.y), "%d" % roundi(altitude_feet), color)
	_text(Vector2(center.x - TAPE_OFFSET, center.y - TAPE_HALF_HEIGHT - 14.0), "M %.2f" % model.mach, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE + 2, color)
	var radar_altitude := aircraft.warning_system.radar_altitude
	if is_finite(radar_altitude) and radar_altitude < 1500.0:
		_text(Vector2(center.x + TAPE_OFFSET, center.y - TAPE_HALF_HEIGHT - 14.0),
				"Р %d" % roundi(Units.m_to_feet(radar_altitude)), HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE + 2, color)

	_draw_status_block(model, color)
	_draw_targets(color)
	_draw_checkpoint()
	_draw_weapons_block(color)
	_draw_warnings(center)


# --- Шкала тангажа и маркеры ---

func _draw_ladder(heading: float, pitch: float, color: Color) -> void:
	var first := int(floor((pitch - LADDER_RANGE_DEG) / LADDER_STEP_DEG)) * LADDER_STEP_DEG
	var last := int(ceil((pitch + LADDER_RANGE_DEG) / LADDER_STEP_DEG)) * LADDER_STEP_DEG
	for elevation in range(maxi(first, -85), mini(last, 85) + 1, LADDER_STEP_DEG):
		var is_horizon := elevation == 0
		var half_width := HORIZON_HALF_WIDTH_DEG if is_horizon else LADDER_HALF_WIDTH_DEG
		var left := _project(heading - half_width, float(elevation))
		var right := _project(heading + half_width, float(elevation))
		if left.x < 0.0 or right.x < 0.0:
			continue
		var line_color := Color(color, 0.9 if is_horizon else 0.6)
		_line(left, right, line_color, 2.0 if is_horizon else 1.5)
		if elevation % 10 == 0 and not is_horizon:
			_text(right + Vector2(8.0, 6.0), str(absi(elevation)), HORIZONTAL_ALIGNMENT_LEFT, SMALL_FONT_SIZE, line_color)


## Точка на экране для направления «азимут, угол места» (в градусах). x < 0 — позади камеры.
func _project(azimuth_deg: float, elevation_deg: float) -> Vector2:
	var azimuth := deg_to_rad(azimuth_deg)
	var elevation := deg_to_rad(elevation_deg)
	var direction := Vector3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))
	var world_point := camera.global_position + direction * 1000.0
	if camera.is_position_behind(world_point):
		return Vector2(-1.0, -1.0)
	return camera.unproject_position(world_point)


func _draw_flight_path_marker(color: Color) -> void:
	var origin := aircraft.global_position
	var velocity := aircraft.linear_velocity
	if velocity.length() < 5.0:
		return
	var point := origin + velocity.normalized() * 2000.0
	if not camera.is_position_behind(point):
		var at := camera.unproject_position(point)
		var radius := 12.0
		draw_arc(at, radius, 0.0, TAU, 32, Color(color, GLOW_ALPHA), 2.0 + GLOW_WIDTH, true)
		draw_arc(at, radius, 0.0, TAU, 32, color, 2.0, true)
		_line(at + Vector2(-radius * 2.0, 0.0), at + Vector2(-radius, 0.0), color, 2.0)
		_line(at + Vector2(radius, 0.0), at + Vector2(radius * 2.0, 0.0), color, 2.0)
		_line(at + Vector2(0.0, -radius * 1.8), at + Vector2(0.0, -radius), color, 2.0)
	var nose := origin - aircraft.global_transform.basis.z * 2000.0
	if not camera.is_position_behind(nose):
		var nose_screen := camera.unproject_position(nose)
		_line(nose_screen + Vector2(-9.0, 0.0), nose_screen + Vector2(9.0, 0.0), Color(color, 0.7), 2.0)
		_line(nose_screen + Vector2(0.0, -9.0), nose_screen + Vector2(0.0, 9.0), Color(color, 0.7), 2.0)


# --- Ленты ---

## Вертикальная лента: деления привязаны к значению. direction = +1 — риски вправо (скорость),
## −1 — влево (высота). pixels_per_unit — пикселей на единицу значения.
func _draw_tape(at: Vector2, value: float, step: float, label_every: int,
		pixels_per_unit: float, direction: float, color: Color) -> void:
	var span := TAPE_HALF_HEIGHT / pixels_per_unit
	var first := int(floor((value - span) / step))
	var last := int(ceil((value + span) / step))
	_line(at + Vector2(0.0, -TAPE_HALF_HEIGHT), at + Vector2(0.0, TAPE_HALF_HEIGHT), Color(color, 0.5), 1.5)
	for tick in range(first, last + 1):
		var y := at.y - (float(tick) * step - value) * pixels_per_unit
		if absf(y - at.y) > TAPE_HALF_HEIGHT:
			continue
		var major := tick % label_every == 0
		_line(Vector2(at.x, y), Vector2(at.x + direction * (16.0 if major else 8.0), y), Color(color, 0.8), 1.5)
		if major and float(tick) * step >= 0.0:
			var align := HORIZONTAL_ALIGNMENT_RIGHT if direction > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
			_text(Vector2(at.x - direction * 8.0, y + 6.0), str(roundi(float(tick) * step)), align, SMALL_FONT_SIZE, Color(color, 0.8))


func _draw_readout_box(at: Vector2, value: String, color: Color) -> void:
	var box := Rect2(at - Vector2(54.0, 18.0), Vector2(108.0, 36.0))
	draw_rect(Rect2(box.position, box.size), Color(Palette.BG_DEEP, 0.55))
	draw_rect(box, Color(color, GLOW_ALPHA), false, 2.0 + GLOW_WIDTH)
	draw_rect(box, color, false, 2.0)
	_text(at + Vector2(0.0, 8.0), value, HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE + 2, color)


func _draw_heading_tape(center: Vector2, heading: float, color: Color) -> void:
	var base := Vector2(center.x, 74.0)
	const PIXELS_PER_DEGREE := 7.0
	const HALF_WIDTH := 190.0
	_line(base + Vector2(-HALF_WIDTH, 0.0), base + Vector2(HALF_WIDTH, 0.0), Color(color, 0.5), 1.5)
	var span := int(HALF_WIDTH / PIXELS_PER_DEGREE)
	var first := int(floor(heading)) - span
	for degrees in range(first - first % 5, first + span * 2 + 5, 5):
		var x := base.x + (float(degrees) - heading) * PIXELS_PER_DEGREE
		if absf(x - base.x) > HALF_WIDTH:
			continue
		var wrapped := posmod(degrees, 360)
		var major := wrapped % 10 == 0
		_line(Vector2(x, base.y), Vector2(x, base.y + (14.0 if major else 7.0)), Color(color, 0.8), 1.5)
		if major:
			_text(Vector2(x, base.y + 36.0), "%02d" % (wrapped / 10), HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, Color(color, 0.8))
	_line(base + Vector2(0.0, -6.0), base + Vector2(-7.0, -16.0), color, 2.0)
	_line(base + Vector2(0.0, -6.0), base + Vector2(7.0, -16.0), color, 2.0)
	_text(base + Vector2(0.0, -24.0), "%03d°" % posmod(roundi(heading), 360), HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE, color)


# --- Информационные блоки ---

func _draw_status_block(model: FlightModel, color: Color) -> void:
	var propulsion := aircraft.propulsion
	var base := Vector2(64.0, size.y - 190.0)
	var throttle_text := "РУД  %d%%" % roundi(aircraft.control_input.throttle * 100.0)
	if propulsion.afterburner_active:
		throttle_text += "  ФОРСАЖ"
	var lines: Array[String] = [
		throttle_text,
		"ТОПЛИВО  %d кг" % roundi(propulsion.fuel),
		"G  %.1f" % model.load_factor,
		"АТАКА  %d°" % roundi(rad_to_deg(model.alpha)),
	]
	for index in lines.size():
		var line_color := color
		if index == 1:
			line_color = Palette.stock_color(propulsion.fuel_fraction(), color, 0.25)
		elif index == 3 and aircraft.flight_control.alpha_limited and aircraft.alive:
			line_color = Palette.CAUTION
		_text(base + Vector2(0.0, index * 30.0), lines[index], HORIZONTAL_ALIGNMENT_LEFT, SMALL_FONT_SIZE + 4, line_color)

	var bar := Rect2(base + Vector2(-24.0, 0.0), Vector2(8.0, 120.0))
	draw_rect(bar, Color(color, 0.25), false, 1.5)
	var fill_height := bar.size.y * aircraft.control_input.throttle
	draw_rect(Rect2(bar.position + Vector2(0.0, bar.size.y - fill_height), Vector2(bar.size.x, fill_height)),
			Palette.CAUTION if propulsion.afterburner_active else color)


## Цели в поле зрения: небольшие уголки на видимых целях, рамка и расстояние на выбранной,
## упреждающий прицел пушки, когда цель близко.
func _draw_targets(color: Color) -> void:
	if not aircraft.alive:
		return
	var weapons := aircraft.weapon_system
	var origin := aircraft.global_position
	_draw_select_cone(color)
	# Маркеры те же, что на странице радара: видна только цель, найденная радаром, плюс выбранная
	# цель (пока держится выбор, её положение известно точно).
	var markers := weapons.markers()
	if weapons.designated != null and is_instance_valid(weapons.designated):
		markers[weapons.designated] = weapons.designated.world_position()
	for target: Trackable in markers:
		var position: Vector3 = markers[target]
		if camera.is_position_behind(position):
			continue
		var distance := origin.distance_to(position)
		var screen := camera.unproject_position(position)
		if target == weapons.designated:
			var locked := weapons.locked
			var box_color := Palette.OK if locked else Palette.CAUTION
			var half := 26.0
			_corner_box(screen, half, box_color)
			_text(screen + Vector2(0.0, half + 24.0), "%.1f км" % (distance / 1000.0),
					HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, box_color)
			if locked:
				_text(screen + Vector2(0.0, -half - 10.0), "ЗАХВАТ", HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, box_color)
			var lead: Variant = weapons.lead_point() if distance < 2500.0 else null
			if lead != null and not camera.is_position_behind(lead as Vector3):
				var pipper := camera.unproject_position(lead as Vector3)
				draw_arc(pipper, 18.0, 0.0, TAU, 32, Color(Palette.CAUTION, GLOW_ALPHA), 2.0 + GLOW_WIDTH, true)
				draw_arc(pipper, 18.0, 0.0, TAU, 32, Palette.CAUTION, 2.0, true)
				draw_circle(pipper, 2.0, Palette.CAUTION)
		elif distance < 8000.0:
			_corner_box(screen, 12.0, Color(color, 0.6))


## Тонкая окружность вокруг носа: в ней выбор цели берёт ближайший маркер.
func _draw_select_cone(color: Color) -> void:
	var transform := aircraft.global_transform
	var forward := -transform.basis.z
	var edge := forward.rotated(transform.basis.x, deg_to_rad(WeaponSystem.SELECT_CONE_DEG))
	var origin := aircraft.global_position
	if camera.is_position_behind(origin + forward * 2000.0) or camera.is_position_behind(origin + edge * 2000.0):
		return
	var center := camera.unproject_position(origin + forward * 2000.0)
	var radius := center.distance_to(camera.unproject_position(origin + edge * 2000.0))
	draw_arc(center, radius, 0.0, TAU, 64, Color(color, 0.18), 1.5, true)


func _corner_box(at: Vector2, half: float, color: Color) -> void:
	var arm := half * 0.45
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := at + Vector2(sx * half, sy * half)
			_line(corner, corner + Vector2(-sx * arm, 0.0), color, 2.0)
			_line(corner, corner + Vector2(0.0, -sy * arm), color, 2.0)


## Следующая контрольная точка: ромб на экране или стрелка у края, если точка вне кадра.
func _draw_checkpoint() -> void:
	if not aircraft.alive:
		return
	var route := get_tree().get_first_node_in_group(CheckpointRoute.GROUP) as CheckpointRoute
	if route == null or route.is_complete():
		return
	var point := route.active()
	var position := point.global_position
	var distance := aircraft.global_position.distance_to(position)
	var color := Palette.CAUTION
	var label := "ТОЧКА %d/%d  %.1f км" % [route.reached_count() + 1, route.point_count(), distance / 1000.0]
	var margin := 90.0
	var safe_area := Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
	if not camera.is_position_behind(position):
		var screen := camera.unproject_position(position)
		if safe_area.has_point(screen):
			var half := 16.0
			_line(screen + Vector2(0.0, -half), screen + Vector2(half, 0.0), color, 2.0)
			_line(screen + Vector2(half, 0.0), screen + Vector2(0.0, half), color, 2.0)
			_line(screen + Vector2(0.0, half), screen + Vector2(-half, 0.0), color, 2.0)
			_line(screen + Vector2(-half, 0.0), screen + Vector2(0.0, -half), color, 2.0)
			_text(screen + Vector2(0.0, half + 22.0), label, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, color)
			return
	# Точка вне кадра или позади: стрелка у края экрана в её сторону.
	var local := camera.global_transform.affine_inverse() * position
	var direction := Vector2(local.x, -local.y)
	direction = Vector2.UP if direction.length() < 0.001 else direction.normalized()
	var at := size * 0.5 + Vector2(direction.x * size.x * 0.36, direction.y * size.y * 0.36)
	var side := direction.orthogonal()
	_line(at + direction * 18.0, at - direction * 10.0 + side * 12.0, color, 2.0)
	_line(at + direction * 18.0, at - direction * 10.0 - side * 12.0, color, 2.0)
	_line(at - direction * 10.0 + side * 12.0, at - direction * 10.0 - side * 12.0, color, 2.0)
	_text(at + Vector2(0.0, 40.0 if direction.y < 0.0 else -26.0), label, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, color)


func _draw_weapons_block(color: Color) -> void:
	var weapons := aircraft.weapon_system
	var base := Vector2(size.x - 64.0, size.y - 190.0)
	var lines: Array[String] = []
	var colors: Array[Color] = []
	if weapons.gun_definition != null:
		lines.append("ПУШКА  %d" % weapons.gun_ammo)
		colors.append(Palette.stock_color(float(weapons.gun_ammo) / weapons.gun_definition.ammo, color))
	var selected := weapons.selected_projectile()
	for projectile in weapons.available_projectiles():
		lines.append("%s%s  %d" % [">" if projectile == selected else " ", projectile.display_name, weapons.count_of(projectile)])
		colors.append(color)
	if weapons.available_projectiles().is_empty() and weapons.carries_projectiles():
		lines.append("СНАРЯДЫ  0")
		colors.append(Palette.DANGER)
	if aircraft.definition.flash_count > 0:
		lines.append("ВСПЫШКИ  %d" % aircraft.shield_flash.charges)
		colors.append(Palette.stock_color(float(aircraft.shield_flash.charges) / aircraft.definition.flash_count, color))
	lines.append("ПРОЧНОСТЬ  %d%%" % roundi(aircraft.damage_model.fraction() * 100.0))
	colors.append(Palette.CAUTION if aircraft.damage_model.fraction() < 0.5 else color)
	for index in lines.size():
		_text(base + Vector2(0.0, index * 30.0), lines[index], HORIZONTAL_ALIGNMENT_RIGHT, SMALL_FONT_SIZE + 4, colors[index])


func _draw_warnings(center: Vector2) -> void:
	var lines: Array[String] = []
	var colors: Array[Color] = []
	if not aircraft.alive:
		lines.append("САМОЛЁТ ПОТЕРЯН — повторный вылет через несколько секунд")
		colors.append(Palette.DANGER)
	else:
		var flash_on := (Time.get_ticks_msec() / 250) % 2 == 0
		for warning_id in aircraft.warning_system.sorted_active():
			var level := aircraft.warning_system.active[warning_id]
			if level < Palette.Alert.CAUTION:
				continue
			if level >= Palette.Alert.WARNING and not flash_on:
				lines.append("")
			else:
				lines.append(aircraft.warning_system.text_for(warning_id))
			colors.append(Palette.alert_color(level as Palette.Alert))
	for index in mini(lines.size(), 3):
		_text(Vector2(center.x, center.y + 96.0 + index * 34.0), lines[index], HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE + 4, colors[index])


# --- Рисование со свечением ---

func _line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from, to, Color(color, color.a * GLOW_ALPHA), width + GLOW_WIDTH, true)
	draw_line(from, to, color, width, true)


func _text(at: Vector2, text: String, align: HorizontalAlignment, font_size: int, color: Color) -> void:
	if text.is_empty():
		return
	var width := 700.0
	var origin := at
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			origin.x -= width * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			origin.x -= width
	draw_string_outline(_font, origin, text, align, width, font_size, 5, Color(color, GLOW_ALPHA))
	draw_string(_font, origin, text, align, width, font_size, color)
