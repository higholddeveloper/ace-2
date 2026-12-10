class_name PanelFrame
extends Control
## Неподвижная часть панели: фон, верхняя полоса, рама фонаря со стойками. Стёкла остаются
## прозрачными, сквозь них видна 3D-сцена. Координаты — в макете 1920×1080 (CockpitPanel).
## Фон собран из простых многоугольников вокруг стёкол: многоугольник с дыркой Godot
## не заливает.

## Фонарь целиком: от верхней полосы до ряда приборов.
const CANOPY := Rect2(310.0, 90.0, 1604.0, 478.0)
const GLASS_TOP := 102.0
const MAIN_BOTTOM := 562.0
const SIDE_BOTTOM := 528.0

## Главное стекло (обход по часовой стрелке).
const MAIN_GLASS: Array[Vector2] = [
	Vector2(530.0, 102.0), Vector2(1636.0, 102.0), Vector2(1688.0, 146.0),
	Vector2(1796.0, 562.0), Vector2(412.0, 562.0), Vector2(508.0, 132.0)]
const LEFT_GLASS: Array[Vector2] = [
	Vector2(316.0, 102.0), Vector2(452.0, 102.0), Vector2(352.0, 528.0), Vector2(316.0, 528.0)]
const RIGHT_GLASS: Array[Vector2] = [
	Vector2(1736.0, 102.0), Vector2(1908.0, 102.0), Vector2(1908.0, 528.0), Vector2(1854.0, 528.0)]
const LEFT_PILLAR: Array[Vector2] = [
	Vector2(452.0, 102.0), Vector2(530.0, 102.0), Vector2(508.0, 132.0), Vector2(412.0, 562.0), Vector2(352.0, 528.0)]
const RIGHT_PILLAR: Array[Vector2] = [
	Vector2(1636.0, 102.0), Vector2(1736.0, 102.0), Vector2(1854.0, 528.0), Vector2(1796.0, 562.0), Vector2(1688.0, 146.0)]
const LEFT_SILL: Array[Vector2] = [
	Vector2(310.0, 102.0), Vector2(316.0, 102.0), Vector2(316.0, 528.0), Vector2(352.0, 528.0),
	Vector2(412.0, 562.0), Vector2(412.0, 568.0), Vector2(310.0, 568.0)]
const RIGHT_SILL: Array[Vector2] = [
	Vector2(1908.0, 102.0), Vector2(1914.0, 102.0), Vector2(1914.0, 568.0), Vector2(1796.0, 568.0),
	Vector2(1796.0, 562.0), Vector2(1854.0, 528.0), Vector2(1908.0, 528.0)]

const TOP_BAR := Rect2(306.0, 10.0, 1604.0, 70.0)
const SIDEBAR_WIDTH := 300.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var bg := Palette.PANEL_BG
	# Всё, что вне фонаря: левая колонка, полоса сверху, низ с приборами, узкий край справа.
	draw_rect(Rect2(0.0, 0.0, CANOPY.position.x, full.size.y), bg)
	draw_rect(Rect2(CANOPY.position.x, 0.0, full.size.x - CANOPY.position.x, CANOPY.position.y), bg)
	draw_rect(Rect2(CANOPY.position.x, CANOPY.end.y, full.size.x - CANOPY.position.x, full.size.y - CANOPY.end.y), bg)
	draw_rect(Rect2(CANOPY.end.x, CANOPY.position.y, full.size.x - CANOPY.end.x, CANOPY.size.y), bg)
	# Внутри фонаря: перемычка сверху, подоконники, нижний край главного стекла.
	draw_rect(Rect2(CANOPY.position.x, CANOPY.position.y, CANOPY.size.x, GLASS_TOP - CANOPY.position.y), Palette.METAL_DARK)
	draw_rect(Rect2(412.0, MAIN_BOTTOM, 1384.0, CANOPY.end.y - MAIN_BOTTOM), Palette.METAL_DARK)
	_fill(LEFT_SILL, Palette.METAL_DARK)
	_fill(RIGHT_SILL, Palette.METAL_DARK)

	# Стойки: металл с подсветкой по краям.
	for pillar: Array[Vector2] in [LEFT_PILLAR, RIGHT_PILLAR]:
		_fill(pillar, Palette.METAL)
		_outline(pillar, Palette.METAL_LIGHT, 2.0)
	_outline(LEFT_GLASS, Palette.METAL_LIGHT, 2.0)
	_outline(RIGHT_GLASS, Palette.METAL_LIGHT, 2.0)
	# Кромка главного стекла светится бирюзой.
	_outline(MAIN_GLASS, Color(Palette.TURQUOISE, 0.25), 7.0)
	_outline(MAIN_GLASS, Palette.TURQUOISE_BRIGHT, 2.0)

	# Верхняя полоса и разделитель левой колонки.
	draw_rect(TOP_BAR, Palette.SCREEN)
	draw_rect(TOP_BAR, Palette.METAL, false, 2.0)
	draw_line(Vector2(SIDEBAR_WIDTH, 0.0), Vector2(SIDEBAR_WIDTH, full.size.y), Palette.METAL_DARK, 3.0)


func _fill(points: Array[Vector2], color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)


func _outline(points: Array[Vector2], color: Color, width: float) -> void:
	var closed := PackedVector2Array(points)
	closed.append(points[0])
	draw_polyline(closed, color, width, true)
