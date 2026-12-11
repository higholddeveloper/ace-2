extends CanvasLayer
## Переходы между экранами: затемнение, фоновая загрузка сцены, история для «Назад».
## Экраны не ссылаются друг на друга: они вызывают SceneRouter.go_to(&"hangar").
## Если у корня экрана есть метод setup(params: Dictionary), он вызывается до _ready().

signal screen_changed(screen_id: StringName)

## Реестр экранов. Новый экран — новая строка здесь.
const SCREENS: Dictionary[StringName, String] = {
	&"boot": "res://ui/screens/boot/boot.tscn",
	&"main_menu": "res://ui/screens/main_menu/main_menu.tscn",
	&"placeholder": "res://ui/screens/placeholder/placeholder_screen.tscn",
	&"hangar": "res://ui/screens/hangar/hangar.tscn",
	&"mission_briefing": "res://ui/screens/mission_briefing/mission_briefing.tscn",
	&"mission_flight": "res://scenes/mission/mission_flight.tscn",
	&"mission_results": "res://ui/screens/mission_results/mission_results.tscn",
	# Песочницы: тестовые сцены систем, доступны из меню в отладочной сборке.
	&"sandbox_flight": "res://sandbox/test_flight/test_flight.tscn",
}
const FADE_TIME := 0.25

var current_screen_id: StringName = &""
var is_transitioning: bool = false

var _current_params: Dictionary = {}
var _history: Array[Dictionary] = []
var _fade: ColorRect
var _loading_label: Label


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlay()
	_detect_initial_screen.call_deferred()


## Открывает экран. remember = false — не запоминать текущий экран для go_back().
func go_to(screen_id: StringName, params: Dictionary = {}, remember: bool = true) -> void:
	if is_transitioning:
		push_warning("SceneRouter: переход в «%s» отклонён, идёт другой переход" % screen_id)
		return
	if not SCREENS.has(screen_id):
		push_error("SceneRouter: неизвестный экран «%s»" % screen_id)
		return
	if remember and not current_screen_id.is_empty():
		_history.push_back({"id": current_screen_id, "params": _current_params})
	_transition(screen_id, params)


func go_back() -> void:
	if is_transitioning or _history.is_empty():
		return
	var entry: Dictionary = _history.pop_back()
	_transition(entry["id"], entry["params"])


func can_go_back() -> bool:
	return not _history.is_empty()


func clear_history() -> void:
	_history.clear()


func _transition(screen_id: StringName, params: Dictionary) -> void:
	is_transitioning = true
	var path := SCREENS[screen_id]
	var request_err := ResourceLoader.load_threaded_request(path)
	if request_err != OK:
		push_error("SceneRouter: не удалось начать загрузку %s: %s" % [path, error_string(request_err)])
		is_transitioning = false
		return

	await _fade_to(1.0)
	var packed := await _wait_for_load(path)
	if packed == null:
		push_error("SceneRouter: не удалось загрузить %s" % path)
		await _fade_to(0.0)
		is_transitioning = false
		return

	var screen := packed.instantiate()
	if screen.has_method(&"setup"):
		screen.call(&"setup", params)
	_swap_scene(screen)
	current_screen_id = screen_id
	_current_params = params
	screen_changed.emit(screen_id)

	await get_tree().process_frame
	await _fade_to(0.0)
	is_transitioning = false


func _wait_for_load(path: String) -> PackedScene:
	var progress: Array = []
	while true:
		match ResourceLoader.load_threaded_get_status(path, progress):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_loading_label.text = "ЗАГРУЗКА  %d%%" % int(float(progress[0]) * 100.0)
				_loading_label.visible = true
				await get_tree().process_frame
			ResourceLoader.THREAD_LOAD_LOADED:
				_loading_label.visible = false
				return ResourceLoader.load_threaded_get(path) as PackedScene
			_:
				_loading_label.visible = false
				return null
	return null


func _swap_scene(screen: Node) -> void:
	var tree := get_tree()
	var old := tree.current_scene
	if old != null:
		tree.root.remove_child(old)
		old.queue_free()
	tree.root.add_child(screen)
	tree.current_scene = screen


func _fade_to(alpha: float) -> void:
	if is_equal_approx(_fade.color.a, alpha):
		return
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, FADE_TIME)
	await tween.finished
	if is_zero_approx(alpha):
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_overlay() -> void:
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(Palette.BG_DEEP, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_loading_label = Label.new()
	_loading_label.name = "Loading"
	_loading_label.theme_type_variation = &"DimLabel"
	_loading_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 48)
	_loading_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_loading_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_loading_label.visible = false
	add_child(_loading_label)


## Экран, с которого запущена игра (boot или сцена, открытая из редактора по F6).
func _detect_initial_screen() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	for screen_id: StringName in SCREENS:
		if SCREENS[screen_id] == scene.scene_file_path:
			current_screen_id = screen_id
			return
