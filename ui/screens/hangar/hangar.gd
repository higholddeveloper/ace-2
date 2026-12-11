extends Control
## Ангар: слева список самолётов из ContentRegistry (по hangar_order), справа силуэт со штатной
## подвеской, характеристики полосами и описание. Выбор в списке сразу становится самолётом
## игрока (GameSession.aircraft_id) для заданий и песочницы. Esc — назад.
## Параметры setup(): from_briefing — открыт из брифинга: главная кнопка «ГОТОВО» возвращает туда.

## Характеристики для полос: подпись, функция значения, формат подписи значения.
const STATS := [
	["ТЯГОВООРУЖЁННОСТЬ", "_stat_thrust", "%.2f"],
	["ПЕРЕГРУЗКА", "_stat_g", "%.1f g"],
	["СКОРОСТЬ КРЕНА", "_stat_roll", "%d °/с"],
	["РАДАР", "_stat_radar", "%d км"],
	["ТОПЛИВО", "_stat_fuel", "%d кг"],
	["ТОЧКИ ПОДВЕСКИ", "_stat_hardpoints", "%d"],
	["ПРОЧНОСТЬ", "_stat_hit_points", "%d"],
]

var _aircraft: Array[AircraftDefinition] = []
var _selected: AircraftDefinition
var _from_briefing := false
var _list: VBoxContainer
var _title: Label
var _role: Label
var _view: AircraftSilhouetteView
var _bars: Array[StatBar] = []
var _notes: Label
var _description: Label
var _primary: Button


func setup(params: Dictionary) -> void:
	_from_briefing = params.get("from_briefing", false)


func _ready() -> void:
	_collect()
	_build()
	if _aircraft.is_empty():
		_title.text = "САМОЛЁТОВ НЕТ"
		return
	var start := _aircraft[0]
	for definition in _aircraft:
		if definition.id == GameSession.aircraft_id:
			start = definition
	_select(start)
	for button: Button in _list.get_children():
		if button.get_meta(&"aircraft_id") == start.id:
			button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.go_back()


func _collect() -> void:
	for definition in ContentRegistry.get_all(&"aircraft"):
		var aircraft := definition as AircraftDefinition
		if aircraft != null:
			_aircraft.append(aircraft)
	_aircraft.sort_custom(func(a: AircraftDefinition, b: AircraftDefinition) -> bool:
		return a.hangar_order < b.hangar_order if a.hangar_order != b.hangar_order else String(a.id) < String(b.id))


func _select(definition: AircraftDefinition) -> void:
	_selected = definition
	GameSession.aircraft_id = definition.id
	_title.text = definition.display_name.to_upper()
	_role.text = definition.role_name().to_upper()
	_view.definition = definition
	for index in STATS.size():
		var value: float = call(STATS[index][1], definition)
		var best := 0.0
		for other in _aircraft:
			best = maxf(best, call(STATS[index][1], other))
		_bars[index].set_value(value, best, STATS[index][2] % value)
	var notes := PackedStringArray()
	notes.append("ФОРСАЖ" if definition.flight.has_afterburner else "БЕЗ ФОРСАЖА")
	notes.append(_loadout_text(definition))
	_notes.text = "      ".join(notes)
	_description.text = definition.description
	for button: Button in _list.get_children():
		button.button_pressed = button.get_meta(&"aircraft_id") == definition.id


## Штатная подвеска: «СНАРЯДЫ ×4  БОМБЫ ×2».
static func _loadout_text(definition: AircraftDefinition) -> String:
	var darts := 0
	var bombs := 0
	for weapon in WeaponSystem.default_stores(definition):
		if weapon == null:
			continue
		if weapon.is_bomb():
			bombs += 1
		else:
			darts += 1
	var parts := PackedStringArray()
	if darts > 0:
		parts.append("СНАРЯДЫ ×%d" % darts)
	if bombs > 0:
		parts.append("БОМБЫ ×%d" % bombs)
	return "  ".join(parts) if not parts.is_empty() else "БЕЗ ПОДВЕСКИ"


func _stat_thrust(definition: AircraftDefinition) -> float:
	return definition.thrust_to_weight()


func _stat_g(definition: AircraftDefinition) -> float:
	return definition.flight.g_max


func _stat_roll(definition: AircraftDefinition) -> float:
	return definition.flight.max_roll_rate_deg


func _stat_radar(definition: AircraftDefinition) -> float:
	return definition.radar.max_range / 1000.0 if definition.radar != null else 0.0


func _stat_fuel(definition: AircraftDefinition) -> float:
	return definition.flight.fuel_capacity


func _stat_hardpoints(definition: AircraftDefinition) -> float:
	return definition.hardpoints.size()


func _stat_hit_points(definition: AircraftDefinition) -> float:
	return definition.hit_points


func _primary_pressed() -> void:
	if _from_briefing:
		SceneRouter.go_back()
	else:
		SceneRouter.go_to(&"mission_briefing")


func _build() -> void:
	var background := GridBackground.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 120)
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 60)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 24)
	margin.add_child(layout)

	var header := Label.new()
	header.text = "АНГАР"
	header.theme_type_variation = &"HeaderLabel"
	layout.add_child(header)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 32)
	layout.add_child(columns)

	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(380.0, 0.0)
	_list.add_theme_constant_override("separation", 12)
	columns.add_child(_list)
	var group := ButtonGroup.new()
	for definition in _aircraft:
		var button := Button.new()
		button.text = "%s\n%s" % [definition.display_name.to_upper(), definition.role_name()]
		button.theme_type_variation = &"MainMenuButton"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = group
		button.set_meta(&"aircraft_id", definition.id)
		button.pressed.connect(_select.bind(definition))
		button.focus_entered.connect(_select.bind(definition))
		_list.add_child(button)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 14)
	panel.add_child(details)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 24)
	details.add_child(title_row)
	_title = Label.new()
	_title.theme_type_variation = &"HeaderLabel"
	title_row.add_child(_title)
	_role = Label.new()
	_role.add_theme_color_override(&"font_color", Palette.TURQUOISE)
	_role.size_flags_vertical = Control.SIZE_SHRINK_END
	title_row.add_child(_role)
	details.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 32)
	details.add_child(body)
	_view = AircraftSilhouetteView.new()
	_view.custom_minimum_size = Vector2(420.0, 420.0)
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_view)

	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 10)
	body.add_child(stats)
	for stat: Array in STATS:
		var bar := StatBar.new(stat[0])
		stats.add_child(bar)
		_bars.append(bar)
	_notes = Label.new()
	_notes.add_theme_color_override(&"font_color", Palette.TURQUOISE)
	stats.add_child(_notes)
	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_font_size_override(&"font_size", 22)
	_description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats.add_child(_description)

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
	if OS.is_debug_build():
		var sandbox := Button.new()
		sandbox.text = "ПЕСОЧНИЦА"
		sandbox.pressed.connect(func() -> void:
			SceneRouter.go_to(&"sandbox_flight", {"aircraft_id": _selected.id}))
		buttons.add_child(sandbox)
	_primary = Button.new()
	_primary.text = "ГОТОВО" if _from_briefing else "К ЗАДАНИЯМ"
	_primary.theme_type_variation = &"MainMenuButton"
	_primary.pressed.connect(_primary_pressed)
	buttons.add_child(_primary)

	var hint := Label.new()
	hint.text = "↑↓ — выбор самолёта      Esc — назад"
	hint.theme_type_variation = &"DimLabel"
	layout.add_child(hint)


## Строка характеристики: подпись, полоса относительно лучшего в ангаре и значение.
class StatBar:
	extends Control

	var label: String
	var _ratio := 0.0
	var _text := ""

	func _init(caption: String) -> void:
		label = caption
		custom_minimum_size = Vector2(0.0, 30.0)

	func set_value(value: float, best: float, text: String) -> void:
		_ratio = clampf(value / best, 0.0, 1.0) if best > 0.0 else 0.0
		_text = text
		queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		var font_size := 18
		var baseline := size.y * 0.5 + font_size * 0.35
		draw_string(font, Vector2(0.0, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.TEXT_DIM)
		var bar := Rect2(250.0, size.y * 0.5 - 6.0, maxf(size.x - 250.0 - 110.0, 40.0), 12.0)
		draw_rect(bar, Palette.SCREEN)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _ratio, bar.size.y)), Palette.TURQUOISE)
		draw_rect(bar, Palette.PANEL_BORDER, false, 1.0)
		draw_string(font, Vector2(bar.end.x + 12.0, baseline), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.TEXT)
