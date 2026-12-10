class_name PanelGauge
extends Control
## Прибор плоской панели кабины. Рисует оправу (металлическую или карточку с бирюзовой
## рамкой), затем содержимое из _draw_content(). Общие функции рисования (текст, шкалы,
## значки) собраны здесь, чтобы приборы выглядели одинаково.

enum Style { NONE, BEZEL, CARD }

const BEZEL_WIDTH := 12.0
const CHAMFER := 18.0

var aircraft: Aircraft
var style: Style = Style.BEZEL

var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	match style:
		Style.BEZEL:
			draw_bezel(Rect2(Vector2.ZERO, size))
		Style.CARD:
			draw_card(Rect2(Vector2.ZERO, size))
	if aircraft != null and aircraft.flight_model != null:
		_draw_content()


## Содержимое прибора; область без оправы — inner_rect().
func _draw_content() -> void:
	pass


func inner_rect() -> Rect2:
	var inset := BEZEL_WIDTH if style == Style.BEZEL else 4.0
	return Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)


# --- Оправы ---

static func chamfer_polygon(rect: Rect2, cut: float) -> PackedVector2Array:
	var p := rect.position
	var e := rect.end
	return PackedVector2Array([
		Vector2(p.x + cut, p.y), Vector2(e.x - cut, p.y), Vector2(e.x, p.y + cut), Vector2(e.x, e.y - cut),
		Vector2(e.x - cut, e.y), Vector2(p.x + cut, e.y), Vector2(p.x, e.y - cut), Vector2(p.x, p.y + cut)])


## Металлическая оправа со скошенными углами и тёмный экран внутри.
func draw_bezel(rect: Rect2) -> void:
	draw_colored_polygon(chamfer_polygon(rect, CHAMFER), Palette.METAL_LIGHT)
	draw_colored_polygon(chamfer_polygon(rect.grow(-3.0), CHAMFER - 1.0), Palette.METAL)
	var inner := rect.grow(-BEZEL_WIDTH)
	draw_colored_polygon(chamfer_polygon(inner.grow(2.0), CHAMFER * 0.6), Palette.METAL_DARK)
	draw_colored_polygon(chamfer_polygon(inner, CHAMFER * 0.55), Palette.SCREEN)


## Карточка левой колонки: тёмная подложка и бирюзовая рамка со скруглёнными углами.
func draw_card(rect: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Palette.SCREEN, 0.85)
	box.border_color = Palette.TURQUOISE
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.anti_aliasing = true
	draw_style_box(box, rect.grow(-1.0))


## Кнопка панели: скруглённый прямоугольник с заливкой и рамкой.
func draw_button(rect: Rect2, fill: Color, border: Color, border_width: int = 2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(10)
	box.anti_aliasing = true
	draw_style_box(box, rect)


# --- Текст и шкалы ---

## Текст с выравниванием относительно точки at (базовая линия).
func text(at: Vector2, value: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		font_size: int = 18, color: Color = Palette.TURQUOISE_BRIGHT) -> void:
	if value.is_empty():
		return
	var width := 600.0
	var origin := at
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			origin.x -= width * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			origin.x -= width
	draw_string(_font, origin, value, align, width, font_size, color)


func text_width(value: String, font_size: int) -> float:
	return _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Полоска запаса: value 0…1.
func bar(rect: Rect2, value: float, color: Color, border: Color = Palette.TEXT) -> void:
	draw_rect(rect, Color(color, 0.15))
	var fill := rect.grow(-3.0)
	fill.size.x *= clampf(value, 0.0, 1.0)
	if fill.size.x > 0.0:
		draw_rect(fill, color)
	draw_rect(rect, border, false, 1.5)


## Полоска из сегментов: последние сегменты шкалы жёлтые, как на эскизе.
func segmented_bar(rect: Rect2, value: float, segments: int, caution_from: int, border: Color = Palette.TEXT) -> void:
	var inner := rect.grow(-3.0)
	var gap := 3.0
	var width := (inner.size.x - gap * (segments - 1)) / segments
	var lit := ceili(clampf(value, 0.0, 1.0) * segments - 0.001)
	for index in segments:
		var cell := Rect2(inner.position + Vector2(index * (width + gap), 0.0), Vector2(width, inner.size.y))
		var color := Palette.CAUTION if index >= caution_from else Palette.OK
		draw_rect(cell, color if index < lit else Color(color, 0.12))
	draw_rect(rect, border, false, 1.5)


# --- Значки ---

func draw_fuel_icon(center: Vector2, color: Color) -> void:
	var body := Rect2(center + Vector2(-11.0, -13.0), Vector2(15.0, 26.0))
	draw_rect(body, color, false, 2.5)
	draw_rect(Rect2(body.position + Vector2(3.0, 4.0), Vector2(9.0, 7.0)), color)
	draw_polyline(PackedVector2Array([center + Vector2(4.0, -6.0), center + Vector2(10.0, -2.0),
			center + Vector2(10.0, 9.0), center + Vector2(13.0, 9.0), center + Vector2(13.0, -8.0)]), color, 2.0, true)


func draw_gear_icon(center: Vector2, color: Color) -> void:
	var teeth := 8
	for index in teeth:
		var angle := TAU * index / teeth
		draw_line(center + Vector2.from_angle(angle) * 9.0, center + Vector2.from_angle(angle) * 15.0, color, 5.0)
	draw_arc(center, 10.0, 0.0, TAU, 24, color, 4.0, true)
	draw_circle(center, 3.5, color)


func draw_check_icon(center: Vector2, scale_factor: float, color: Color) -> void:
	draw_polyline(PackedVector2Array([center + Vector2(-18.0, 0.0) * scale_factor, center + Vector2(-5.0, 13.0) * scale_factor,
			center + Vector2(20.0, -14.0) * scale_factor]), color, 7.0 * scale_factor, true)


func draw_alert_icon(center: Vector2, scale_factor: float, color: Color) -> void:
	var points := PackedVector2Array([center + Vector2(0.0, -20.0) * scale_factor,
			center + Vector2(22.0, 17.0) * scale_factor, center + Vector2(-22.0, 17.0) * scale_factor, center + Vector2(0.0, -20.0) * scale_factor])
	draw_polyline(points, color, 4.0 * scale_factor, true)
	draw_line(center + Vector2(0.0, -8.0) * scale_factor, center + Vector2(0.0, 5.0) * scale_factor, color, 4.0 * scale_factor)
	draw_circle(center + Vector2(0.0, 11.0) * scale_factor, 2.5 * scale_factor, color)


func draw_antenna_icon(center: Vector2, color: Color) -> void:
	draw_circle(center, 4.0, color)
	draw_line(center, center + Vector2(0.0, 20.0), color, 3.0)
	# Волны по обе стороны от мачты.
	for radius: float in [11.0, 19.0]:
		draw_arc(center, radius, deg_to_rad(-40.0), deg_to_rad(40.0), 12, color, 2.5, true)
		draw_arc(center, radius, deg_to_rad(140.0), deg_to_rad(220.0), 12, color, 2.5, true)


func draw_orbit_icon(center: Vector2, color: Color) -> void:
	draw_arc(center, 24.0, 0.0, TAU, 40, color, 3.0, true)
	# Кольцо орбиты: эллипс, наклонённый на −20°.
	var ring := PackedVector2Array()
	for index in 41:
		var angle := TAU * index / 40.0
		ring.append(center + Vector2(cos(angle) * 40.0, sin(angle) * 13.0).rotated(deg_to_rad(-20.0)))
	draw_polyline(ring, color, 3.0, true)
	draw_circle(center + Vector2(cos(0.9) * 40.0, sin(0.9) * 13.0).rotated(deg_to_rad(-20.0)), 6.0, color)


## Метка-«булавка» на карте: острие в точке at.
func draw_pin(at: Vector2, color: Color) -> void:
	var head := at + Vector2(0.0, -17.0)
	draw_colored_polygon(PackedVector2Array([at, head + Vector2(-7.0, 3.0), head + Vector2(7.0, 3.0)]), color)
	draw_circle(head, 8.0, color)
	draw_circle(head, 3.0, Palette.SCREEN)
