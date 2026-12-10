class_name MfdNav
extends MfdPage
## Страница «КАРТА»: вид сверху с ориентацией по курсу, километровая сетка и след самолёта.

const MAP_CENTER := Vector2(256.0, 290.0)
const MAP_HALF_SIZE := 190.0
const TRAIL_LENGTH := 90
const TRAIL_INTERVAL := 1.0  ## с между точками следа
const SCALES_KM: Array[float] = [5.0, 10.0, 20.0]  ## км от центра до края карты

var _trail: Array[Vector2] = []  # координаты в плоскости XZ, м
var _since_trail: float = 0.0
var _scale_index: int = 1


func _init() -> void:
	title = "КАРТА"


func _process(delta: float) -> void:
	super._process(delta)
	if aircraft == null:
		return
	_since_trail += delta
	if _since_trail >= TRAIL_INTERVAL:
		_since_trail = 0.0
		var position := aircraft.global_position
		_trail.append(Vector2(position.x, position.z))
		if _trail.size() > TRAIL_LENGTH:
			_trail.pop_front()


func _draw() -> void:
	if aircraft == null:
		return
	var position := Vector2(aircraft.global_position.x, aircraft.global_position.z)
	var forward := -aircraft.global_transform.basis.z
	var heading := atan2(forward.x, -forward.z)
	var range_m: float = SCALES_KM[_scale_index] * 1000.0
	var pixels_per_meter := MAP_HALF_SIZE / range_m

	var frame := Rect2(MAP_CENTER - Vector2.ONE * MAP_HALF_SIZE, Vector2.ONE * MAP_HALF_SIZE * 2.0)
	draw_rect(frame, Color(Palette.GRAPHITE, 0.6))

	# Сетка через километр (или через 5 км на крупных масштабах), повёрнутая вслед за курсом.
	var grid_step := 1000.0 if range_m <= 10000.0 else 5000.0
	var cells := int(range_m * 1.5 / grid_step) + 1
	var base := Vector2(floor(position.x / grid_step), floor(position.y / grid_step)) * grid_step
	for index in range(-cells, cells + 1):
		var line_x := base.x + index * grid_step
		_map_line(Vector2(line_x, position.y - range_m * 1.5), Vector2(line_x, position.y + range_m * 1.5),
				position, heading, pixels_per_meter, frame)
		var line_z := base.y + index * grid_step
		_map_line(Vector2(position.x - range_m * 1.5, line_z), Vector2(position.x + range_m * 1.5, line_z),
				position, heading, pixels_per_meter, frame)

	# След.
	var previous := Vector2.INF
	for point in _trail:
		var screen := _to_screen(point, position, heading, pixels_per_meter)
		if previous != Vector2.INF and frame.has_point(screen) and frame.has_point(previous):
			draw_line(previous, screen, Color(Palette.TURQUOISE, 0.6), 1.5)
		previous = screen

	# Начало координат (центр тестовой площадки).
	var origin_screen := _to_screen(Vector2.ZERO, position, heading, pixels_per_meter)
	if frame.has_point(origin_screen):
		draw_circle(origin_screen, 5.0, Palette.CAUTION)
		_text(origin_screen + Vector2(8.0, 5.0), "БАЗА", HORIZONTAL_ALIGNMENT_LEFT, Palette.CAUTION, 14)

	_draw_route(position, heading, pixels_per_meter, frame)

	# Самолёт всегда в центре и смотрит вверх.
	draw_colored_polygon(PackedVector2Array([
		MAP_CENTER + Vector2(0.0, -12.0), MAP_CENTER + Vector2(8.0, 10.0),
		MAP_CENTER + Vector2(0.0, 5.0), MAP_CENTER + Vector2(-8.0, 10.0)]), Palette.TURQUOISE_BRIGHT)
	draw_rect(frame, Palette.TURQUOISE_DIM, false, 1.5)
	_text(frame.position + Vector2(8.0, 22.0), "СЕВЕР ▲" if absf(heading) < 0.01 else "С  %d°" % roundi(rad_to_deg(-heading)),
			HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 14)
	_text(frame.position + Vector2(frame.size.x - 8.0, 22.0), "%d км" % roundi(SCALES_KM[_scale_index]),
			HORIZONTAL_ALIGNMENT_RIGHT, Palette.TEXT_DIM, 14)
	_text(Vector2(256.0, 62.0), "КУРС %03d°   КМ %.1f" % [posmod(roundi(rad_to_deg(heading)), 360), position.length() / 1000.0],
			HORIZONTAL_ALIGNMENT_CENTER, Palette.TEXT_DIM, 16)


## Контрольные точки: пройденные тусклые, активная жёлтая с линией от самолёта, ждущие контурные.
func _draw_route(position: Vector2, heading: float, pixels_per_meter: float, frame: Rect2) -> void:
	var route := get_tree().get_first_node_in_group(CheckpointRoute.GROUP) as CheckpointRoute
	if route == null:
		return
	for index in route.points.size():
		var point := route.points[index]
		var world := Vector2(point.global_position.x, point.global_position.z)
		var screen := _clamp_to_frame(_to_screen(world, position, heading, pixels_per_meter), frame)
		var radius_px := maxf(point.radius * pixels_per_meter, 5.0)
		match point.state:
			Checkpoint.State.ACTIVE:
				draw_line(MAP_CENTER, screen, Color(Palette.CAUTION, 0.7), 1.5)
				draw_arc(screen, radius_px, 0.0, TAU, 24, Palette.CAUTION, 2.0, true)
				_text(screen + Vector2(radius_px + 4.0, 5.0), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, Palette.CAUTION, 14)
			Checkpoint.State.DONE:
				draw_arc(screen, radius_px, 0.0, TAU, 24, Color(Palette.OK, 0.5), 1.5, true)
			_:
				draw_arc(screen, radius_px, 0.0, TAU, 24, Color(Palette.TURQUOISE, 0.8), 1.5, true)
				_text(screen + Vector2(radius_px + 4.0, 5.0), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 14)


## Точка за краем карты прижимается к рамке по направлению от центра.
func _clamp_to_frame(screen: Vector2, frame: Rect2) -> Vector2:
	if frame.has_point(screen):
		return screen
	var offset := screen - MAP_CENTER
	var factor := MAP_HALF_SIZE / maxf(absf(offset.x), absf(offset.y))
	return MAP_CENTER + offset * factor * 0.97


## Мировая точка (x, z) → точка на карте: самолёт в центре, курс вверх.
func _to_screen(world: Vector2, origin: Vector2, heading: float, pixels_per_meter: float) -> Vector2:
	var relative := (world - origin).rotated(-heading)
	return MAP_CENTER + relative * pixels_per_meter


func _map_line(from: Vector2, to: Vector2, origin: Vector2, heading: float, pixels_per_meter: float, frame: Rect2) -> void:
	var a := _to_screen(from, origin, heading, pixels_per_meter)
	var b := _to_screen(to, origin, heading, pixels_per_meter)
	var inside := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), PackedVector2Array([
			frame.position, frame.position + Vector2(frame.size.x, 0.0), frame.end, frame.position + Vector2(0.0, frame.size.y)]))
	for segment in inside:
		draw_polyline(segment, Color(Palette.TURQUOISE_DIM, 0.45), 1.0)
