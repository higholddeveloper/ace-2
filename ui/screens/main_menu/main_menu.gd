extends Control
## Главное меню. Разделы, которых ещё нет, открывают экран-заглушку через SceneRouter.

@onready var _single_mission: Button = %SingleMission
@onready var _campaign: Button = %Campaign
@onready var _duel: Button = %Duel
@onready var _training: Button = %Training
@onready var _hangar: Button = %Hangar
@onready var _settings: Button = %Settings
@onready var _quit: Button = %Quit
@onready var _version: Label = %Version


func _ready() -> void:
	_single_mission.pressed.connect(func() -> void: SceneRouter.go_to(&"mission_briefing"))
	_connect_stub(_campaign, "Кампания", 8, "Цепочка миссий с прогрессом и наградами.")
	_duel.pressed.connect(func() -> void: SceneRouter.go_to(&"mission_briefing", {"list": &"duels"}))
	_training.pressed.connect(func() -> void: SceneRouter.go_to(&"mission_briefing", {"list": &"training"}))
	_hangar.pressed.connect(func() -> void: SceneRouter.go_to(&"hangar"))
	_connect_stub(_settings, "Настройки", 7, "Графика, звук и управление.")
	_quit.pressed.connect(get_tree().quit)
	if OS.is_debug_build():
		_add_sandbox_button("ПЕСОЧНИЦА: ПОЛЁТ", &"sandbox_flight")

	_version.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")
	_single_mission.grab_focus()


## Кнопка тестовой сцены системы; стоит перед кнопкой «Выход».
func _add_sandbox_button(text: String, screen_id: StringName) -> void:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = &"MainMenuButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func() -> void: SceneRouter.go_to(screen_id))
	_quit.add_sibling(button)
	_quit.get_parent().move_child(button, _quit.get_index())


func _connect_stub(button: Button, title: String, stage: int, summary: String) -> void:
	button.pressed.connect(func() -> void:
		SceneRouter.go_to(&"placeholder", {
			"title": title,
			"message": "%s\nЭкран появится на этапе %d." % [summary, stage],
		}))
