class_name ContentDefinition
extends Resource
## Базовый класс всех определений контента: самолётов, оружия, радаров, миссий.
## Наследники дополняют validate() своими проверками и вызывают super.validate().

## Постоянный идентификатор (snake_case, латиница). На него ссылаются сохранения,
## поэтому после выпуска его не меняют.
@export var id: StringName
@export var display_name: String
@export_multiline var description: String


## Возвращает список проблем; пустой список — определение корректно.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var id_text := String(id)
	if id_text.is_empty():
		problems.append("не задан id")
	elif not id_text.is_valid_ascii_identifier() or id_text != id_text.to_lower():
		problems.append("id «%s» должен быть в snake_case латиницей" % id_text)
	if display_name.is_empty():
		problems.append("не задано display_name")
	return problems
