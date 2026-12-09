class_name MfdScreen
extends Control
## Экран многофункционального дисплея: рамка, заголовок активной страницы и список страниц
## внизу. Страницы — наследники MfdPage; экран создаёт их из переданных скриптов
## и переключает по кругу.

var _pages: Array[MfdPage] = []
var _current: int = 0
var _font: Font


func setup(owner_aircraft: Aircraft, page_scripts: Array[Script]) -> void:
	custom_minimum_size = Vector2(MfdPage.SIZE, MfdPage.SIZE)
	size = custom_minimum_size
	for script in page_scripts:
		var page := script.new() as MfdPage
		page.aircraft = owner_aircraft
		page.size = Vector2(MfdPage.SIZE, MfdPage.SIZE)
		page.visible = false
		add_child(page)
		_pages.append(page)
	_select(0)


func next_page() -> void:
	if not _pages.is_empty():
		_select((_current + 1) % _pages.size())


func _ready() -> void:
	_font = get_theme_default_font()


func _process(_delta: float) -> void:
	queue_redraw()


func _select(index: int) -> void:
	_current = index
	for i in _pages.size():
		_pages[i].visible = i == index


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BG_DEEP)
	draw_rect(Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)), Palette.TURQUOISE_DIM, false, 2.0)
	if _pages.is_empty():
		return
	draw_string(_font, Vector2(0.0, 32.0), _pages[_current].title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Palette.TURQUOISE_BRIGHT)
	draw_line(Vector2(12.0, 44.0), Vector2(size.x - 12.0, 44.0), Palette.TURQUOISE_DIM, 1.0)
	# Список страниц; активная подсвечена.
	var slot := size.x / _pages.size()
	for i in _pages.size():
		var active := i == _current
		var rect := Rect2(Vector2(i * slot + 8.0, size.y - 38.0), Vector2(slot - 16.0, 28.0))
		if active:
			draw_rect(rect, Color(Palette.TURQUOISE, 0.25))
		draw_rect(rect, Palette.TURQUOISE if active else Palette.PANEL_BORDER, false, 1.5)
		draw_string(_font, rect.position + Vector2(0.0, 21.0), _pages[i].title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16,
				Palette.TURQUOISE_BRIGHT if active else Palette.TEXT_DIM)
