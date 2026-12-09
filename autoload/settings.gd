extends Node
## Пользовательские настройки: графика, звук, управление. Хранятся в user://settings.cfg.
## Значение меняют через set_value(); сохранение на диск — явным вызовом save_settings().

signal changed(section: String, key: String, value: Variant)

const PATH := "user://settings.cfg"

const DEFAULTS: Dictionary = {
	"video": {
		"fullscreen": false,
		"vsync": true,
		"max_fps": 0,
	},
	"audio": {
		"master": 1.0,
		"music": 0.8,
		"sfx": 1.0,
		"voice": 1.0,
		"ui": 0.8,
	},
	"controls": {
		"invert_pitch": false,
	},
}

## Ключ настройки громкости → имя шины в default_bus_layout.tres.
const AUDIO_BUSES: Dictionary = {
	"master": &"Master",
	"music": &"Music",
	"sfx": &"SFX",
	"voice": &"Voice",
	"ui": &"UI",
}

var _config := ConfigFile.new()


func _ready() -> void:
	load_settings()
	apply_all()


func get_value(section: String, key: String) -> Variant:
	if not _is_known(section, key):
		push_error("Settings: неизвестная настройка %s/%s" % [section, key])
		return null
	var defaults: Dictionary = DEFAULTS[section]
	return _config.get_value(section, key, defaults[key])


func set_value(section: String, key: String, value: Variant) -> void:
	if not _is_known(section, key):
		push_error("Settings: неизвестная настройка %s/%s" % [section, key])
		return
	_config.set_value(section, key, value)
	_apply(section, key)
	changed.emit(section, key, value)


func save_settings() -> void:
	var err := _config.save(PATH)
	if err != OK:
		push_error("Settings: не удалось сохранить %s: %s" % [PATH, error_string(err)])


func load_settings() -> void:
	var err := _config.load(PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Settings: не удалось прочитать %s (%s), используются значения по умолчанию" % [PATH, error_string(err)])
		_config = ConfigFile.new()


func apply_all() -> void:
	for section: String in DEFAULTS:
		var keys: Dictionary = DEFAULTS[section]
		for key: String in keys:
			_apply(section, key)


func _is_known(section: String, key: String) -> bool:
	return DEFAULTS.has(section) and (DEFAULTS[section] as Dictionary).has(key)


func _apply(section: String, key: String) -> void:
	match section:
		"video":
			_apply_video(key)
		"audio":
			var bus := AudioServer.get_bus_index(AUDIO_BUSES[key])
			if bus >= 0:
				var volume: float = get_value(section, key)
				AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(volume, 0.0, 1.0)))
		# "controls" читают системы управления сами, применять нечего.


func _apply_video(key: String) -> void:
	match key:
		"fullscreen":
			var want_fullscreen: bool = get_value("video", key)
			var mode := DisplayServer.window_get_mode()
			var is_fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
					or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			if want_fullscreen != is_fullscreen:
				DisplayServer.window_set_mode(
						DisplayServer.WINDOW_MODE_FULLSCREEN if want_fullscreen
						else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			var vsync: bool = get_value("video", key)
			DisplayServer.window_set_vsync_mode(
					DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
		"max_fps":
			Engine.max_fps = int(get_value("video", key))
