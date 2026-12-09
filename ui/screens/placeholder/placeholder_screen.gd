extends Control
## Временный экран для разделов, которые появятся на следующих этапах.
## Параметры от SceneRouter: {"title": String, "message": String}.

var _title: String = "Раздел"
var _message: String = ""

@onready var _title_label: Label = %Title
@onready var _message_label: Label = %Message
@onready var _back: Button = %Back


func setup(params: Dictionary) -> void:
	_title = str(params.get("title", _title))
	_message = str(params.get("message", _message))


func _ready() -> void:
	_title_label.text = _title.to_upper()
	_message_label.text = _message
	_back.pressed.connect(SceneRouter.go_back)
	_back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.go_back()
