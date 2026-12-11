class_name AircraftCard
extends PanelGauge
## Карточка самолёта в левой колонке: силуэт вида сверху, подвеска по точкам (снаряд — тонкий
## силуэт, бомба — толстый; выбранный тип зелёный, пустая точка — серая рамка) и подпись
## «самолёт / режим РЛС».
## Силуэт пока один на все самолёты: свой двухдвигательный истребитель — два разнесённых
## двигателя, два киля, наплывы крыла у кабины. Когда самолётов станет несколько, силуэт
## переедет в данные самолёта.

const PIXELS_PER_METER := 18.0
const LINE_WIDTH := 2.0

## Половина силуэта (правая, x ≥ 0), нос вверх; левая получается зеркалом.
## Фюзеляж с наплывом и крылом одним контуром: нос, кабина, наплыв, передняя кромка крыла,
## законцовка, задняя кромка, гондола двигателя, сопло.
const BODY_HALF: Array[Vector2] = [
	Vector2(0, -100), Vector2(4, -90), Vector2(7, -76), Vector2(9, -62),
	Vector2(12, -50), Vector2(19, -34), Vector2(28, -16),
	Vector2(92, 18), Vector2(94, 22), Vector2(94, 31),
	Vector2(36, 34), Vector2(31, 38), Vector2(31, 64), Vector2(27, 70),
	Vector2(15, 70), Vector2(13, 62), Vector2(6, 56), Vector2(0, 58),
]
## Стабилизатор (правый).
const STABILIZER: Array[Vector2] = [Vector2(31, 46), Vector2(64, 62), Vector2(66, 72), Vector2(31, 70)]
## Киль вид сверху — тонкая полоска на гондоле (правый), чуть развален наружу.
const FIN: Array[Vector2] = [Vector2(23, 30), Vector2(26, 30), Vector2(29, 64), Vector2(26, 64)]
## Воздухозаборник под наплывом (правый).
const INTAKE: Array[Vector2] = [Vector2(12, -31), Vector2(20, -31), Vector2(23, -24), Vector2(12, -24)]


func _init() -> void:
	style = Style.CARD


func _draw_content() -> void:
	var inner := inner_rect()
	var center := Vector2(inner.get_center().x, inner.position.y + 118.0)
	var line_color := Palette.TURQUOISE_BRIGHT

	_draw_shape(_mirrored(BODY_HALF), center, Palette.SCREEN, line_color)
	for side: float in [-1.0, 1.0]:
		_draw_shape(_side(STABILIZER, side), center, Palette.SCREEN, line_color)
		_draw_shape(_side(INTAKE, side), center, Palette.METAL_DARK, Color(line_color, 0.7))
		_draw_shape(_side(FIN, side), center, line_color, line_color)
		# Срез сопла и линия гондолы вдоль фюзеляжа.
		draw_arc(center + Vector2(side * 21.0, 70.0), 6.0, 0.0, PI, 12, Color(line_color, 0.8), 1.5, true)
		draw_line(center + Vector2(side * 13.0, -24.0), center + Vector2(side * 13.0, 60.0), Color(line_color, 0.45), 1.5, true)
		# Механизация на задней кромке.
		draw_line(center + Vector2(side * 40.0, 33.0), center + Vector2(side * 80.0, 31.0), Color(line_color, 0.45), 1.5, true)
	# Фонарь кабины.
	var canopy := PackedVector2Array()
	for index in 25:
		var angle := TAU * index / 24.0
		canopy.append(center + Vector2(cos(angle) * 5.0, -64.0 + sin(angle) * 13.0))
	draw_colored_polygon(canopy, Color(line_color, 0.35))
	draw_polyline(canopy, line_color, 1.5, true)

	# Выноски по бокам, как на эскизе.
	var callout := Color(line_color, 0.55)
	for side: float in [-1.0, 1.0]:
		draw_line(center + Vector2(side * 9.0, -80.0), center + Vector2(side * 62.0, -80.0), callout, 1.5)
		draw_line(center + Vector2(side * 62.0, -80.0), center + Vector2(side * 70.0, -88.0), callout, 1.5)
		draw_line(center + Vector2(side * 64.0, 66.0), center + Vector2(side * 100.0, 66.0), callout, 1.5)

	_draw_stores(center, line_color)

	var radar_text := " / РЛС %s" % aircraft.radar.mode_name() if aircraft.radar != null else ""
	text(Vector2(inner.get_center().x, inner.end.y - 14.0), aircraft.definition.display_name.to_upper() + radar_text,
			HORIZONTAL_ALIGNMENT_CENTER, 17, line_color)


## Подвеска по точкам: снаряд — узкий силуэт, бомба — толстый, выбранный тип — зелёный.
func _draw_stores(center: Vector2, line_color: Color) -> void:
	var weapons := aircraft.weapon_system
	var selected := weapons.selected_weapon()
	var hardpoints := aircraft.definition.hardpoints
	for index in hardpoints.size():
		var position := center + Vector2(hardpoints[index].position.x * PIXELS_PER_METER, 14.0 + hardpoints[index].position.z * 8.0)
		var weapon: WeaponDefinition = weapons.stores[index] if index < weapons.stores.size() else null
		if weapon == null:
			var empty := Rect2(position - Vector2(4.0, 6.0), Vector2(8.0, 12.0))
			draw_rect(empty, Palette.SCREEN)
			draw_rect(empty, Palette.PANEL_BORDER, false, 1.5)
			continue
		var color := Palette.OK if weapon == selected else line_color
		if weapon.is_bomb():
			_draw_bomb_top(position, color)
		else:
			_draw_dart_top(position, color)


## Снаряд вид сверху: тонкий корпус носом вверх и оперение.
func _draw_dart_top(at: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -15.0), at + Vector2(2.5, -10.0), at + Vector2(2.5, 11.0),
			at + Vector2(-2.5, 11.0), at + Vector2(-2.5, -10.0)]), color)
	draw_line(at + Vector2(-6.0, 12.0), at + Vector2(6.0, 12.0), color, 2.0)


## Бомба вид сверху: толстая капля носом вверх и коробчатый хвост.
func _draw_bomb_top(at: Vector2, color: Color) -> void:
	var body := PackedVector2Array()
	for index in 13:
		var angle := PI + PI * index / 12.0
		body.append(at + Vector2(cos(angle) * 6.0, -6.0 + sin(angle) * 6.0))
	body.append(at + Vector2(6.0, 4.0))
	body.append(at + Vector2(2.5, 10.0))
	body.append(at + Vector2(-2.5, 10.0))
	body.append(at + Vector2(-6.0, 4.0))
	draw_colored_polygon(body, color)
	draw_rect(Rect2(at + Vector2(-5.0, 10.0), Vector2(10.0, 5.0)), color, false, 1.5)


func _draw_shape(points: PackedVector2Array, center: Vector2, fill: Color, outline: Color) -> void:
	var shifted := PackedVector2Array()
	for point in points:
		shifted.append(center + point)
	draw_colored_polygon(shifted, fill)
	shifted.append(shifted[0])
	draw_polyline(shifted, outline, LINE_WIDTH, true)


## Полный контур из правой половины: правая сверху вниз, затем левая снизу вверх.
static func _mirrored(half: Array[Vector2]) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in half:
		points.append(point)
	for index in range(half.size() - 1, -1, -1):
		var point := half[index]
		if point.x != 0.0:
			points.append(Vector2(-point.x, point.y))
	return points


static func _side(shape: Array[Vector2], side: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in shape:
		points.append(Vector2(point.x * side, point.y))
	return points
