class_name Hud
extends Control
## HUD пилота: ленты скорости и высоты, лента курса, шкала тангажа, вектор скорости,
## перегрузка, угол атаки, режим двигателя, радиовысота и предупреждения.
## Два режима. Вид из-за самолёта — HUD на весь экран. Вид из кабины — HUD только в окне
## фонаря (window_rect_source) и в сокращённом виде, как на эскизе: шкала курса, скорость
## и высота в рамках, маркеры целей и точек; остальное показывают приборы панели.
## В задании (есть MissionRunner в группе) — цель задания и время вверху слева в полном
## режиме и крупная надпись с итогом в обоих режимах; в обучении — табличка инструктора вверху
## по центру (шаг, подсказка, текущее значение, полоска удержания) в обоих режимах.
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
const TARGET_MARKER_NEAR := 18.0  ## половина рамки невыбранной цели ближе TARGET_MARKER_NEAR_RANGE
const TARGET_MARKER_FAR := 13.0
const TARGET_MARKER_NEAR_RANGE := 8000.0
const MARKER_LINE_WIDTH := 3.0
const MARKER_OUTLINE_WIDTH := 7.0
const GROUND_MARKER_RANGE := 20000.0  ## м, дальше метки наземных мишеней не рисуются
const SIGHT_RADIUS := 20.0  ## радиус кружка бомбового прицела
## Окно фонаря: шкала курса и рамки скорости и высоты (пиксели от центра окна).
const WINDOW_HEADING_Y := 66.0
const WINDOW_HEADING_HALF_WIDTH := 336.0
const WINDOW_HEADING_SPAN_DEG := 45.0
const WINDOW_WARNING_LINES := 2
const WINDOW_WARNING_BOTTOM := 34.0
const WINDOW_BOX_OFFSET := Vector2(497.0, 20.0)

@export var aircraft: Aircraft
@export var camera: Camera3D
## Источник прямоугольника окна в координатах экрана (Callable без аргументов → Rect2).
## Пустой — HUD на весь экран.
var window_rect_source: Callable = Callable()

var _font: Font
var _windowed: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = get_theme_default_font()


func _process(_delta: float) -> void:
	if window_rect_source.is_valid():
		var rect: Rect2 = window_rect_source.call()
		if not _windowed:
			_windowed = true
			set_anchors_preset(Control.PRESET_TOP_LEFT)
			clip_contents = true
		position = rect.position
		size = rect.size
	elif _windowed:
		_windowed = false
		clip_contents = false
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	var speed_kmh := Units.ms_to_kmh(model.airspeed)
	var altitude := model.altitude

	if _windowed:
		_draw_flight_path_marker(color)
		_draw_window_heading(center, heading, color)
		_draw_readout_box(center + Vector2(-WINDOW_BOX_OFFSET.x, WINDOW_BOX_OFFSET.y), "%d" % roundi(speed_kmh), color, true)
		_draw_readout_box(center + WINDOW_BOX_OFFSET, "%d" % roundi(altitude), color, true)
		_draw_ground_targets()
		_draw_friendlies()
		_draw_targets(color)
		_draw_bomb_sight()
		_draw_checkpoint()
		_draw_window_warnings()
		_draw_training(WINDOW_HEADING_Y + 64.0)
		_draw_mission_banner()
		return

	_draw_ladder(heading, pitch, color)
	_draw_flight_path_marker(color)
	_draw_heading_tape(center, heading, color)

	_draw_tape(Vector2(center.x - TAPE_OFFSET, center.y), speed_kmh, 50.0, 2, 1.1, 1.0, color)
	_draw_tape(Vector2(center.x + TAPE_OFFSET, center.y), altitude, 50.0, 4, 0.8, -1.0, color)
	_draw_readout_box(Vector2(center.x - TAPE_OFFSET - 70.0, center.y), "%d" % roundi(speed_kmh), color)
	_draw_readout_box(Vector2(center.x + TAPE_OFFSET + 70.0, center.y), "%d" % roundi(altitude), color)
	_text(Vector2(center.x - TAPE_OFFSET, center.y - TAPE_HALF_HEIGHT - 14.0), "M %.2f" % model.mach, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE + 2, color)
	var radar_altitude := aircraft.warning_system.radar_altitude
	if is_finite(radar_altitude) and radar_altitude < 1500.0:
		_text(Vector2(center.x + TAPE_OFFSET, center.y - TAPE_HALF_HEIGHT - 14.0),
				"Р %d" % roundi(radar_altitude), HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE + 2, color)

	_draw_status_block(model, color)
	_draw_ground_targets()
	_draw_friendlies()
	_draw_targets(color)
	_draw_bomb_sight()
	_draw_checkpoint()
	_draw_weapons_block(color)
	_draw_warnings(center)
	_draw_mission_objective()
	_draw_training(132.0)
	_draw_mission_banner()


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


## Мировая точка → координаты внутри HUD (в оконном режиме HUD сдвинут к стеклу).
func _screen(world_point: Vector3) -> Vector2:
	return camera.unproject_position(world_point) - global_position


## Точка на экране для направления «азимут, угол места» (в градусах). x < 0 — позади камеры.
func _project(azimuth_deg: float, elevation_deg: float) -> Vector2:
	var azimuth := deg_to_rad(azimuth_deg)
	var elevation := deg_to_rad(elevation_deg)
	var direction := Vector3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))
	var world_point := camera.global_position + direction * 1000.0
	if camera.is_position_behind(world_point):
		return Vector2(-1.0, -1.0)
	return _screen(world_point)


func _draw_flight_path_marker(color: Color) -> void:
	var origin := aircraft.global_position
	var velocity := aircraft.linear_velocity
	if velocity.length() < 5.0:
		return
	var point := origin + velocity.normalized() * 2000.0
	if not camera.is_position_behind(point):
		var at := _screen(point)
		var radius := 12.0
		draw_arc(at, radius, 0.0, TAU, 32, Color(color, GLOW_ALPHA), 2.0 + GLOW_WIDTH, true)
		draw_arc(at, radius, 0.0, TAU, 32, color, 2.0, true)
		_line(at + Vector2(-radius * 2.0, 0.0), at + Vector2(-radius, 0.0), color, 2.0)
		_line(at + Vector2(radius, 0.0), at + Vector2(radius * 2.0, 0.0), color, 2.0)
		_line(at + Vector2(0.0, -radius * 1.8), at + Vector2(0.0, -radius), color, 2.0)
	var nose := origin - aircraft.global_transform.basis.z * 2000.0
	if not camera.is_position_behind(nose):
		var nose_screen := _screen(nose)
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


func _draw_readout_box(at: Vector2, value: String, color: Color, large: bool = false) -> void:
	var half := Vector2(67.0, 30.0) if large else Vector2(54.0, 18.0)
	var box := Rect2(at - half, half * 2.0)
	draw_rect(Rect2(box.position, box.size), Color(Palette.BG_DEEP, 0.55))
	draw_rect(box, Color(color, GLOW_ALPHA), false, 2.0 + GLOW_WIDTH)
	draw_rect(box, color, false, 2.0)
	if large:
		_text(at + Vector2(0.0, 14.0), value, HORIZONTAL_ALIGNMENT_CENTER, 40, color)
	else:
		_text(at + Vector2(0.0, 8.0), value, HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE + 2, color)


## Шкала курса в окне фонаря, как на эскизе: трёхзначные метки через 15°, риски через 5°.
## Подписи белые с тёмной обводкой, чтобы читались на светлом небе.
func _draw_window_heading(center: Vector2, heading: float, color: Color) -> void:
	var base := Vector2(center.x, WINDOW_HEADING_Y)
	var pixels_per_degree := WINDOW_HEADING_HALF_WIDTH / WINDOW_HEADING_SPAN_DEG
	var shadow := Color(Palette.BG_DEEP, 0.55)
	draw_line(base + Vector2(-WINDOW_HEADING_HALF_WIDTH, 0.0), base + Vector2(WINDOW_HEADING_HALF_WIDTH, 0.0), shadow, 6.0)
	draw_line(base + Vector2(-WINDOW_HEADING_HALF_WIDTH, 0.0), base + Vector2(WINDOW_HEADING_HALF_WIDTH, 0.0), Color.WHITE, 2.0)
	var first := int(floor((heading - WINDOW_HEADING_SPAN_DEG) / 5.0)) * 5
	for degrees in range(first, first + int(WINDOW_HEADING_SPAN_DEG * 2.0) + 10, 5):
		var x := base.x + (float(degrees) - heading) * pixels_per_degree
		if absf(x - base.x) > WINDOW_HEADING_HALF_WIDTH + 0.5:
			continue
		var wrapped := posmod(degrees, 360)
		var major := wrapped % 15 == 0
		var tick := 16.0 if major else 8.0
		draw_line(Vector2(x, base.y), Vector2(x, base.y - tick), shadow, 5.0)
		draw_line(Vector2(x, base.y), Vector2(x, base.y - tick), Color.WHITE, 2.0)
		if major:
			var label_origin := Vector2(x - 60.0, base.y - 26.0)
			draw_string_outline(_font, label_origin, "%03d" % wrapped, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 28, 6, shadow)
			draw_string(_font, label_origin, "%03d" % wrapped, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 28, Color.WHITE)
	# Указатель текущего курса под шкалой.
	draw_colored_polygon(PackedVector2Array([base + Vector2(0.0, 4.0), base + Vector2(-9.0, 18.0), base + Vector2(9.0, 18.0)]), color)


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
		var screen := _screen(position)
		if target == weapons.designated:
			var locked := weapons.locked
			var box_color := Palette.OK if locked else Palette.CAUTION
			var half := 26.0
			_corner_box(screen, half, box_color, true)
			_outlined_text(screen + Vector2(0.0, half + 24.0), "%.1f км" % (distance / 1000.0), box_color)
			if locked:
				_outlined_text(screen + Vector2(0.0, -half - 10.0), "ЗАХВАТ", box_color)
			var lead: Variant = weapons.lead_point() if distance < 2500.0 else null
			if lead != null and not camera.is_position_behind(lead as Vector3):
				var in_assist := weapons.gun_assist_direction(target) != Vector3.ZERO
				_draw_gun_pipper(_screen(lead as Vector3), Palette.OK if in_assist else Palette.CAUTION)
		else:
			# Невыбранная цель: пурпурная рамка с тёмной обводкой, ближе — крупнее.
			var half := TARGET_MARKER_NEAR if distance < TARGET_MARKER_NEAR_RANGE else TARGET_MARKER_FAR
			_corner_box(screen, half, Palette.TARGET, true)
			draw_circle(screen, 4.0, Palette.OUTLINE)
			draw_circle(screen, 2.5, Palette.TARGET)
			_outlined_text(screen + Vector2(0.0, half + 20.0), "%.1f" % (distance / 1000.0), Palette.TARGET)
	_draw_gun_assist(markers)


func _draw_gun_pipper(at: Vector2, pipper_color: Color) -> void:
	draw_arc(at, 18.0, 0.0, TAU, 32, Palette.OUTLINE, MARKER_OUTLINE_WIDTH - 2.0, true)
	draw_arc(at, 18.0, 0.0, TAU, 32, pipper_color, 2.0, true)
	draw_circle(at, 2.0, pipper_color)


## Круг помощи пушки вокруг носа: видно, пока рядом есть цель. Упреждение внутри круга —
## очередь сама доворачивает на него: круг и кружок упреждения зелёные, подпись «ОГОНЬ».
func _draw_gun_assist(markers: Dictionary) -> void:
	var weapons := aircraft.weapon_system
	var gun := weapons.gun_definition
	if gun == null or gun.aim_assist_deg <= 0.0 or weapons.gun_ammo <= 0:
		return
	var origin := aircraft.global_position
	var near := false
	for target: Trackable in markers:
		if origin.distance_to(markers[target]) < gun.aim_assist_range * 1.6:
			near = true
	if not near:
		return
	var basis := aircraft.global_transform.basis
	var nose := origin - basis.z * 1000.0
	var edge := origin + (-basis.z).rotated(basis.x, deg_to_rad(gun.aim_assist_deg)) * 1000.0
	if camera.is_position_behind(nose) or camera.is_position_behind(edge):
		return
	var center := _screen(nose)
	var radius := center.distance_to(_screen(edge))
	var assist_target := weapons.gun_assist_target()
	var ring_color := Palette.OK if assist_target != null else Color(Palette.CAUTION, 0.7)
	draw_arc(center, radius, 0.0, TAU, 64, Palette.OUTLINE, MARKER_OUTLINE_WIDTH - 1.0, true)
	draw_arc(center, radius, 0.0, TAU, 64, ring_color, 2.0, true)
	if assist_target == null:
		return
	_outlined_text(center + Vector2(0.0, radius + 24.0), "ОГОНЬ", Palette.OK)
	if assist_target != weapons.designated:
		var lead: Variant = weapons.lead_point_for(assist_target)
		if lead != null and not camera.is_position_behind(lead as Vector3):
			_draw_gun_pipper(_screen(lead as Vector3), Palette.OK)


## Наземные мишени: пурпурный ромб с обводкой и дальностью. Радар их не видит,
## метка — подсказка по точке из задания, видна в пределах GROUND_MARKER_RANGE.
func _draw_ground_targets() -> void:
	if not aircraft.alive:
		return
	var origin := aircraft.global_position
	for node in get_tree().get_nodes_in_group(GroundTarget.GROUP):
		var target := node as GroundTarget
		if target == null or target.is_queued_for_deletion():
			continue
		var position := target.aim_point()
		var distance := origin.distance_to(position)
		if distance > GROUND_MARKER_RANGE or camera.is_position_behind(position):
			continue
		var at := _screen(position)
		var half := 14.0 if distance > 6000.0 else 18.0
		var corners: PackedVector2Array = [at + Vector2(0.0, -half), at + Vector2(half, 0.0),
				at + Vector2(0.0, half), at + Vector2(-half, 0.0), at + Vector2(0.0, -half)]
		draw_polyline(corners, Palette.OUTLINE, MARKER_OUTLINE_WIDTH, true)
		draw_polyline(corners, Palette.TARGET, MARKER_LINE_WIDTH, true)
		_outlined_text(at + Vector2(0.0, half + 20.0), "%.1f" % (distance / 1000.0), Palette.TARGET)


## Свои самолёты (ведомый при сопровождении): синий круг с дальностью и прочностью; вне кадра
## или позади — синяя стрелка у края экрана в его сторону.
func _draw_friendlies() -> void:
	if not aircraft.alive:
		return
	for node in get_tree().get_nodes_in_group(Aircraft.FRIENDLY_GROUP):
		var friend := node as Aircraft
		if friend == null or friend == aircraft or not friend.alive or friend.is_queued_for_deletion():
			continue
		var position := friend.global_position
		var label := "ВЕДОМЫЙ  %.1f км  %d%%" % [aircraft.global_position.distance_to(position) / 1000.0,
				roundi(friend.damage_model.fraction() * 100.0)]
		var color := Palette.NAV_BLUE if friend.damage_model.fraction() > 0.35 else Palette.DANGER
		var margin := 90.0
		var safe_area := Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
		if not camera.is_position_behind(position) and safe_area.has_point(_screen(position)):
			var at := _screen(position)
			draw_arc(at, 20.0, 0.0, TAU, 32, Palette.OUTLINE, MARKER_OUTLINE_WIDTH, true)
			draw_arc(at, 20.0, 0.0, TAU, 32, color, MARKER_LINE_WIDTH, true)
			_outlined_text(at + Vector2(0.0, 44.0), label, color)
			continue
		_draw_edge_arrow(position, label, color)


## Стрелка у края экрана в сторону точки вне кадра, с подписью.
func _draw_edge_arrow(position: Vector3, label: String, color: Color) -> void:
	var local := camera.global_transform.affine_inverse() * position
	var direction := Vector2(local.x, -local.y)
	direction = Vector2.UP if direction.length() < 0.001 else direction.normalized()
	var at := size * 0.5 + Vector2(direction.x * size.x * 0.36, direction.y * size.y * 0.36)
	var side := direction.orthogonal()
	_line(at + direction * 18.0, at - direction * 10.0 + side * 12.0, color, 2.0)
	_line(at + direction * 18.0, at - direction * 10.0 - side * 12.0, color, 2.0)
	_line(at - direction * 10.0 + side * 12.0, at - direction * 10.0 - side * 12.0, color, 2.0)
	_text(at + Vector2(0.0, 40.0 if direction.y < 0.0 else -26.0), label, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, color)


## Бомбовый прицел (режим ЗЕМЛЯ): кружок там, куда упадёт бомба, если сбросить её сейчас,
## и линия падения к нему от метки вектора скорости. Если точка падения ниже края стекла,
## кружок прижат к краю, а стрелка показывает, что точка ещё ниже — нужно опустить нос.
## Зелёный — в кружке наземная мишень (в пределах половины радиуса поражения).
func _draw_bomb_sight() -> void:
	var weapons := aircraft.weapon_system
	if not aircraft.alive or weapons.mode() != WeaponSystem.Mode.GROUND:
		return
	var velocity := aircraft.linear_velocity
	if velocity.length() < 5.0:
		return
	var fpm_world := aircraft.global_position + velocity.normalized() * 2000.0
	var fpm := _screen(fpm_world) if not camera.is_position_behind(fpm_world) else Vector2(size.x * 0.5, size.y * 0.5)
	var impact := weapons.predict_bomb_impact()
	var margin := 40.0
	var area := Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
	if impact.is_empty():
		_outlined_text(fpm + Vector2(0.0, 60.0), "НЕТ РЕШЕНИЯ", Palette.CAUTION)
		return
	var point: Vector3 = impact["point"]
	var on_target := _ground_target_near(point, weapons.selected_bomb().blast_radius * 0.5)
	var sight_color := Palette.OK if on_target else Palette.CAUTION
	var pipper := _screen(point) if not camera.is_position_behind(point) else Vector2(fpm.x, size.y)
	var clipped := not area.has_point(pipper)
	if clipped:
		pipper = _clip_to_area(fpm, pipper, area)
	# Линия падения: от метки вектора скорости к кружку.
	var direction := pipper - fpm
	if direction.length() > SIGHT_RADIUS * 2.0:
		var from := fpm + direction.normalized() * 22.0
		var to := pipper - direction.normalized() * SIGHT_RADIUS
		draw_line(from, to, Palette.OUTLINE, 5.0, true)
		draw_line(from, to, sight_color, 2.0, true)
	draw_arc(pipper, SIGHT_RADIUS, 0.0, TAU, 40, Palette.OUTLINE, MARKER_OUTLINE_WIDTH - 1.0, true)
	draw_arc(pipper, SIGHT_RADIUS, 0.0, TAU, 40, sight_color, MARKER_LINE_WIDTH, true)
	draw_circle(pipper, 4.0, Palette.OUTLINE)
	draw_circle(pipper, 2.5, sight_color)
	if clipped:
		# Стрелка: точка падения дальше края, в сторону от метки скорости.
		var tip := pipper + direction.normalized() * (SIGHT_RADIUS + 16.0)
		var side := direction.normalized().orthogonal() * 9.0
		var base := pipper + direction.normalized() * (SIGHT_RADIUS + 4.0)
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), sight_color)
	var seconds: float = impact["time"]
	var label := "БОМБА  %.1f с" % seconds
	if on_target:
		label = "НА ЦЕЛИ  %.1f с" % seconds
	_outlined_text(pipper + Vector2(SIGHT_RADIUS + 70.0, 6.0), label, sight_color)


## Ближайшая к точке наземная мишень в пределах radius есть?
func _ground_target_near(point: Vector3, radius: float) -> bool:
	for node in get_tree().get_nodes_in_group(GroundTarget.GROUP):
		var target := node as GroundTarget
		if target != null and not target.is_queued_for_deletion() and target.global_position.distance_to(point) <= radius:
			return true
	return false


## Точка на отрезке от inside (внутри области) к outside — на границе области.
static func _clip_to_area(inside: Vector2, outside: Vector2, area: Rect2) -> Vector2:
	var inner := area.grow(-1.0)
	var start := inside.clamp(inner.position, inner.end)
	var direction := outside - start
	var t := 1.0
	if direction.x > 0.0:
		t = minf(t, (inner.end.x - start.x) / direction.x)
	elif direction.x < 0.0:
		t = minf(t, (inner.position.x - start.x) / direction.x)
	if direction.y > 0.0:
		t = minf(t, (inner.end.y - start.y) / direction.y)
	elif direction.y < 0.0:
		t = minf(t, (inner.position.y - start.y) / direction.y)
	return start + direction * clampf(t, 0.0, 1.0)


## Тонкая окружность вокруг носа: в ней выбор цели берёт ближайший маркер.
func _draw_select_cone(color: Color) -> void:
	var transform := aircraft.global_transform
	var forward := -transform.basis.z
	var edge := forward.rotated(transform.basis.x, deg_to_rad(WeaponSystem.SELECT_CONE_DEG))
	var origin := aircraft.global_position
	if camera.is_position_behind(origin + forward * 2000.0) or camera.is_position_behind(origin + edge * 2000.0):
		return
	var center := _screen(origin + forward * 2000.0)
	var radius := center.distance_to(_screen(origin + edge * 2000.0))
	draw_arc(center, radius, 0.0, TAU, 64, Color(color, 0.18), 1.5, true)


## Рамка из четырёх уголков. outlined — тёмная обводка под линиями, для меток целей на небе.
func _corner_box(at: Vector2, half: float, color: Color, outlined: bool = false) -> void:
	var arm := half * 0.45
	for pass_index in (2 if outlined else 1):
		var shadow := outlined and pass_index == 0
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner := at + Vector2(sx * half, sy * half)
				var horizontal := corner + Vector2(-sx * arm, 0.0)
				var vertical := corner + Vector2(0.0, -sy * arm)
				if shadow:
					draw_line(corner, horizontal, Palette.OUTLINE, MARKER_OUTLINE_WIDTH, true)
					draw_line(corner, vertical, Palette.OUTLINE, MARKER_OUTLINE_WIDTH, true)
				else:
					_line(corner, horizontal, color, MARKER_LINE_WIDTH if outlined else 2.0)
					_line(corner, vertical, color, MARKER_LINE_WIDTH if outlined else 2.0)


## Мелкая подпись у метки цели: цветной текст поверх тёмной обводки.
func _outlined_text(at: Vector2, value: String, color: Color) -> void:
	var width := 300.0
	var origin := at - Vector2(width * 0.5, 0.0)
	draw_string_outline(_font, origin, value, HORIZONTAL_ALIGNMENT_CENTER, width, SMALL_FONT_SIZE, 5, Palette.OUTLINE)
	draw_string(_font, origin, value, HORIZONTAL_ALIGNMENT_CENTER, width, SMALL_FONT_SIZE, color)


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
		var screen := _screen(position)
		if safe_area.has_point(screen):
			var half := 16.0
			_line(screen + Vector2(0.0, -half), screen + Vector2(half, 0.0), color, 2.0)
			_line(screen + Vector2(half, 0.0), screen + Vector2(0.0, half), color, 2.0)
			_line(screen + Vector2(0.0, half), screen + Vector2(-half, 0.0), color, 2.0)
			_line(screen + Vector2(-half, 0.0), screen + Vector2(0.0, -half), color, 2.0)
			_text(screen + Vector2(0.0, half + 22.0), label, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, color)
			return
	# Точка вне кадра или позади: стрелка у края экрана в её сторону.
	_draw_edge_arrow(position, label, color)


func _draw_weapons_block(color: Color) -> void:
	var weapons := aircraft.weapon_system
	var base := Vector2(size.x - 64.0, size.y - 190.0)
	var lines: Array[String] = []
	var colors: Array[Color] = []
	if weapons.gun_definition != null:
		lines.append("ПУШКА  %d" % weapons.gun_ammo)
		colors.append(Palette.stock_color(float(weapons.gun_ammo) / weapons.gun_definition.ammo, color))
	var selected := weapons.selected_weapon()
	for weapon in weapons.available_types():
		lines.append("%s%s  %d" % [">" if weapon == selected else " ", weapon.display_name, weapons.count_of(weapon)])
		colors.append(color)
	if weapons.available_projectiles().is_empty() and weapons.carries_projectiles():
		lines.append("СНАРЯДЫ  0")
		colors.append(Palette.DANGER)
	if weapons.bomb_count() == 0 and weapons.carries_bombs():
		lines.append("БОМБЫ  0")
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
		lines.append("САМОЛЁТ ВЫБЫЛ" if _mission() != null else "САМОЛЁТ ВЫБЫЛ — повторный вылет через несколько секунд")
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


## В окне фонаря предупреждения идут внизу стекла, не больше двух строк:
## полный список и счётчики показывает экран сообщений на панели.
func _draw_window_warnings() -> void:
	var lines: Array[String] = []
	var colors: Array[Color] = []
	if not aircraft.alive:
		lines.append("САМОЛЁТ ВЫБЫЛ — повторный вылет через несколько секунд")
		colors.append(Palette.DANGER)
	else:
		var flash_on := (Time.get_ticks_msec() / 250) % 2 == 0
		for warning_id in aircraft.warning_system.sorted_active():
			var level := aircraft.warning_system.active[warning_id]
			if level < Palette.Alert.CAUTION:
				continue
			lines.append(aircraft.warning_system.text_for(warning_id) if level < Palette.Alert.WARNING or flash_on else "")
			colors.append(Palette.alert_color(level as Palette.Alert))
	var count := mini(lines.size(), WINDOW_WARNING_LINES)
	for index in count:
		var y := size.y - WINDOW_WARNING_BOTTOM - (count - 1 - index) * 32.0
		_text(Vector2(size.x * 0.5, y), lines[index], HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE + 4, colors[index])


# --- Задание ---

func _mission() -> MissionRunner:
	return get_tree().get_first_node_in_group(MissionRunner.GROUP) as MissionRunner


## Цель задания и оставшееся время, вверху слева (в кабине это показывает панель).
func _draw_mission_objective() -> void:
	var runner := _mission()
	if runner == null or runner.definition == null:
		return
	var seconds := ceili(runner.time_left())
	var time_color := Palette.DANGER if seconds <= 10 else (Palette.CAUTION if seconds <= 30 else Palette.TURQUOISE_BRIGHT)
	# Подложка: на светлом небе бирюзовый текст без неё почти не читается.
	draw_rect(Rect2(12.0, 22.0, 320.0, 104.0), Color(Palette.BG_DEEP, 0.55))
	_text(Vector2(24.0, 48.0), runner.definition.display_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, SMALL_FONT_SIZE, Palette.TURQUOISE)
	_text(Vector2(24.0, 80.0), runner.objective_text(), HORIZONTAL_ALIGNMENT_LEFT, FONT_SIZE, Palette.TURQUOISE_BRIGHT)
	_text(Vector2(24.0, 112.0), "ВРЕМЯ  %02d:%02d" % [seconds / 60, seconds % 60], HORIZONTAL_ALIGNMENT_LEFT, FONT_SIZE, time_color)


## Обучение: табличка инструктора — что сделать, как, текущее значение и удержание.
## После выполненного шага на секунду-другую — зелёное «ГОТОВО».
func _draw_training(top: float) -> void:
	var coach := get_tree().get_first_node_in_group(TrainingCoach.GROUP) as TrainingCoach
	if coach == null or coach.is_complete() and not coach.is_flashing_done():
		return
	var runner := _mission()
	if runner != null and runner.is_finished():
		return
	var width := minf(820.0, size.x - 40.0)
	var plate := Rect2(size.x * 0.5 - width * 0.5, top, width, 104.0)
	draw_rect(plate, Color(Palette.BG_DEEP, 0.62))
	var accent := Palette.OK if coach.is_flashing_done() else Palette.CAUTION
	draw_rect(Rect2(plate.position, Vector2(6.0, plate.size.y)), accent)
	var center_x := plate.get_center().x
	var step := coach.current()
	var number := "ШАГ %d/%d" % [mini(coach.index + 1, coach.steps.size()), coach.steps.size()]
	if coach.is_flashing_done():
		_text(Vector2(center_x, top + 30.0), "ГОТОВО", HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, Palette.OK)
	else:
		_text(Vector2(center_x, top + 30.0), number, HORIZONTAL_ALIGNMENT_CENTER, SMALL_FONT_SIZE, Palette.CAUTION)
	if step == null:
		_text(Vector2(center_x, top + 62.0), "УРОК ПРОЙДЕН", HORIZONTAL_ALIGNMENT_CENTER, FONT_SIZE + 4, Palette.OK)
		return
	_text_fit(Vector2(center_x, top + 62.0), step.text.to_upper(), width - 40.0, FONT_SIZE + 4, Palette.TURQUOISE_BRIGHT)
	var footer := step.hint
	var status := coach.status_text()
	if not status.is_empty():
		footer = status + "      " + footer
	_text_fit(Vector2(center_x, top + 90.0), footer, width - 40.0, SMALL_FONT_SIZE, Palette.TURQUOISE)
	var held := coach.hold_fraction()
	if held > 0.0:
		var bar := Rect2(plate.position.x + 6.0, plate.end.y - 5.0, (plate.size.x - 6.0) * held, 5.0)
		draw_rect(bar, Palette.OK)


## Строка по центру, уменьшенная, если не влезает в ширину.
func _text_fit(at: Vector2, text: String, max_width: float, font_size: int, color: Color) -> void:
	var fitted := font_size
	while fitted > 11 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > max_width:
		fitted -= 1
	var origin := Vector2(at.x - max_width * 0.5, at.y)
	draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, max_width, fitted, 5, Color(color, GLOW_ALPHA))
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, max_width, fitted, color)


## Итог задания крупно по центру: выполнено (зелёным) или нет (красным) и причина.
func _draw_mission_banner() -> void:
	var runner := _mission()
	if runner == null or not runner.is_finished():
		return
	var color := Palette.OK if runner.state == MissionRunner.State.SUCCESS else Palette.DANGER
	var y := size.y * 0.38
	var plate := Rect2(0.0, y - 62.0, size.x, 112.0)
	draw_rect(plate, Color(Palette.BG_DEEP, 0.55))
	_banner_line(y, runner.banner_text(), 44, color)
	_banner_line(y + 38.0, MissionRunner.fail_reason_text(runner.fail_reason), FONT_SIZE, color)


func _banner_line(y: float, value: String, font_size: int, color: Color) -> void:
	if value.is_empty():
		return
	var origin := Vector2(0.0, y)
	draw_string_outline(_font, origin, value, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 6, Color(color, GLOW_ALPHA))
	draw_string(_font, origin, value, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)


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
