class_name AircraftSilhouetteView
extends Control
## Крупный силуэт самолёта вид сверху со штатной подвеской: для ангара и брифинга.
## Силуэт берётся из AircraftDefinition.silhouette и вписывается в размер элемента.

const DEFAULT_SILHOUETTE := preload("res://data/definitions/aircraft_silhouette.gd")
## Охват силуэта при масштабе 1, пикселей: ±HALF_WIDTH по X, TOP…BOTTOM по Y.
const HALF_WIDTH := 112.0
const TOP := -116.0
const BOTTOM := 100.0

var definition: AircraftDefinition:
	set(value):
		definition = value
		queue_redraw()

var _fallback: AircraftSilhouette


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if definition == null:
		return
	var silhouette := definition.silhouette
	if silhouette == null:
		if _fallback == null:
			_fallback = DEFAULT_SILHOUETTE.new()
		silhouette = _fallback
	var fit := minf(size.x / (HALF_WIDTH * 2.0), size.y / (BOTTOM - TOP))
	var center := Vector2(size.x * 0.5, size.y * 0.5 - (TOP + BOTTOM) * 0.5 * fit)
	silhouette.draw(self, center, fit, Palette.TURQUOISE_BRIGHT, Palette.SCREEN, Palette.METAL_DARK)
	var stores := WeaponSystem.default_stores(definition)
	for index in definition.hardpoints.size():
		var at := center + silhouette.store_point(definition.hardpoints[index].position) * fit
		var weapon := stores[index]
		draw_set_transform(at, 0.0, Vector2.ONE * fit)
		if weapon == null:
			draw_rect(Rect2(-4.0, -6.0, 8.0, 12.0), Palette.PANEL_BORDER, false, 1.5)
		elif weapon.is_bomb():
			AircraftCard.draw_bomb_top(self, Vector2.ZERO, Palette.TURQUOISE)
		else:
			AircraftCard.draw_dart_top(self, Vector2.ZERO, Palette.TURQUOISE)
		draw_set_transform(Vector2.ZERO)
