@tool
class_name GridBackground
extends Control
## Графитовый фон с тонкой бирюзовой сеткой — общий фон экранов меню.

@export var cell_size: int = 48:
	set(value):
		cell_size = maxi(value, 8)
		queue_redraw()
@export var major_every: int = 4:
	set(value):
		major_every = maxi(value, 1)
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BG_DEEP)
	var minor := Color(Palette.TURQUOISE, 0.035)
	var major := Color(Palette.TURQUOISE, 0.08)

	var index := 0
	var x := 0.0
	while x <= size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), major if index % major_every == 0 else minor)
		x += cell_size
		index += 1

	index = 0
	var y := 0.0
	while y <= size.y:
		draw_line(Vector2(0.0, y), Vector2(size.x, y), major if index % major_every == 0 else minor)
		y += cell_size
		index += 1
