extends Control
## Итоги задания из GameSession.results: выполнено или нет, мишени, время, очки.
## «ЕЩЁ РАЗ» — то же задание заново, «В МЕНЮ» (и Esc) — главное меню.

var _retry: Button


func _ready() -> void:
	_build(GameSession.results)
	_retry.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_to_menu()


func _retry_mission() -> void:
	if GameSession.mission_id.is_empty():
		_to_menu()
		return
	SceneRouter.go_to(&"mission_flight", {"mission_id": GameSession.mission_id}, false)


func _to_menu() -> void:
	SceneRouter.clear_history()
	SceneRouter.go_to(&"main_menu", {}, false)


static func _clock(seconds: float) -> String:
	var whole := int(seconds)
	return "%02d:%02d" % [whole / 60, whole % 60]


func _build(results: Dictionary) -> void:
	var background := GridBackground.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820.0, 0.0)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 22)
	panel.add_child(layout)

	var header := Label.new()
	header.text = "ИТОГИ ЗАДАНИЯ"
	header.theme_type_variation = &"HeaderLabel"
	layout.add_child(header)

	if results.is_empty():
		var empty := Label.new()
		empty.text = "Итогов пока нет: задание не завершалось."
		layout.add_child(empty)
	else:
		var title := Label.new()
		title.text = str(results.get("title", "")).to_upper()
		title.add_theme_color_override(&"font_color", Palette.TURQUOISE)
		layout.add_child(title)

		var success: bool = results.get("success", false)
		var status := Label.new()
		status.text = "ЗАДАНИЕ ВЫПОЛНЕНО" if success else "ЗАДАНИЕ НЕ ВЫПОЛНЕНО"
		status.add_theme_font_size_override(&"font_size", 48)
		status.add_theme_color_override(&"font_color", Palette.OK if success else Palette.DANGER)
		layout.add_child(status)
		var reason := str(results.get("fail_reason", ""))
		if not success and not reason.is_empty():
			var reason_label := Label.new()
			reason_label.text = reason
			reason_label.add_theme_color_override(&"font_color", Palette.DANGER)
			layout.add_child(reason_label)

		layout.add_child(HSeparator.new())
		var table := GridContainer.new()
		table.columns = 2
		table.add_theme_constant_override("h_separation", 60)
		table.add_theme_constant_override("v_separation", 12)
		layout.add_child(table)
		var duel: bool = results.get("duel", false)
		var intercept: bool = int(results.get("kind", 0)) == MissionDefinition.Kind.INTERCEPT
		var escort: bool = results.get("escort", false)
		var patrol: bool = int(results.get("kind", 0)) == MissionDefinition.Kind.PATROL
		var defense: bool = results.get("defense", false)
		var training: bool = results.get("training", false)
		if training:
			_row(table, "Шаги урока", "%d / %d" % [int(results.get("training_done", 0)), int(results.get("training_total", 0))])
		var goal_label := "Противник" if duel or patrol else ("Перехвачено" if intercept else "Мишени")
		if defense:
			goal_label = "Сбито"
			_row(table, "Прочность объекта", "%d / %d" % [int(results.get("zone_strength", 0)), int(results.get("zone_total", 0))])
			_row(table, "Прорвались к объекту", str(int(results.get("breaches", 0))))
		if int(results.get("route_total", 0)) > 0:
			_row(table, "Точки маршрута", "%d / %d" % [int(results.get("route_reached", 0)), int(results.get("route_total", 0))])
		if escort:
			_row(table, "Ведомый", "%d%%" % roundi(float(results.get("escort_health", 0.0)) * 100.0))
			_row(table, "Сбито нападающих", str(int(results.get("bonus_hits", 0))))
		elif not training or int(results.get("required", 0)) > 0:
			_row(table, goal_label, "%d / %d" % [int(results.get("hits", 0)), int(results.get("required", 0))])
		if int(results.get("bonus_hits", 0)) > 0 and not escort:
			_row(table, "Сбито сверх задачи" if defense else "Сбито прикрытие", str(int(results.get("bonus_hits", 0))))
		_row(table, "Время", "%s из %s" % [_clock(results.get("elapsed", 0.0)), _clock(results.get("time_limit", 0.0))])
		_row(table, "Очки за победу" if duel else ("Очки за сбитых" if intercept or escort or patrol or defense else "Очки за мишени"), str(int(results.get("points_targets", 0))))
		if escort:
			_row(table, "Очки за ведомого", str(int(results.get("points_escort", 0))))
		if defense:
			_row(table, "Очки за объект", str(int(results.get("points_zone", 0))))
		_row(table, "Бонус за время", str(int(results.get("points_time", 0))))
		layout.add_child(HSeparator.new())
		var total := HBoxContainer.new()
		layout.add_child(total)
		var total_name := Label.new()
		total_name.text = "ИТОГО ОЧКОВ"
		total_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		total_name.add_theme_font_size_override(&"font_size", 30)
		total.add_child(total_name)
		var total_value := Label.new()
		total_value.text = str(int(results.get("score", 0)))
		total_value.add_theme_font_size_override(&"font_size", 40)
		total_value.add_theme_color_override(&"font_color", Palette.TURQUOISE_BRIGHT)
		total.add_child(total_value)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	layout.add_child(buttons)
	var menu := Button.new()
	menu.text = "В МЕНЮ"
	menu.pressed.connect(_to_menu)
	buttons.add_child(menu)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	_retry = Button.new()
	_retry.text = "ЕЩЁ РАЗ"
	_retry.theme_type_variation = &"MainMenuButton"
	_retry.pressed.connect(_retry_mission)
	buttons.add_child(_retry)


func _row(table: GridContainer, caption: String, value: String) -> void:
	var name_label := Label.new()
	name_label.text = caption
	name_label.add_theme_font_size_override(&"font_size", 24)
	name_label.add_theme_color_override(&"font_color", Palette.TEXT_DIM)
	table.add_child(name_label)
	var value_label := Label.new()
	value_label.text = value
	value_label.add_theme_font_size_override(&"font_size", 24)
	table.add_child(value_label)
