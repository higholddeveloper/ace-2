extends Node
## Профиль игрока: открытые самолёты, прогресс кампании, статистика.
## Хранится в user://profile.json вместе с номером формата, чтобы старые сохранения
## можно было перевести в новый формат в _migrate().

signal profile_loaded

const PATH := "user://profile.json"
const FORMAT_VERSION := 1

var profile: Dictionary = {}


func _ready() -> void:
	load_profile()


static func new_profile() -> Dictionary:
	return {
		"unlocked_aircraft": [],
		"credits": 0,
		"campaign": {"completed_missions": []},
		"stats": {"sorties": 0, "kills": 0, "losses": 0},
	}


func load_profile() -> void:
	profile = new_profile()
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			profile = _migrate(parsed)
		else:
			push_error("SaveService: %s повреждён, создан новый профиль" % PATH)
	profile_loaded.emit()


## Пишет во временный файл и подменяет им старый, чтобы сбой при записи не испортил профиль.
func save_profile() -> Error:
	var tmp_path := PATH + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err := FileAccess.get_open_error()
		push_error("SaveService: не удалось открыть %s: %s" % [tmp_path, error_string(open_err)])
		return open_err
	file.store_string(JSON.stringify({"version": FORMAT_VERSION, "profile": profile}, "\t"))
	file.close()
	var err := DirAccess.rename_absolute(tmp_path, PATH)
	if err != OK:
		push_error("SaveService: не удалось записать %s: %s" % [PATH, error_string(err)])
	return err


func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 0))
	if version > FORMAT_VERSION:
		push_warning("SaveService: профиль из более новой версии игры (%d > %d)" % [version, FORMAT_VERSION])
	var loaded: Variant = data.get("profile", {})
	var result: Dictionary = loaded if loaded is Dictionary else {}
	# Здесь появятся шаги перевода: if version < 2: ...
	# Ключи, которых не было в старом формате, получают значения по умолчанию.
	var defaults := new_profile()
	for key: String in defaults:
		if not result.has(key):
			result[key] = defaults[key]
	return result
