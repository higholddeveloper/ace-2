extends Node
## Проверка раскладки интерфейса при разных соотношениях сторон (без графики). Окно с режимом
## canvas_items и aspect expand даёт экрану область от 16:9 (1920×1080) до очень широкой или
## высокой: меньшая сторона остаётся равной макету, большая растёт. Для каждой области проверяется,
## что на экранах меню, ангара, брифинга (все задания) и итогов каждый видимый элемент лежит
## внутри области и внутри своего родителя, у кнопок есть место для надписи, а кабина целиком
## умещается с центрированным стеклом.
## Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_layout.tscn

const MAIN_MENU := preload("res://ui/screens/main_menu/main_menu.tscn")
const HANGAR := preload("res://ui/screens/hangar/hangar.tscn")
const BRIEFING := preload("res://ui/screens/mission_briefing/mission_briefing.tscn")
const RESULTS := preload("res://ui/screens/mission_results/mission_results.tscn")
const BASE := Vector2(1920.0, 1080.0)
## Допуск на округление при проверке вложенности, пиксели макета.
const TOLERANCE := 1.5
## Соотношения сторон: от 5:4 до 32:9.
const RATIOS: Dictionary[String, float] = {
	"5:4": 1.25, "4:3": 1.3333, "3:2": 1.5, "16:10": 1.6, "16:9": 1.7778, "21:9": 2.3333, "32:9": 3.5556,
}

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_area_test()
	for ratio_name in RATIOS:
		var area := area_for(RATIOS[ratio_name])
		print("\n== %s: область %d×%d" % [ratio_name, area.x, area.y])
		await _screens_test(ratio_name, area)
		_cockpit_test(ratio_name, area)
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


## Область экрана в единицах макета при соотношении ratio = ширина / высота.
static func area_for(ratio: float) -> Vector2:
	if ratio >= BASE.x / BASE.y:
		return Vector2(roundf(BASE.y * ratio), BASE.y)
	return Vector2(BASE.x, roundf(BASE.x / ratio))


func _area_test() -> void:
	print("\n== Область экрана")
	_check(area_for(16.0 / 9.0).is_equal_approx(BASE), "16:9 — ровно макет 1920×1080")
	_check(area_for(4.0 / 3.0).x == 1920.0 and area_for(4.0 / 3.0).y == 1440.0, "4:3 — 1920×1440")
	_check(area_for(21.0 / 9.0).y == 1080.0 and area_for(21.0 / 9.0).x == 2520.0, "21:9 — 2520×1080")
	_check(ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items"
			and ProjectSettings.get_setting("display/window/stretch/aspect") == "expand",
			"растяжение canvas_items с aspect expand (раскладка строится от этого)")
	_check(get_tree().root.min_size == Settings.MIN_WINDOW_SIZE, "минимальный размер окна %s задан" % Settings.MIN_WINDOW_SIZE)
	var smallest := minf(Settings.MIN_WINDOW_SIZE.x / BASE.x, Settings.MIN_WINDOW_SIZE.y / BASE.y)
	_check(smallest >= 0.5, "в самом малом окне макет сжат не сильнее вдвое (×%.2f)" % smallest)


# --- Экраны ---

func _host(area: Vector2) -> Control:
	var host := Control.new()
	host.size = area
	host.clip_contents = false
	add_child(host)
	return host


func _screens_test(ratio_name: String, area: Vector2) -> void:
	GameSession.results = {"title": "Патрулирование: дальний рубеж", "success": true,
			"kind": MissionDefinition.Kind.PATROL, "route_reached": 6, "route_total": 6,
			"kills": 5, "targets": 5, "time": 187.0, "score": 1280}
	for screen_name: String in ["menu", "hangar", "results"]:
		var host := _host(area)
		var scene: Control = {"menu": MAIN_MENU, "hangar": HANGAR, "results": RESULTS}[screen_name].instantiate()
		scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.add_child(scene)
		await _settle()
		_walk_check("%s, %s" % [ratio_name, screen_name], scene, Rect2(Vector2.ZERO, area))
		host.queue_free()

	# Брифинг: каждое задание из каждого списка.
	for list_id: StringName in [&"missions", &"duels", &"training"]:
		var host := _host(area)
		var briefing: Control = BRIEFING.instantiate()
		briefing.call("setup", {"list": list_id})
		briefing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.add_child(briefing)
		await _settle()
		var missions: Array = briefing.get("_missions")
		var worst := 0
		for mission: MissionDefinition in missions:
			briefing.call("_select", mission)
			await _settle()
			var before := _failures
			_walk_check("%s, брифинг «%s»" % [ratio_name, mission.id], briefing, Rect2(Vector2.ZERO, area), true)
			worst += _failures - before
		_check(not missions.is_empty() or list_id == &"training", "%s: в списке «%s» заданий: %d" % [ratio_name, list_id, missions.size()])
		host.queue_free()


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Каждый видимый элемент внутри области экрана и внутри родителя-Control; кнопки и надписи
## не меньше своего минимального размера. quiet — печатать только провалы.
func _walk_check(label: String, root: Control, area: Rect2, quiet: bool = false) -> void:
	var problems: PackedStringArray = []
	var checked := 0
	var stack: Array[Control] = [root]
	while not stack.is_empty():
		var control: Control = stack.pop_back()
		for child in control.get_children():
			if child is Control:
				stack.push_back(child)
		if not control.is_visible_in_tree() or control.size.x <= 0.0 or control.size.y <= 0.0:
			continue
		if _inside_scroll(control, root) or control is GridBackground:
			continue
		var rect := control.get_global_rect()
		checked += 1
		if not area.grow(TOLERANCE).encloses(rect):
			problems.append("%s вне экрана %s" % [control.get_path_to(root), rect])
		var parent := control.get_parent() as Control
		if parent != null and parent != root and not (parent is ScrollContainer) \
				and not parent.get_global_rect().grow(TOLERANCE).encloses(rect):
			problems.append("%s выходит из родителя %s (%s в %s)" % [control.name, parent.name, rect, parent.get_global_rect()])
		if (control is Button or control is Label) and control.size.x + TOLERANCE < control.get_combined_minimum_size().x:
			problems.append("%s: ширина %.0f меньше минимальной %.0f" % [control.name, control.size.x, control.get_combined_minimum_size().x])
		if (control is Button or control is Label) and control.size.y + TOLERANCE < control.get_combined_minimum_size().y:
			problems.append("%s: высота %.0f меньше минимальной %.0f" % [control.name, control.size.y, control.get_combined_minimum_size().y])
	if problems.is_empty():
		if not quiet:
			_check(true, "%s: все %d элементов на месте" % [label, checked])
	else:
		for problem in problems.slice(0, 6):
			_check(false, "%s: %s" % [label, problem])


func _inside_scroll(control: Control, root: Control) -> bool:
	var node := control.get_parent()
	while node != null and node != root:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false


# --- Кабина ---

func _cockpit_test(ratio_name: String, area: Vector2) -> void:
	var host := _host(area)
	var panel := CockpitPanel.new()
	host.add_child(panel)
	var design_scale := minf(area.x / CockpitPanel.DESIGN_SIZE.x, area.y / CockpitPanel.DESIGN_SIZE.y)
	var glass := panel.glass_rect()
	var screen := Rect2(Vector2.ZERO, area)
	_check(screen.grow(TOLERANCE).encloses(glass), "%s: стекло кабины %s внутри экрана" % [ratio_name, glass])
	_check(absf(glass.size.x - CockpitPanel.GLASS_RECT.size.x * design_scale) < 1.0, "%s: стекло масштабировано по макету (×%.2f)" % [ratio_name, design_scale])
	# Макет стоит по центру области: поля слева и справа (сверху и снизу) равны.
	var offset := (area - CockpitPanel.DESIGN_SIZE * design_scale) * 0.5
	var expected := offset + CockpitPanel.GLASS_RECT.position * design_scale
	_check(glass.position.distance_to(expected) < 1.5, "%s: макет кабины по центру (поля %.0f и %.0f пикселей)" % [
			ratio_name, offset.x, offset.y])
	_check(design_scale >= 0.99, "%s: панель не меньше макета (×%.2f)" % [ratio_name, design_scale])
	host.queue_free()
