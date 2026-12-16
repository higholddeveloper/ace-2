class_name MissionFlight
extends FlightStage
## Полётная сцена задания: всё из FlightStage плюс мишени (дроны и наземные), вражеские
## самолёты с AI-пилотами (часть появляется позже — волнами или у точек маршрута), свой ведомый
## при сопровождении, маршрут патрулирования, загрузка и условия из MissionDefinition.
## Обучение: инструктор (TrainingCoach) ведёт по шагам урока.
## Защита зоны: штурмовик, дошедший до объекта, бомбит его (минус прочность) и уходит домой;
## догнать его можно — это бонусные очки.
## Самолёт не возвращается после выбывания: это провал задания. По итогам на экране
## остаётся надпись, и через RESULTS_DELAY открывается экран результатов.
## Параметры setup(): mission_id (по умолчанию GameSession.mission_id), aircraft_id (по умолчанию
## выбранный в ангаре, иначе самолёт задания).

const RESULTS_DELAY := 4.0
const WRECK_LIFETIME := 6.0  ## с: сбитый противник падает, затем убирается со сцены
const ENEMY_SIDE := &"enemy"
## Штурмовик, отбомбившийся по объекту (метка на самолёте): он больше не цель задания.
const SPENT_META := &"spent"
## м: ушедший домой штурмовик убирается со сцены в этом радиусе от точки, откуда пришёл.
const HOME_RADIUS := 1500.0

## Переходить к экрану результатов сам (автопроверка выключает, чтобы остаться в сцене).
var auto_advance: bool = true

var mission: MissionDefinition
var runner: MissionRunner
## Вражеские самолёты задания (живые и падающие).
var enemies: Array[Aircraft] = []
## Свой ведомый (задание на сопровождение), иначе null.
var escorted_aircraft: Aircraft
## Маршрут патрулирования, иначе null.
var route: CheckpointRoute
## Инструктор задания-обучения, иначе null.
var coach: TrainingCoach
var _chosen_aircraft: StringName = &""


func setup(params: Dictionary) -> void:
	var mission_id: StringName = params.get("mission_id", GameSession.mission_id)
	mission = ContentRegistry.get_definition(&"missions", mission_id) as MissionDefinition
	_chosen_aircraft = params.get("aircraft_id", &"")
	auto_advance = params.get("auto_advance", true)


func _ready() -> void:
	if mission == null:
		mission = ContentRegistry.get_definition(&"missions", GameSession.mission_id) as MissionDefinition
	if mission == null:
		push_error("mission_flight: задание «%s» не найдено" % GameSession.mission_id)
		return
	GameSession.mission_id = mission.id
	aircraft_id = chosen_aircraft(mission, _chosen_aircraft)
	GameSession.aircraft_id = aircraft_id
	GameSession.results.clear()
	spawn_altitude = mission.spawn_altitude
	spawn_speed = mission.spawn_speed
	respawn_on_elimination = false
	weather_id = mission.weather
	super._ready()


## Самолёт вылета: из параметров, иначе выбранный в ангаре, иначе самолёт задания.
static func chosen_aircraft(for_mission: MissionDefinition, requested: StringName) -> StringName:
	for candidate: StringName in [requested, GameSession.aircraft_id]:
		if not candidate.is_empty() and ContentRegistry.get_definition(&"aircraft", candidate) != null:
			return candidate
	return for_mission.aircraft_id


func _build_stage() -> void:
	runner = MissionRunner.new()
	runner.name = "MissionRunner"
	runner.finished.connect(_on_finished)
	add_child(runner)
	for index in mission.drone_orbits.size():
		var orbit := mission.drone_orbits[index]
		var drone := _spawn_drone("Drone%d" % index, orbit.center, orbit.radius, orbit.speed,
				deg_to_rad(orbit.start_angle_deg))
		drone.removed.connect(runner.register_hit)
	for index in mission.ground_targets.size():
		var target := _spawn_ground_target("Ground%d" % index, mission.ground_targets[index], 30.0 * index)
		target.removed.connect(runner.register_hit)
	if not mission.loadout.is_empty():
		_aircraft.weapon_system.set_loadout(mission.loadout)
	if mission.has_protected_zone():
		_map_zones["Protected"] = MapZone.new(mission.protected_zone, mission.protected_radius, self, MapZone.Kind.PROTECTED)
		_add_depot(mission.protected_zone)
	if mission.is_escort():
		_spawn_escorted(mission.escorted)
	if mission.has_route():
		_build_route()
	if mission.is_training():
		coach = TrainingCoach.new()
		coach.name = "TrainingCoach"
		coach.steps = mission.training_steps
		coach.aircraft = _aircraft
		coach.runner = runner
		add_child(coach)
	for index in mission.enemies.size():
		var spawn := mission.enemies[index]
		if spawn.trigger_point > 0:
			continue  # появится у точки маршрута
		if spawn.delay <= 0.0:
			_spawn_enemy(index, spawn)
		else:
			get_tree().create_timer(spawn.delay, false, true).timeout.connect(_spawn_wave_enemy.bind(index, spawn))


func _physics_process(_delta: float) -> void:
	if runner == null or escorted_aircraft == null or not is_instance_valid(escorted_aircraft):
		return
	if escorted_aircraft.alive:
		runner.escort_health = escorted_aircraft.damage_model.fraction()
	var flat := Vector2(escorted_aircraft.global_position.x, escorted_aircraft.global_position.z)
	runner.escort_distance = maxf(flat.distance_to(mission.escorted.destination) - mission.escort_arrive_radius, 0.0)


## Маршрут патрулирования: кольца по порядку, каждое повёрнуто поперёк курса от предыдущей точки.
func _build_route() -> void:
	route = CheckpointRoute.new()
	route.name = "CheckpointRoute"
	add_child(route)
	var previous := Vector3(0.0, mission.spawn_altitude, 0.0)
	for point in mission.route_points:
		var course := point - previous
		var heading := rad_to_deg(atan2(course.x, -course.z))
		route.add_point(point, mission.route_radius, -heading)
		previous = point
	route.progressed.connect(_on_route_progressed)


func _on_route_progressed(reached: int, _total: int) -> void:
	for index in mission.enemies.size():
		var spawn := mission.enemies[index]
		if spawn.trigger_point != reached:
			continue
		if spawn.delay <= 0.0:
			_spawn_enemy(index, spawn)
		else:
			get_tree().create_timer(spawn.delay, false, true).timeout.connect(_spawn_wave_enemy.bind(index, spawn))
	# Сначала противники, потом счёт: последняя точка не должна завершить задание раньше них.
	runner.register_route_point(reached)


## Свой ведомый: летит к точке назначения, на карте и стекле — синяя метка.
func _spawn_escorted(spawn: EnemySpawn) -> Aircraft:
	var wingman := AIRCRAFT_SCENE.instantiate() as Aircraft
	wingman.name = "Escorted"
	wingman.definition = ContentRegistry.get_definition(&"aircraft", spawn.aircraft_id) as AircraftDefinition
	wingman.is_player = false
	wingman.side = _aircraft.side
	add_child(wingman)
	wingman.add_to_group(Aircraft.FRIENDLY_GROUP)
	if not spawn.loadout.is_empty():
		wingman.weapon_system.set_loadout(spawn.loadout)
	wingman.launch(spawn.spawn_transform(), spawn.speed, 0.85)

	var pilot := AiPilotSource.new()
	pilot.name = "AiPilot"
	pilot.aircraft = wingman
	pilot.profile = spawn.pilot_for_spawn()
	pilot.task = AiPilotSource.Task.TRANSIT
	pilot.destination = spawn.destination_point()
	pilot.cruise_speed = spawn.speed
	pilot.arrive_radius = mission.escort_arrive_radius
	pilot.destination_reached.connect(runner.register_delivered)
	wingman.add_child(pilot)

	_map_zones["Destination"] = MapZone.new(spawn.destination, mission.escort_arrive_radius, self, MapZone.Kind.DESTINATION)
	_add_depot(spawn.destination)
	wingman.destroyed.connect(_on_escorted_destroyed.bind(wingman))
	escorted_aircraft = wingman
	return wingman


func _on_escorted_destroyed(_source: Node3D, wingman: Aircraft) -> void:
	runner.register_escort_lost()
	var registry := TargetRegistry.find(self)
	if registry != null:
		registry.unregister(wingman.trackable)


## Волна: противник появляется по таймеру, если задание ещё идёт.
func _spawn_wave_enemy(index: int, spawn: EnemySpawn) -> void:
	if runner != null and runner.is_running():
		_spawn_enemy(index, spawn)


## Вражеский самолёт с AI-пилотом. Обязательный сбит — засчитывается как цель, прикрытие — очки.
## Задача TRANSIT: летит к своей точке назначения; дошёл до охраняемого объекта — прорыв.
func _spawn_enemy(index: int, spawn: EnemySpawn) -> Aircraft:
	var enemy := AIRCRAFT_SCENE.instantiate() as Aircraft
	enemy.name = "Enemy%d" % index
	enemy.definition = ContentRegistry.get_definition(&"aircraft", spawn.aircraft_id) as AircraftDefinition
	enemy.is_player = false
	enemy.side = ENEMY_SIDE
	add_child(enemy)
	if not spawn.loadout.is_empty():
		enemy.weapon_system.set_loadout(spawn.loadout)
	enemy.launch(spawn.spawn_transform(), spawn.speed, 0.85)

	var pilot := AiPilotSource.new()
	pilot.name = "AiPilot"
	pilot.aircraft = enemy
	pilot.profile = spawn.pilot_for_spawn()
	pilot.task = spawn.task
	if spawn.is_transit():
		pilot.destination = spawn.destination_point()
		pilot.cruise_speed = spawn.speed
		if mission.has_protected_zone():
			pilot.arrive_radius = mission.protected_radius
			pilot.destination_reached.connect(_on_enemy_reached.bind(enemy, pilot, spawn))
	elif spawn.attacks == EnemySpawn.Attack.ESCORTED and escorted_aircraft != null and escorted_aircraft.alive:
		pilot.target = escorted_aircraft.trackable
	else:
		pilot.target = _aircraft.trackable
	enemy.add_child(pilot)

	enemy.destroyed.connect(_on_enemy_destroyed.bind(enemy, spawn.required))
	enemies.append(enemy)
	return enemy


## Штурмовик дошёл до охраняемого объекта (или, отбомбившись, вернулся домой).
func _on_enemy_reached(enemy: Aircraft, pilot: AiPilotSource, spawn: EnemySpawn) -> void:
	if not is_instance_valid(enemy) or not enemy.alive:
		return
	if enemy.has_meta(SPENT_META):
		_retire_enemy(enemy)
		return
	runner.register_breach()
	if not mission.is_defense():
		return
	_bomb_zone()
	enemy.set_meta(SPENT_META, true)
	pilot.destination = spawn.position
	pilot.arrive_radius = HOME_RADIUS
	pilot.arrived = false


## Разрывы на объекте: видно, что штурмовик отбомбился.
func _bomb_zone() -> void:
	for index in 3:
		var offset := Vector2.from_angle(randf() * TAU) * randf() * mission.protected_radius * 0.4
		var at := mission.protected_zone + offset
		Effects.explosion(self, Vector3(at.x, ground_height(at) + 5.0, at.y), 40.0)


## Ушедший домой штурмовик пропадает со сцены и с радаров.
func _retire_enemy(enemy: Aircraft) -> void:
	var registry := TargetRegistry.find(self)
	if registry != null:
		registry.unregister(enemy.trackable)
	enemies.erase(enemy)
	enemy.queue_free()


func _on_enemy_destroyed(_source: Node3D, enemy: Aircraft, required: bool) -> void:
	if required and not enemy.has_meta(SPENT_META):
		runner.register_hit()
	else:
		runner.register_bonus_hit()
	# Обломки больше не цель: радары и снаряды о них забывают сразу.
	var registry := TargetRegistry.find(self)
	if registry != null:
		registry.unregister(enemy.trackable)
	await get_tree().create_timer(WRECK_LIFETIME).timeout
	if is_instance_valid(enemy):
		enemies.erase(enemy)
		enemy.queue_free()


func _on_spawned() -> void:
	if route != null:
		route.start(_aircraft)


func _on_stage_ready() -> void:
	runner.start(mission)
	if coach != null:
		coach.begin()


func _on_aircraft_eliminated() -> void:
	runner.register_eliminated()


func _on_finished(_success: bool) -> void:
	GameSession.results = runner.results()
	if not auto_advance:
		return
	await get_tree().create_timer(RESULTS_DELAY).timeout
	if is_inside_tree():
		SceneRouter.go_to(&"mission_results", {}, false)
