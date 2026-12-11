extends Node
## Индекс игрового контента: категория → id → определение.
## При запуске сканирует data/<категория>/ и проверяет каждое определение через validate().
## Новый самолёт или снаряд появляются в игре, как только их .tres лежит в нужной папке.

const DATA_ROOT := "res://data"
const CATEGORIES: Array[StringName] = [
	&"aircraft", &"weapons", &"radars", &"loadouts", &"ai", &"missions", &"factions",
]

## Проблемы, найденные при последней загрузке. Пустой массив — контент в порядке.
var errors := PackedStringArray()

var _index: Dictionary[StringName, Dictionary] = {}


func _ready() -> void:
	reload()


func reload() -> void:
	_index.clear()
	errors.clear()
	for category: StringName in CATEGORIES:
		var entries: Dictionary[StringName, ContentDefinition] = {}
		_index[category] = entries
		_scan_dir(DATA_ROOT.path_join(category), entries)
	for problem: String in errors:
		push_error("ContentRegistry: " + problem)


func has_definition(category: StringName, id: StringName) -> bool:
	return (_index.get(category, {}) as Dictionary).has(id)


func get_definition(category: StringName, id: StringName) -> ContentDefinition:
	var entries: Dictionary = _index.get(category, {})
	return entries.get(id) as ContentDefinition


## Все определения категории, отсортированные по id.
func get_all(category: StringName) -> Array[ContentDefinition]:
	var result: Array[ContentDefinition] = []
	var entries: Dictionary = _index.get(category, {})
	for definition: ContentDefinition in entries.values():
		result.append(definition)
	result.sort_custom(func(a: ContentDefinition, b: ContentDefinition) -> bool:
		return String(a.id) < String(b.id))
	return result


func _scan_dir(dir_path: String, entries: Dictionary[StringName, ContentDefinition]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		# В экспортированной сборке ресурсы лежат как *.tres.remap.
		var resource_name := file_name.trim_suffix(".remap")
		if not (resource_name.ends_with(".tres") or resource_name.ends_with(".res")):
			continue
		_register(dir_path.path_join(resource_name), entries)
	for sub_dir: String in dir.get_directories():
		_scan_dir(dir_path.path_join(sub_dir), entries)


func _register(path: String, entries: Dictionary[StringName, ContentDefinition]) -> void:
	var resource := ResourceLoader.load(path)
	if not resource is ContentDefinition:
		errors.append("%s: не является ContentDefinition" % path)
		return
	var definition := resource as ContentDefinition
	for problem: String in definition.validate():
		errors.append("%s: %s" % [path, problem])
	if entries.has(definition.id):
		errors.append("%s: id «%s» уже занят файлом %s" % [path, definition.id, entries[definition.id].resource_path])
		return
	entries[definition.id] = definition
