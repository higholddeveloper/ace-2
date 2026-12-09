extends Control
## Точка входа игры. К этому моменту сервисы (autoload) уже загрузили настройки,
## профиль и контент; экран только сообщает о проблемах и открывает главное меню.


func _ready() -> void:
	if not ContentRegistry.errors.is_empty():
		push_warning("Boot: контент загружен с ошибками (%d), подробности выше" % ContentRegistry.errors.size())
	# remember = false: из главного меню «Назад» в загрузочный экран не ведёт.
	SceneRouter.go_to.call_deferred(&"main_menu", {}, false)
