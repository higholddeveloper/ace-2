class_name AircraftCard
extends PanelGauge
## Карточка самолёта в левой колонке: силуэт вида сверху из данных самолёта
## (AircraftDefinition.silhouette), подвеска по точкам (снаряд — тонкий силуэт, бомба — толстый;
## выбранный тип зелёный, пустая точка — серая рамка) и подпись «самолёт / режим РЛС».

const DEFAULT_SILHOUETTE := preload("res://data/definitions/aircraft_silhouette.gd")

var _fallback: AircraftSilhouette


func _init() -> void:
	style = Style.CARD


func _draw_content() -> void:
	var inner := inner_rect()
	var center := Vector2(inner.get_center().x, inner.position.y + 118.0)
	var line_color := Palette.TURQUOISE_BRIGHT
	var silhouette := silhouette_of(aircraft.definition)
	silhouette.draw(self, center, 1.0, line_color, Palette.SCREEN, Palette.METAL_DARK)
	_draw_stores(center, silhouette, line_color)

	var radar_text := " / РЛС %s" % aircraft.radar.mode_name() if aircraft.radar != null else ""
	text(Vector2(inner.get_center().x, inner.end.y - 14.0), aircraft.definition.display_name.to_upper() + radar_text,
			HORIZONTAL_ALIGNMENT_CENTER, 17, line_color)


## Силуэт самолёта; если в данных его нет — силуэт по умолчанию.
func silhouette_of(definition: AircraftDefinition) -> AircraftSilhouette:
	if definition.silhouette != null:
		return definition.silhouette
	if _fallback == null:
		_fallback = DEFAULT_SILHOUETTE.new()
	return _fallback


## Подвеска по точкам: снаряд — узкий силуэт, бомба — толстый, выбранный тип — зелёный.
func _draw_stores(center: Vector2, silhouette: AircraftSilhouette, line_color: Color) -> void:
	var weapons := aircraft.weapon_system
	var selected := weapons.selected_weapon()
	var hardpoints := aircraft.definition.hardpoints
	for index in hardpoints.size():
		var position := center + silhouette.store_point(hardpoints[index].position)
		var weapon: WeaponDefinition = weapons.stores[index] if index < weapons.stores.size() else null
		if weapon == null:
			var empty := Rect2(position - Vector2(4.0, 6.0), Vector2(8.0, 12.0))
			draw_rect(empty, Palette.SCREEN)
			draw_rect(empty, Palette.PANEL_BORDER, false, 1.5)
			continue
		var color := Palette.OK if weapon == selected else line_color
		if weapon.is_bomb():
			draw_bomb_top(self, position, color)
		else:
			draw_dart_top(self, position, color)


## Снаряд вид сверху: тонкий корпус носом вверх и оперение.
static func draw_dart_top(canvas: CanvasItem, at: Vector2, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -15.0), at + Vector2(2.5, -10.0), at + Vector2(2.5, 11.0),
			at + Vector2(-2.5, 11.0), at + Vector2(-2.5, -10.0)]), color)
	canvas.draw_line(at + Vector2(-6.0, 12.0), at + Vector2(6.0, 12.0), color, 2.0)


## Бомба вид сверху: толстая капля носом вверх и коробчатый хвост.
static func draw_bomb_top(canvas: CanvasItem, at: Vector2, color: Color) -> void:
	var body := PackedVector2Array()
	for index in 13:
		var angle := PI + PI * index / 12.0
		body.append(at + Vector2(cos(angle) * 6.0, -6.0 + sin(angle) * 6.0))
	body.append(at + Vector2(6.0, 4.0))
	body.append(at + Vector2(2.5, 10.0))
	body.append(at + Vector2(-2.5, 10.0))
	body.append(at + Vector2(-6.0, 4.0))
	canvas.draw_colored_polygon(body, color)
	canvas.draw_rect(Rect2(at + Vector2(-5.0, 10.0), Vector2(10.0, 5.0)), color, false, 1.5)
