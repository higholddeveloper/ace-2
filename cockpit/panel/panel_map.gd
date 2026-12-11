class_name PanelMap
extends PanelGauge
## Полётная карта вместо компаса: вид сверху, север вверх. Показывает самолёт игрока (стрелка
## по курсу), зоны мишеней (активные — пурпурные, отработанные — тусклые), охраняемый объект
## (синий круг со щитом), точку назначения ведомого (зелёный флажок), ведомого (синяя стрелка),
## маршрут контрольных точек и контакты радара с линиями курса.
## Масштаб подбирается сам, чтобы в кадр вошли все зоны, маршрут, контакты и самолёт; сетка —
## шагом масштаба. Над картой — курс цифрами (то, что раньше давал компас).

const HEADER_HEIGHT := 36.0
const FOOTER_HEIGHT := 30.0
## Шаги сетки, м: берётся наименьший, при котором половина карты укладывается в MAX_CELLS шагов.
const GRID_STEPS: Array[float] = [1000.0, 2000.0, 5000.0, 10000.0, 20000.0, 50000.0]
const MAX_CELLS := 3.0
const MIN_HALF_EXTENT := 4000.0  ## м, самый крупный масштаб: половина стороны карты
const MARGIN := 0.12  ## запас вокруг содержимого, доля размера
const CONTACT_COLOR := Palette.NAV_BLUE
const COURSE_LOOKAHEAD := 60.0  ## с: длина линии курса у контакта радара
const COURSE_MAX_PX := 40.0

## Текущая половина стороны карты, м. Меняется с запасом, чтобы масштаб не дёргался.
var half_extent: float = 0.0
var grid_step: float = 1000.0
var map_center: Vector2 = Vector2.ZERO  ## мировые x, z


func _draw_content() -> void:
	var inner := inner_rect()
	var heading := _heading_deg()
	text(Vector2(inner.position.x + 14.0, inner.position.y + 26.0), "КАРТА", HORIZONTAL_ALIGNMENT_LEFT, 17, Palette.TEXT)
	text(Vector2(inner.end.x - 14.0, inner.position.y + 27.0), "КУРС %03d" % posmod(roundi(heading), 360),
			HORIZONTAL_ALIGNMENT_RIGHT, 21, Color.WHITE)

	var side := minf(inner.size.x - 12.0, inner.size.y - HEADER_HEIGHT - FOOTER_HEIGHT)
	var square := Rect2(Vector2(inner.get_center().x - side * 0.5, inner.position.y + HEADER_HEIGHT), Vector2(side, side))
	draw_rect(square, Color(Palette.BG_DEEP, 0.9))

	var zones := _zones()
	var route := get_tree().get_first_node_in_group(CheckpointRoute.GROUP) as CheckpointRoute
	update_view(zones, route)

	_draw_grid(square)
	for zone in zones:
		_draw_zone(square, zone)
	_draw_route(square, route)
	_draw_contacts(square)
	_draw_friendlies(square)
	_draw_aircraft(square, heading)
	draw_rect(square, Color(Palette.TURQUOISE, 0.6), false, 1.5)
	text(Vector2(square.get_center().x, square.position.y + 18.0), "С", HORIZONTAL_ALIGNMENT_CENTER, 16, Palette.TURQUOISE_BRIGHT)

	var scale_text := "СЕТКА %s КМ" % _km_text(grid_step)
	text(Vector2(inner.position.x + 14.0, inner.end.y - 9.0), scale_text, HORIZONTAL_ALIGNMENT_LEFT, 17, Palette.TEXT)


## Пересчитывает центр и масштаб по зонам, маршруту, контактам радара и самолёту. Масштаб растёт сразу, когда
## содержимое не помещается, и уменьшается, только когда оно занимает меньше половины карты.
func update_view(zones: Array[MapZone], route: CheckpointRoute) -> void:
	var points := PackedVector2Array([_flat(aircraft.global_position)])
	for zone in zones:
		points.append(zone.center - Vector2.ONE * zone.radius)
		points.append(zone.center + Vector2.ONE * zone.radius)
	if route != null:
		for point in route.points:
			points.append(_flat(point.global_position))
	for friend in _friendlies():
		points.append(_flat(friend.global_position))
	# Контакты радара тоже в кадре: при перехвате видно, откуда и куда идёт группа.
	if aircraft.radar != null:
		for contact in aircraft.radar.contacts:
			points.append(_flat(contact.estimated_position(aircraft.radar.time)))
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	map_center = (low + high) * 0.5
	var needed := maxf(maxf(high.x - low.x, high.y - low.y) * 0.5 * (1.0 + MARGIN), MIN_HALF_EXTENT)
	if needed > half_extent or needed < half_extent * 0.5:
		grid_step = step_for(needed)
		half_extent = ceilf(needed / grid_step) * grid_step


## Шаг сетки для половины стороны карты half, м.
static func step_for(half: float) -> float:
	for step in GRID_STEPS:
		if half / step <= MAX_CELLS:
			return step
	return GRID_STEPS[GRID_STEPS.size() - 1]


## Точка карты для мировой точки (x, z) внутри квадрата square.
func to_map(square: Rect2, world: Vector2) -> Vector2:
	return square.get_center() + (world - map_center) / half_extent * (square.size.x * 0.5)


func _draw_grid(square: Rect2) -> void:
	var color := Color(Palette.TURQUOISE, 0.16)
	var first := Vector2(ceilf((map_center.x - half_extent) / grid_step), ceilf((map_center.y - half_extent) / grid_step)) * grid_step
	var x := first.x
	while x < map_center.x + half_extent:
		var at := to_map(square, Vector2(x, map_center.y)).x
		draw_line(Vector2(at, square.position.y), Vector2(at, square.end.y), color, 1.0)
		x += grid_step
	var y := first.y
	while y < map_center.y + half_extent:
		var at := to_map(square, Vector2(map_center.x, y)).y
		draw_line(Vector2(square.position.x, at), Vector2(square.end.x, at), color, 1.0)
		y += grid_step


func _draw_zone(square: Rect2, zone: MapZone) -> void:
	var at := to_map(square, zone.center)
	var radius := zone.radius / half_extent * square.size.x * 0.5
	if zone.kind == MapZone.Kind.PROTECTED:
		# Свой объект: синий круг и щит постоянного размера в центре.
		draw_circle(at, radius, Color(Palette.NAV_BLUE, 0.16))
		draw_arc(at, radius, 0.0, TAU, 48, Palette.NAV_BLUE, 2.0, true)
		var shield := PackedVector2Array([at + Vector2(-6.0, -7.0), at + Vector2(6.0, -7.0), at + Vector2(6.0, 1.0),
				at + Vector2(0.0, 8.0), at + Vector2(-6.0, 1.0), at + Vector2(-6.0, -7.0)])
		draw_colored_polygon(shield, Palette.NAV_BLUE)
		draw_polyline(shield, Palette.OUTLINE, 1.5, true)
		return
	if zone.kind == MapZone.Kind.DESTINATION:
		# Точка назначения ведомого: зелёный круг с флажком.
		draw_circle(at, radius, Color(Palette.OK, 0.14))
		draw_arc(at, radius, 0.0, TAU, 48, Palette.OK, 2.0, true)
		draw_line(at + Vector2(-3.0, 8.0), at + Vector2(-3.0, -9.0), Palette.OK, 2.0, true)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-3.0, -9.0), at + Vector2(8.0, -5.0),
				at + Vector2(-3.0, -1.0)]), Palette.OK)
		return
	if zone.kind == MapZone.Kind.POINT:
		# Наземная мишень: ромб постоянного размера, отработанная — серый с галочкой.
		var half := 7.0
		var diamond := PackedVector2Array([at + Vector2(0.0, -half), at + Vector2(half, 0.0), at + Vector2(0.0, half),
				at + Vector2(-half, 0.0), at + Vector2(0.0, -half)])
		if zone.is_active():
			draw_colored_polygon(diamond, Color(Palette.TARGET, 0.35))
			draw_polyline(diamond, Palette.TARGET, 2.0, true)
		else:
			draw_polyline(diamond, Color(Palette.TEXT_DIM, 0.7), 1.5, true)
			draw_check_icon(at, 0.4, Palette.OK)
		return
	if zone.is_active():
		draw_circle(at, radius, Color(Palette.TARGET, 0.14))
		draw_arc(at, radius, 0.0, TAU, 48, Palette.TARGET, 2.0, true)
		draw_line(at + Vector2(-5.0, 0.0), at + Vector2(5.0, 0.0), Palette.TARGET, 2.0)
		draw_line(at + Vector2(0.0, -5.0), at + Vector2(0.0, 5.0), Palette.TARGET, 2.0)
	else:
		draw_arc(at, radius, 0.0, TAU, 48, Color(Palette.TEXT_DIM, 0.7), 1.5, true)
		draw_check_icon(at, 0.45, Palette.OK)


func _draw_route(square: Rect2, route: CheckpointRoute) -> void:
	if route == null or route.points.is_empty():
		return
	var line := PackedVector2Array()
	for point in route.points:
		line.append(to_map(square, _flat(point.global_position)))
	if line.size() > 1:
		draw_polyline(line, Color(Palette.OK, 0.3), 1.5, true)
	for index in route.points.size():
		var point := route.points[index]
		match point.state:
			Checkpoint.State.ACTIVE:
				draw_pin(line[index], Palette.OK)
			Checkpoint.State.DONE:
				draw_arc(line[index], 4.0, 0.0, TAU, 12, Color(Palette.OK, 0.35), 1.5, true)
			_:
				draw_arc(line[index], 4.0, 0.0, TAU, 12, Color(Palette.OK, 0.8), 2.0, true)


func _draw_contacts(square: Rect2) -> void:
	var radar := aircraft.radar
	if radar == null:
		return
	var weapons := aircraft.weapon_system
	for contact in radar.contacts:
		var at := to_map(square, _flat(contact.estimated_position(radar.time)))
		if not square.grow(-2.0).has_point(at):
			continue
		# Линия курса: куда контакт долетит за минуту, — видно, к чему идёт группа.
		var ahead := Vector2(contact.velocity.x, contact.velocity.z) * COURSE_LOOKAHEAD
		if ahead.length() > 1.0:
			var tip := to_map(square, _flat(contact.estimated_position(radar.time)) + ahead)
			draw_line(at, at + (tip - at).limit_length(COURSE_MAX_PX), Color(CONTACT_COLOR, 0.6), 1.5, true)
		if weapons != null and contact.target == weapons.designated:
			var color := Palette.OK if weapons.locked else Palette.CAUTION
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -7.0), at + Vector2(7.0, 0.0),
					at + Vector2(0.0, 7.0), at + Vector2(-7.0, 0.0)]), color)
		else:
			var fade := 1.0 - clampf(contact.age(radar.time) / radar.definition.contact_memory, 0.0, 1.0)
			draw_circle(at, 4.0, Color(CONTACT_COLOR, 0.35 + 0.65 * fade))


## Свои самолёты под AI (ведомый): синие стрелки по курсу.
func _draw_friendlies(square: Rect2) -> void:
	for friend in _friendlies():
		var at := to_map(square, _flat(friend.global_position))
		if not square.grow(-2.0).has_point(at):
			continue
		var forward := -friend.global_transform.basis.z
		var angle := atan2(forward.x, -forward.z)
		var shape := PackedVector2Array()
		for point: Vector2 in [Vector2(0.0, -10.0), Vector2(7.0, 8.0), Vector2(0.0, 3.0), Vector2(-7.0, 8.0)]:
			shape.append(at + point.rotated(angle))
		var outline := shape.duplicate()
		outline.append(shape[0])
		draw_polyline(outline, Palette.OUTLINE, 3.0, true)
		draw_colored_polygon(shape, Palette.NAV_BLUE)


func _friendlies() -> Array[Aircraft]:
	var list: Array[Aircraft] = []
	if not is_inside_tree():
		return list
	for node in get_tree().get_nodes_in_group(Aircraft.FRIENDLY_GROUP):
		var friend := node as Aircraft
		if friend != null and friend != aircraft and friend.alive:
			list.append(friend)
	return list


## Стрелка самолёта, повёрнутая по курсу (0° — север, вверх).
func _draw_aircraft(square: Rect2, heading: float) -> void:
	var at := to_map(square, _flat(aircraft.global_position))
	var angle := deg_to_rad(heading)
	var shape := PackedVector2Array()
	for point: Vector2 in [Vector2(0.0, -12.0), Vector2(8.0, 9.0), Vector2(0.0, 4.0), Vector2(-8.0, 9.0)]:
		shape.append(at + point.rotated(angle))
	var outline := shape.duplicate()
	outline.append(shape[0])
	draw_polyline(outline, Palette.OUTLINE, 4.0, true)
	draw_colored_polygon(shape, Palette.TURQUOISE_BRIGHT if aircraft.alive else Palette.DANGER)


func _zones() -> Array[MapZone]:
	var stage := get_tree().get_first_node_in_group(FlightStage.GROUP) as FlightStage
	if stage == null:
		var none: Array[MapZone] = []
		return none
	return stage.map_zones()


func _heading_deg() -> float:
	var forward := -aircraft.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


static func _km_text(meters: float) -> String:
	return "%d" % roundi(meters / 1000.0)
