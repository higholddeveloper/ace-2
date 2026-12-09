class_name MfdPage
extends Control
## Базовый класс страницы многофункционального дисплея. Страница рисует себя в _draw()
## и читает состояние самолёта; о соседних страницах она не знает, поэтому новую страницу
## можно добавить, не трогая остальные. Область рисования — квадрат MfdScreen.SIZE.

const SIZE := 512.0
const FONT_SIZE := 20

var aircraft: Aircraft
var title: String = "СТРАНИЦА"
var _font: Font


func _ready() -> void:
	_font = get_theme_default_font()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _text(at: Vector2, text: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		color: Color = Palette.TURQUOISE_BRIGHT, font_size: int = FONT_SIZE) -> void:
	var width := 400.0
	var origin := at
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			origin.x -= width * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			origin.x -= width
	draw_string(_font, origin, text, align, width, font_size, color)


## Горизонтальная шкала с подписью: value от 0 до 1.
func _bar(at: Vector2, width: float, label: String, value: float, text: String, color: Color) -> void:
	_text(at, label, HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM)
	var track := Rect2(at + Vector2(150.0, -16.0), Vector2(width, 14.0))
	draw_rect(track, Color(color, 0.2))
	draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(value, 0.0, 1.0), track.size.y)), color)
	draw_rect(track, Color(color, 0.7), false, 1.0)
	_text(track.position + Vector2(track.size.x + 10.0, 14.0), text)
