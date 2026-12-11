class_name TrainingStep
extends Resource
## Шаг урока в задании-обучении: что сделать (goal), текст на стекле и подсказка по клавишам.
## Шаг засчитывается сам, когда условие выполнено (для полётных — и удержано hold секунд).

enum Goal {
	ALTITUDE,  ## высота value ± tolerance, м
	SPEED,  ## приборная скорость value ± tolerance, км/ч
	HEADING,  ## курс value ± tolerance, градусов
	RINGS,  ## пролететь count колец: появляются перед носом через value м, радиус tolerance
	SELECT_TARGET,  ## выбрать цель (Tab)
	LOCK,  ## захватить цель снарядом
	LAUNCH,  ## пустить count снарядов
	GUN,  ## дать очередь из пушки
	DESTROY,  ## сбить или разбить count целей с начала шага
	DESTROY_ALL,  ## не осталось ни одной цели задания
	FLARES,  ## поставить вспышки
	MODE_GROUND,  ## переключиться на бомбы (режим «ЗЕМЛЯ»)
	DROP_BOMB,  ## сбросить count бомб
}

@export var goal: Goal = Goal.ALTITUDE
## Что сделать — крупно на стекле («НАБЕРИТЕ ВЫСОТУ 3000 М»).
@export var text: String
## Как это сделать: клавиши и куда смотреть.
@export var hint: String
@export var value: float = 0.0
@export var tolerance: float = 0.0
## С: сколько держать условие (высота, скорость, курс).
@export var hold: float = 0.0
@export var count: int = 1


## Шаг про полёт: условие держится, а не срабатывает один раз.
func is_flight_goal() -> bool:
	return goal == Goal.ALTITUDE or goal == Goal.SPEED or goal == Goal.HEADING


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if text.strip_edges().is_empty():
		problems.append("шаг обучения без текста")
	if is_flight_goal() and tolerance <= 0.0:
		problems.append("шаг «%s»: допуск (tolerance) должен быть больше нуля" % text)
	if goal == Goal.RINGS and (value <= 0.0 or tolerance <= 0.0):
		problems.append("шаг «%s»: кольцам нужны расстояние (value) и радиус (tolerance)" % text)
	if count < 1:
		problems.append("шаг «%s»: count меньше единицы" % text)
	if hold < 0.0:
		problems.append("шаг «%s»: hold не может быть меньше нуля" % text)
	return problems
