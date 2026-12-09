extends SceneTree
## Пересобирает ui/theme/ace_theme.tres из ThemeBuilder и Palette.
## Запуск из папки проекта:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/build_theme.gd


func _initialize() -> void:
	var err := ResourceSaver.save(ThemeBuilder.build(), ThemeBuilder.THEME_PATH)
	if err != OK:
		printerr("Не удалось сохранить тему: %s" % error_string(err))
		quit(1)
		return
	print("Тема сохранена: %s" % ThemeBuilder.THEME_PATH)
	quit(0)
