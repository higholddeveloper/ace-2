extends CanvasLayer
## Отладочный оверлей (F3, только в отладочных сборках): FPS, время кадра, отрисовка,
## память и значения, которые публикуют игровые системы.
## Пример: DebugOverlay.set_value(&"g_load", "%.1f g" % g_load)

const REFRESH_INTERVAL := 0.25

var _values: Dictionary[StringName, String] = {}
var _label: Label
var _since_refresh: float = 0.0


func _ready() -> void:
	layer = 99
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func set_value(key: StringName, value: Variant) -> void:
	_values[key] = str(value)


func clear_value(key: StringName) -> void:
	_values.erase(key)


func _input(event: InputEvent) -> void:
	if OS.is_debug_build() and event.is_action_pressed(&"debug_toggle"):
		visible = not visible
		_refresh()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_INTERVAL:
		_since_refresh = 0.0
		_refresh()


func _refresh() -> void:
	var lines := PackedStringArray()
	lines.append("FPS %d   кадр %.2f мс   физика %.2f мс" % [
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("Отрисовка %d вызовов   %d объектов" % [
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
	lines.append("Память %.1f МБ   узлов %d" % [
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	var scene := get_tree().current_scene
	lines.append("Сцена: %s" % (scene.name if scene != null else "—"))
	for key: StringName in _values:
		lines.append("%s: %s" % [key, _values[key]])
	_label.text = "\n".join(lines)


func _build() -> void:
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.position = Vector2(16, 16)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.BG_DEEP, 0.85)
	style.border_color = Palette.TURQUOISE_DIM
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "monospace"])
	_label = Label.new()
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", 16)
	_label.add_theme_color_override(&"font_color", Palette.TURQUOISE_BRIGHT)
	panel.add_child(_label)
