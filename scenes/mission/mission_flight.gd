class_name MissionFlight
extends FlightStage
## Полётная сцена задания: всё из FlightStage плюс мишени (дроны и наземные), загрузка
## и условия из MissionDefinition.
## Самолёт не возвращается после выбывания: это провал задания. По итогам на экране
## остаётся надпись, и через RESULTS_DELAY открывается экран результатов.
## Параметры setup(): mission_id (по умолчанию GameSession.mission_id), aircraft_id (по умолчанию
## выбранный в ангаре, иначе самолёт задания).

const RESULTS_DELAY := 4.0

## Переходить к экрану результатов сам (автопроверка выключает, чтобы остаться в сцене).
var auto_advance: bool = true

var mission: MissionDefinition
var runner: MissionRunner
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


func _on_stage_ready() -> void:
	runner.start(mission)


func _on_aircraft_eliminated() -> void:
	runner.register_eliminated()


func _on_finished(_success: bool) -> void:
	GameSession.results = runner.results()
	if not auto_advance:
		return
	await get_tree().create_timer(RESULTS_DELAY).timeout
	if is_inside_tree():
		SceneRouter.go_to(&"mission_results", {}, false)
