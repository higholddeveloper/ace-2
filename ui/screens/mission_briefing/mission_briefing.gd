extends Control
## Выбор задания и брифинг: слева список заданий из ContentRegistry (по полю order),
## справа описание выбранного и кнопка «ВЫЛЕТ». Самолёт — выбранный в ангаре (иначе самолёт
## задания); «СМЕНИТЬ САМОЛЁТ» открывает ангар. Esc — назад в меню.
## setup({duels = true}) показывает только дуэли (кнопка «Дуэль» в меню), без него — остальные задания.

var _missions: Array[MissionDefinition] = []
## Какой список показан: missions, duels или training (MissionDefinition.list_id()).
var _list_id: StringName = &"missions"
var _selected: MissionDefinition
var _list: VBoxContainer
var _title: Label
var _facts: Label
var _briefing: Label
var _launch: Button


func setup(params: Dictionary) -> void:
	_list_id = params.get("list", &"duels" if params.get("duels", false) else &"missions")


func _ready() -> void:
	_collect_missions()
	_build()
	if _missions.is_empty():
		_title.text = "ЗАДАНИЙ НЕТ"
		_briefing.text = "В data/missions/ нет ни одного задания%s." % {
				&"duels": " вида «дуэль»", &"training": " вида «обучение»"}.get(_list_id, "")
		_launch.disabled = true
		return
	var start := _missions[0]
	for mission in _missions:
		if mission.id == GameSession.mission_id:
			start = mission
	_select(start)
	_launch.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.go_back()


func _collect_missions() -> void:
	for definition in ContentRegistry.get_all(&"missions"):
		var mission := definition as MissionDefinition
		if mission != null and mission.list_id() == _list_id:
			_missions.append(mission)
	_missions.sort_custom(func(a: MissionDefinition, b: MissionDefinition) -> bool:
		return a.order < b.order if a.order != b.order else String(a.id) < String(b.id))


func _select(mission: MissionDefinition) -> void:
	_selected = mission
	_title.text = mission.display_name.to_upper()
	var aircraft := ContentRegistry.get_definition(&"aircraft", MissionFlight.chosen_aircraft(mission, &""))
	var limit := int(mission.time_limit)
	var goal := "МИШЕНИ  %d" % mission.required_hits()
	if mission.is_duel():
		goal = "ПРОТИВНИК  %s" % _enemy_text(mission)
	elif mission.kind == MissionDefinition.Kind.INTERCEPT:
		goal = "ПЕРЕХВАТ  %d" % mission.required_hits()
		var escorts := mission.enemies.size() - mission.required_enemy_count()
		if escorts > 0:
			goal += "      ПРИКРЫТИЕ  %d" % escorts
	elif mission.kind == MissionDefinition.Kind.PATROL:
		goal = "ТОЧЕК  %d      ПРОТИВНИК  %d" % [mission.route_points.size(), mission.required_hits()]
	elif mission.is_training():
		goal = "ШАГОВ  %d" % mission.training_steps.size()
		if mission.target_count() > 0:
			goal += "      МИШЕНИ  %d" % mission.target_count()
	elif mission.is_defense():
		goal = "ПРОЧНОСТЬ ОБЪЕКТА  %d      ВОЛН  %d      ПРОТИВНИК  %d" % [mission.breach_limit(),
				mission.wave_delays().size(), mission.required_hits()]
	elif mission.is_escort():
		var wingman := ContentRegistry.get_definition(&"aircraft", mission.escorted.aircraft_id)
		goal = "ВЕДОМЫЙ  %s      ВОЛН АТАК  %d" % [
				wingman.display_name if wingman != null else String(mission.escorted.aircraft_id), _wave_count(mission)]
	_facts.text = "САМОЛЁТ  %s      ВРЕМЯ  %02d:%02d      %s" % [
			aircraft.display_name if aircraft != null else String(mission.aircraft_id),
			limit / 60, limit % 60, goal]
	_briefing.text = mission.briefing
	if mission.weather != WeatherPreset.CLEAR:
		_briefing.text += "\n\nПогода: %s." % WeatherPreset.get_preset(mission.weather).title
	for button: Button in _list.get_children():
		button.button_pressed = button.get_meta(&"mission_id") == mission.id


## Сколько волн атак: противники с одинаковой задержкой появления — одна волна.
static func _wave_count(mission: MissionDefinition) -> int:
	var delays: Array[float] = []
	for enemy: EnemySpawn in mission.enemies:
		if enemy != null and not delays.has(enemy.delay):
			delays.append(enemy.delay)
	return delays.size()


## «Lancer L2 · ветеран»; несколько противников — через запятую.
static func _enemy_text(mission: MissionDefinition) -> String:
	var parts := PackedStringArray()
	for enemy: EnemySpawn in mission.enemies:
		var aircraft := ContentRegistry.get_definition(&"aircraft", enemy.aircraft_id)
		var pilot := enemy.pilot()
		parts.append("%s · %s" % [aircraft.display_name if aircraft != null else String(enemy.aircraft_id),
				pilot.display_name.to_lower() if pilot != null else String(enemy.pilot_id)])
	return ", ".join(parts)


func _launch_selected() -> void:
	if _selected == null:
		return
	GameSession.mission_id = _selected.id
	var aircraft_id := MissionFlight.chosen_aircraft(_selected, &"")
	GameSession.aircraft_id = aircraft_id
	SceneRouter.go_to(&"mission_flight", {"mission_id": _selected.id, "aircraft_id": aircraft_id})


func _build() -> void:
	var background := GridBackground.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 160)
	margin.add_theme_constant_override("margin_top", 100)
	margin.add_theme_constant_override("margin_bottom", 80)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 28)
	margin.add_child(layout)

	var header := Label.new()
	header.text = {&"duels": "ДУЭЛЬ 1×1", &"training": "ОБУЧЕНИЕ"}.get(_list_id, "ЗАДАНИЯ")
	header.theme_type_variation = &"HeaderLabel"
	layout.add_child(header)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 32)
	layout.add_child(columns)

	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(440.0, 0.0)
	_list.add_theme_constant_override("separation", 12)
	columns.add_child(_list)
	var group := ButtonGroup.new()
	for mission in _missions:
		var button := Button.new()
		button.text = mission.display_name.to_upper()
		button.theme_type_variation = &"MainMenuButton"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = group
		button.set_meta(&"mission_id", mission.id)
		button.pressed.connect(_select.bind(mission))
		button.focus_entered.connect(_select.bind(mission))
		_list.add_child(button)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 20)
	panel.add_child(details)

	_title = Label.new()
	_title.theme_type_variation = &"HeaderLabel"
	details.add_child(_title)
	_facts = Label.new()
	_facts.add_theme_color_override(&"font_color", Palette.TURQUOISE)
	# Строка условий длинная (у обороны — три пары «название значение»): без переноса она
	# расширяла экран шире 1920.
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_facts)
	details.add_child(HSeparator.new())
	_briefing = Label.new()
	_briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_briefing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_briefing.add_theme_font_size_override(&"font_size", 22)
	details.add_child(_briefing)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	details.add_child(buttons)
	var back := Button.new()
	back.text = "НАЗАД"
	back.pressed.connect(SceneRouter.go_back)
	buttons.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var change := Button.new()
	change.text = "СМЕНИТЬ САМОЛЁТ"
	change.pressed.connect(func() -> void:
		if _selected != null:
			GameSession.mission_id = _selected.id
		SceneRouter.go_to(&"hangar", {"from_briefing": true}))
	buttons.add_child(change)
	_launch = Button.new()
	_launch.text = "ВЫЛЕТ"
	_launch.theme_type_variation = &"MainMenuButton"
	_launch.pressed.connect(_launch_selected)
	buttons.add_child(_launch)

	var hint := Label.new()
	hint.text = "Enter — вылет      Esc — назад"
	hint.theme_type_variation = &"DimLabel"
	layout.add_child(hint)
