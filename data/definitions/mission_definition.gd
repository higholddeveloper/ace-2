class_name MissionDefinition
extends ContentDefinition
## Задание: брифинг, условия и очки. Лежит в data/missions/ и появляется в списке
## заданий автоматически. Виды: мишени на полигоне (дроны на орбитах), наземные мишени
## (неподвижные блоки на земле, под бомбы), дуэль (вражеские самолёты с AI-пилотами) и
## перехват (группа идёт к охраняемому объекту — сбить всех, пока ни один не дошёл) и
## сопровождение (довести своего ведомого до точки назначения, отбивая атаки) и патрулирование
## (облететь маршрут контрольных точек; у точек появляются противники — сбить всех) и защита
## зоны (волны штурмовиков идут к объекту с запасом прочности — отразить все волны, пока он цел) и
## обучение (урок по шагам: инструктор подсказывает на стекле и сам засчитывает выполненное).
## Обучение показывается отдельно — по кнопке «Обучение» в меню.
## Нужно выбить заданное число целей, пока не вышло время; в одном задании можно
## смешивать все виды. Дуэли показываются отдельно — по кнопке «Дуэль» в меню.

enum Kind { TARGET_RANGE, GROUND_RANGE, DUEL, INTERCEPT, ESCORT, PATROL, DEFENSE, TRAINING }

@export var kind: Kind = Kind.TARGET_RANGE
## Место в списке заданий (меньше — выше).
@export var order: int = 0
## Самолёт по умолчанию; игрок может выбрать другой в ангаре (GameSession.aircraft_id).
@export var aircraft_id: StringName = &"striker_s1"
## Текст брифинга: что делать и на что обратить внимание.
@export_multiline var briefing: String

@export_group("Условия")
@export var time_limit: float = 240.0  ## с
## Сколько мишеней сбить; 0 — все.
@export var targets_required: int = 0
@export var drone_orbits: Array[DroneOrbit] = []
## Наземные мишени: точки (x, z) на карте, высоту даёт рельеф.
@export var ground_targets: PackedVector2Array = PackedVector2Array()
## Вражеские самолёты с AI-пилотами.
@export var enemies: Array[EnemySpawn] = []
## Охраняемый объект (x, z): самолёт с задачей TRANSIT, дошедший до него, — прорыв. При перехвате
## первый прорыв — провал задания, при защите зоны каждый прорыв отнимает единицу прочности.
@export var protected_zone: Vector2 = Vector2.ZERO
@export var protected_radius: float = 0.0  ## м; 0 — объекта нет
## Защита зоны: прочность объекта в прорывах (3 — два прорыва выдержит, третий его разрушит).
@export var zone_strength: int = 3
## Свой ведомый для сопровождения: летит (задача TRANSIT) к своей destination. Сбит — провал,
## дошёл — задание выполнено.
@export var escorted: EnemySpawn
@export var escort_arrive_radius: float = 1500.0  ## м: ближе — ведомый дошёл
## Маршрут патрулирования: точки по порядку (x, высота, z). Пройти все — часть задания.
@export var route_points: PackedVector3Array = PackedVector3Array()
@export var route_radius: float = 400.0  ## м: радиус кольца контрольной точки
## Обучение: шаги урока по порядку. Все выполнены — задание выполнено.
@export var training_steps: Array[TrainingStep] = []

@export_group("Погода")
## Погода и время суток вылета: id набора из WeatherPreset (clear, haze, overcast, dusk).
@export var weather: StringName = WeatherPreset.CLEAR

@export_group("Оснащение")
## Список оснащения: раскладывается по подходящим точкам подвески выбранного самолёта
## (каждый элемент — на первую свободную точку, что его принимает); пусто — штатная загрузка.
@export var loadout: Array[WeaponDefinition] = []

@export_group("Старт")
@export var spawn_altitude: float = 2000.0  ## м
@export var spawn_speed: float = 200.0  ## м/с

@export_group("Очки")
@export var points_per_target: int = 100
## Бонус за каждую оставшуюся секунду, только при выполнении задания.
@export var points_per_second_left: int = 2


## Всего целей в задании: дроны, наземные мишени и обязательные вражеские самолёты
## (прикрытие с required = false не считается).
func target_count() -> int:
	return drone_orbits.size() + ground_targets.size() + required_enemy_count()


func required_enemy_count() -> int:
	var count := 0
	for enemy: EnemySpawn in enemies:
		if enemy != null and enemy.required:
			count += 1
	return count


func has_route() -> bool:
	return not route_points.is_empty()


func is_escort() -> bool:
	return kind == Kind.ESCORT and escorted != null


func has_protected_zone() -> bool:
	return protected_radius > 0.0


func is_duel() -> bool:
	return kind == Kind.DUEL


func is_training() -> bool:
	return kind == Kind.TRAINING


## Список, в котором задание показывается: обычные задания, дуэли или обучение.
func list_id() -> StringName:
	if is_duel():
		return &"duels"
	if is_training():
		return &"training"
	return &"missions"


func is_defense() -> bool:
	return kind == Kind.DEFENSE


## Сколько прорывов разрушают объект: при защите зоны — его прочность, иначе первый же.
func breach_limit() -> int:
	return maxi(zone_strength, 1) if is_defense() else 1


## Волны атак: моменты появления противников по времени от начала (без привязки к маршруту),
## по возрастанию, без повторов.
func wave_delays() -> Array[float]:
	var delays: Array[float] = []
	for enemy: EnemySpawn in enemies:
		if enemy != null and enemy.trigger_point == 0 and not delays.has(enemy.delay):
			delays.append(enemy.delay)
	delays.sort()
	return delays


## Сколько мишеней нужно выбить для выполнения.
func required_hits() -> int:
	if targets_required <= 0:
		return target_count()
	return mini(targets_required, target_count())


func validate() -> PackedStringArray:
	var problems := super.validate()
	if briefing.strip_edges().is_empty():
		problems.append("не задан текст брифинга")
	if String(aircraft_id).is_empty():
		problems.append("не задан aircraft_id")
	if time_limit <= 0.0:
		problems.append("time_limit должен быть больше нуля")
	if target_count() == 0 and kind != Kind.ESCORT and kind != Kind.TRAINING:
		problems.append("нет ни одной цели (drone_orbits, ground_targets, enemies)")
	if targets_required > target_count():
		problems.append("targets_required (%d) больше числа мишеней (%d)" % [targets_required, target_count()])
	for orbit: DroneOrbit in drone_orbits:
		if orbit == null:
			problems.append("пустая запись в drone_orbits")
			continue
		problems.append_array(orbit.validate())
	for enemy: EnemySpawn in enemies:
		if enemy == null:
			problems.append("пустая запись в enemies")
			continue
		problems.append_array(enemy.validate())
	if kind == Kind.DUEL and enemies.is_empty():
		problems.append("дуэль без противника (enemies)")
	if kind == Kind.ESCORT:
		if escorted == null:
			problems.append("сопровождение без ведомого (escorted)")
		else:
			problems.append_array(escorted.validate())
			if not escorted.is_transit():
				problems.append("ведомый должен лететь по маршруту (task = TRANSIT)")
		if enemies.is_empty():
			problems.append("сопровождение без нападающих (enemies)")
	if kind == Kind.PATROL and not has_route():
		problems.append("патрулирование без маршрута (route_points)")
	for enemy: EnemySpawn in enemies:
		if enemy != null and enemy.trigger_point > route_points.size():
			problems.append("противник ждёт точку %d, а в маршруте %d" % [enemy.trigger_point, route_points.size()])
	if kind == Kind.INTERCEPT or kind == Kind.DEFENSE:
		var what := "перехват" if kind == Kind.INTERCEPT else "защита зоны"
		if not has_protected_zone():
			problems.append("%s без охраняемого объекта (protected_radius)" % what)
		if not enemies.any(func(enemy: EnemySpawn) -> bool: return enemy != null and enemy.is_transit()):
			problems.append("%s без самолётов с задачей TRANSIT" % what)
	if kind == Kind.TRAINING:
		if training_steps.is_empty():
			problems.append("обучение без шагов (training_steps)")
		for step: TrainingStep in training_steps:
			if step == null:
				problems.append("пустая запись в training_steps")
				continue
			problems.append_array(step.validate())
			if step.goal in [TrainingStep.Goal.DESTROY, TrainingStep.Goal.DESTROY_ALL, TrainingStep.Goal.SELECT_TARGET] \
					and target_count() == 0:
				problems.append("шаг «%s»: в задании нет целей" % step.text)
	if not WeatherPreset.has(weather):
		problems.append("неизвестная погода «%s» (есть: %s)" % [weather, ", ".join(PackedStringArray(WeatherPreset.ids()))])
	if kind == Kind.DEFENSE and zone_strength < 1:
		problems.append("защита зоны: прочность объекта (zone_strength) меньше единицы")
	return problems
