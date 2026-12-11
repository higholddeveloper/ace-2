class_name AircraftSilhouette
extends Resource
## Силуэт самолёта вид сверху для карточки на панели и для ангара. Координаты в пикселях
## при масштабе 1, нос вверх (−Y), центр — около середины крыла; самолёт вписывается
## примерно в ±105 по X и −110…+95 по Y. Половинные контуры задают правую сторону (x ≥ 0),
## левая получается зеркалом. Значения по умолчанию — силуэт Striker S1.

## Фюзеляж с наплывом, крылом и гондолами одним контуром, сверху вниз до оси.
@export var body_half: PackedVector2Array = PackedVector2Array([
	Vector2(0, -100), Vector2(4, -90), Vector2(7, -76), Vector2(9, -62),
	Vector2(12, -50), Vector2(19, -34), Vector2(28, -16),
	Vector2(92, 18), Vector2(94, 22), Vector2(94, 31),
	Vector2(36, 34), Vector2(31, 38), Vector2(31, 64), Vector2(27, 70),
	Vector2(15, 70), Vector2(13, 62), Vector2(6, 56), Vector2(0, 58),
])
## Правый стабилизатор; пусто — нет.
@export var stabilizer_half: PackedVector2Array = PackedVector2Array([
	Vector2(31, 46), Vector2(64, 62), Vector2(66, 72), Vector2(31, 70),
])
## Правый киль (вид сверху — тонкая полоска); пусто — нет.
@export var fin_half: PackedVector2Array = PackedVector2Array([
	Vector2(23, 30), Vector2(26, 30), Vector2(29, 64), Vector2(26, 64),
])
## Киль по оси (одиночный), не зеркалится; пусто — нет.
@export var center_fin: PackedVector2Array = PackedVector2Array()
## Правый воздухозаборник; пусто — не виден сверху.
@export var intake_half: PackedVector2Array = PackedVector2Array([
	Vector2(12, -31), Vector2(20, -31), Vector2(23, -24), Vector2(12, -24),
])
## Срезы сопел: точки (x, y); точка с x > 0 зеркалится, с x = 0 — одно сопло по оси.
@export var nozzles: PackedVector2Array = PackedVector2Array([Vector2(21, 70)])
@export var nozzle_radius: float = 6.0
## Фонарь: центр по Y, полуширина, полудлина.
@export var canopy: Vector3 = Vector3(-64, 5, 13)
## Линии деталей правой стороны парами точек (зеркалятся): гондолы, механизация, пилоны.
@export var detail_lines: PackedVector2Array = PackedVector2Array([
	Vector2(13, -24), Vector2(13, 60),
	Vector2(40, 33), Vector2(80, 31),
])
## Перевод положения точки подвески (м) в пиксели: X по размаху, Y — по продольной оси.
@export var store_scale: Vector2 = Vector2(18.0, 8.0)
@export var store_offset_y: float = 14.0


## Точка подвески на силуэте относительно центра (масштаб 1).
func store_point(hardpoint_position: Vector3) -> Vector2:
	return Vector2(hardpoint_position.x * store_scale.x, store_offset_y + hardpoint_position.z * store_scale.y)


## Рисует силуэт на canvas: center — центр, size_scale — масштаб, line — цвет контура,
## fill — заливка корпуса, dark — заливка воздухозаборников.
func draw(canvas: CanvasItem, center: Vector2, size_scale: float, line: Color, fill: Color, dark: Color) -> void:
	var width := maxf(1.5, 2.0 * size_scale)
	_shape(canvas, mirrored(body_half), center, size_scale, fill, line, width)
	for side: float in [-1.0, 1.0]:
		if not stabilizer_half.is_empty():
			_shape(canvas, _side(stabilizer_half, side), center, size_scale, fill, line, width)
		if not intake_half.is_empty():
			_shape(canvas, _side(intake_half, side), center, size_scale, dark, Color(line, 0.7), width)
		if not fin_half.is_empty():
			_shape(canvas, _side(fin_half, side), center, size_scale, line, line, width)
		for index in range(0, detail_lines.size() - 1, 2):
			canvas.draw_line(center + Vector2(detail_lines[index].x * side, detail_lines[index].y) * size_scale,
					center + Vector2(detail_lines[index + 1].x * side, detail_lines[index + 1].y) * size_scale,
					Color(line, 0.45), maxf(1.0, 1.5 * size_scale), true)
	if not center_fin.is_empty():
		_shape(canvas, center_fin, center, size_scale, line, line, width)
	for nozzle in nozzles:
		for side: float in ([1.0] if is_zero_approx(nozzle.x) else [-1.0, 1.0]):
			canvas.draw_arc(center + Vector2(nozzle.x * side, nozzle.y) * size_scale, nozzle_radius * size_scale, 0.0, PI, 12,
					Color(line, 0.8), maxf(1.0, 1.5 * size_scale), true)
	var glass := PackedVector2Array()
	for index in 25:
		var angle := TAU * index / 24.0
		glass.append(center + Vector2(cos(angle) * canopy.y, canopy.x + sin(angle) * canopy.z) * size_scale)
	canvas.draw_colored_polygon(glass, Color(line, 0.35))
	canvas.draw_polyline(glass, line, maxf(1.0, 1.5 * size_scale), true)


## Полный контур из правой половины: правая сверху вниз, затем левая снизу вверх.
static func mirrored(half: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array(half)
	for index in range(half.size() - 1, -1, -1):
		var point := half[index]
		if not is_zero_approx(point.x):
			points.append(Vector2(-point.x, point.y))
	return points


static func _side(shape: PackedVector2Array, side: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in shape:
		points.append(Vector2(point.x * side, point.y))
	return points


static func _shape(canvas: CanvasItem, points: PackedVector2Array, center: Vector2, size_scale: float,
		fill: Color, outline: Color, width: float) -> void:
	var shifted := PackedVector2Array()
	for point in points:
		shifted.append(center + point * size_scale)
	if shifted.size() >= 3:
		canvas.draw_colored_polygon(shifted, fill)
	shifted.append(shifted[0])
	canvas.draw_polyline(shifted, outline, width, true)
