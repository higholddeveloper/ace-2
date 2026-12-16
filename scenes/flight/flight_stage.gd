class_name FlightStage
extends Node3D
## Общая основа полётных сцен: рельеф, небо, самолёт игрока, камера погони, кабина, HUD
## и переключение вида. Песочница и задания наследуют её и добавляют своё:
## мишени, маршрут, условия задания. Порядок в _ready(): мир → самолёт → _build_stage() →
## первый вылет → _on_stage_ready().

const AIRCRAFT_SCENE := preload("res://entities/aircraft/aircraft.tscn")
const SKY_SHADER := preload("res://world/sky/sky.gdshader")
## Ближе к центру карты стоит аэродром.
const AIRFIELD_RADIUS := 2500.0
const DEFAULT_AIRCRAFT_ID := &"striker_s1"
const RESPAWN_DELAY := 3.0
## Наибольшая дальность теней солнца, м (качество high); на других уровнях — GraphicsQuality.
const SHADOW_DISTANCE := 1500.0
const DEBUG_KEYS: Array[StringName] = [&"Скорость", &"Высота", &"Атака", &"Перегрузка", &"Тяга"]
## Группа полётной сцены: по ней приборы кабины (карта) находят сцену.
const GROUP := &"flight_stage"

var aircraft_id: StringName = DEFAULT_AIRCRAFT_ID
var spawn_altitude: float = 2000.0
var spawn_speed: float = 200.0  ## м/с
## Самолёт возвращается в начальную точку после выбывания (в песочнице да, в задании нет).
var respawn_on_elimination: bool = true
## Погода вылета (id набора WeatherPreset): небо, солнце, туман, облака, дождь.
var weather_id: StringName = WeatherPreset.CLEAR

var _aircraft: Aircraft
var _camera: ChaseCamera
var _cockpit: Cockpit
var _hud: Hud
var _in_cockpit: bool = false
var _respawn_timer: SceneTreeTimer
## Зоны мишеней для полётной карты: имя мишени → зона.
var _map_zones: Dictionary[String, MapZone] = {}
var _terrain: TestTerrain
var _forest: Forest
var _weather: Weather
var _ground_shadows: GroundShadows


func _ready() -> void:
	add_to_group(GROUP)
	var definition := ContentRegistry.get_definition(&"aircraft", aircraft_id) as AircraftDefinition
	if definition == null:
		push_error("%s: нет самолёта «%s» в ContentRegistry" % [name, aircraft_id])
		return

	_terrain = TestTerrain.new()
	add_child(_terrain)
	add_child(TargetRegistry.new())
	_build_environment()
	_build_world()

	_aircraft = AIRCRAFT_SCENE.instantiate() as Aircraft
	_aircraft.definition = definition
	_aircraft.destroyed.connect(_on_destroyed)
	add_child(_aircraft)

	var input_source := PlayerInputSource.new()
	input_source.name = "PlayerInput"
	input_source.target = _aircraft
	add_child(input_source)

	_camera = ChaseCamera.new()
	_camera.name = "ChaseCamera"
	_camera.target = _aircraft
	add_child(_camera)

	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HudLayer"
	add_child(hud_layer)
	_hud = Hud.new()
	_hud.name = "Hud"
	_hud.aircraft = _aircraft
	_hud.camera = _camera
	hud_layer.add_child(_hud)
	hud_layer.add_child(_build_hint())

	if definition.cockpit_scene != null:
		_cockpit = definition.cockpit_scene.instantiate() as Cockpit
		_cockpit.aircraft = _aircraft
		_aircraft.add_child(_cockpit)

	_build_stage()
	_spawn()
	_set_view(_cockpit != null)
	_on_stage_ready()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"view_toggle") and _cockpit != null:
		_set_view(not _in_cockpit)
	elif event.is_action_pressed(&"pause"):
		if SceneRouter.can_go_back():
			SceneRouter.go_back()
		else:
			get_tree().quit()


func _process(_delta: float) -> void:
	if _aircraft == null:
		return
	if _in_cockpit:
		_place_hint(true)  # панель могла сместиться при изменении размера окна
	var model := _aircraft.flight_model
	DebugOverlay.set_value(&"Скорость", "%d км/ч   M %.2f" % [roundi(Units.ms_to_kmh(model.airspeed)), model.mach])
	DebugOverlay.set_value(&"Высота", "%d м" % roundi(model.altitude))
	DebugOverlay.set_value(&"Атака", "%.1f° (заданная %.1f°)" % [
			rad_to_deg(model.alpha), rad_to_deg(_aircraft.flight_control.alpha_command)])
	DebugOverlay.set_value(&"Перегрузка", "%.1f g (задано %.1f)" % [
			model.load_factor, _aircraft.flight_control.load_command])
	DebugOverlay.set_value(&"Тяга", "%d кН" % roundi(_aircraft.propulsion.thrust / 1000.0))


func _exit_tree() -> void:
	for key: StringName in DEBUG_KEYS:
		DebugOverlay.clear_value(key)


# --- Точки расширения для наследников ---

## Добавить объекты сцены (мишени, маршрут) до первого вылета.
func _build_stage() -> void:
	pass


## Сцена собрана, самолёт в воздухе.
func _on_stage_ready() -> void:
	pass


## Вызывается после каждого вылета (первого и повторных).
func _on_spawned() -> void:
	pass


## Самолёт игрока выбыл.
func _on_aircraft_eliminated() -> void:
	pass


func _hint_text() -> String:
	return "S/W тангаж  A/D крен  Q/E рыскание  Shift/Ctrl тяга  Пробел пушка  Tab цель  T сброс цели  Enter пуск/сброс  X снаряд/бомба  C вспышки  F масштаб РЛС  V вид  Esc выход"


# --- Общая работа сцены ---

## Вылет из начальной точки курсом на −Z.
func _spawn() -> void:
	_respawn_timer = null
	var spawn_transform := Transform3D(Basis.IDENTITY, Vector3(0.0, spawn_altitude, 0.0))
	_aircraft.launch(spawn_transform, spawn_speed)
	_camera.snap()
	_on_spawned()


## Мишень на круговой орбите: центр, радиус, скорость, начальный угол (рад).
func _spawn_drone(drone_name: String, center: Vector3, radius: float, speed: float, start_angle: float) -> TargetDrone:
	var drone := TargetDrone.new()
	drone.name = drone_name
	add_child(drone)
	drone.setup_orbit(center, radius, speed, start_angle)
	_register_map_zone(drone_name, center, radius, drone)
	return drone


## Наземная мишень на земле в точке (x, z) карты; высоту берёт у рельефа.
func _spawn_ground_target(target_name: String, at: Vector2, yaw_deg: float = 0.0) -> GroundTarget:
	_terrain.add_clearing(at, 220.0)
	var target := GroundTarget.new()
	target.name = target_name
	add_child(target)
	target.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(at.x, ground_height(at), at.y))
	if _map_zones.has(target_name):
		_map_zones[target_name].attach(target)
	else:
		_map_zones[target_name] = MapZone.new(at, GroundTarget.RING_RADIUS, target, MapZone.Kind.POINT)
	return target


## Высота рельефа в точке (x, z), м.
func ground_height(at: Vector2) -> float:
	return _terrain.surface_height(at.x, at.y) if _terrain != null else 0.0


## Зоны мишеней для полётной карты, в порядке появления.
func map_zones() -> Array[MapZone]:
	var zones: Array[MapZone] = []
	zones.assign(_map_zones.values())
	return zones


## Отмечает на карте район орбиты мишени. Мишень с тем же именем (повторное появление)
## занимает свою прежнюю зону.
func _register_map_zone(target_name: String, center: Vector3, radius: float, target: Node) -> void:
	if _map_zones.has(target_name):
		_map_zones[target_name].attach(target)
	else:
		_map_zones[target_name] = MapZone.new(Vector2(center.x, center.z), radius, target)


## Вид из кабины или из-за самолёта; HUD проецируется активной камерой.
func _set_view(cockpit_view: bool) -> void:
	_in_cockpit = cockpit_view and _cockpit != null
	if _in_cockpit:
		_cockpit.set_active(true)
		_hud.camera = _cockpit.camera
		_hud.window_rect_source = _cockpit.hud_rect
	else:
		if _cockpit != null:
			_cockpit.set_active(false)
		_camera.make_current()
		_hud.camera = _camera
		_hud.window_rect_source = Callable()
	_place_hint(_in_cockpit)


## Подсказка по клавишам: внизу экрана, а в кабине — мелко в верхней полосе панели,
## чтобы не перекрывать приборы.
func _place_hint(in_cockpit: bool) -> void:
	var hint := get_node_or_null("HudLayer/Hint") as Label
	if hint == null:
		return
	if in_cockpit:
		hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
		hint.grow_vertical = Control.GROW_DIRECTION_END
		hint.add_theme_font_size_override(&"font_size", 12)
		hint.position = _cockpit.panel.glass_rect().position + Vector2(-90.0, -78.0)
	else:
		hint.remove_theme_font_size_override(&"font_size")
		hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
		hint.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _on_destroyed(_source: Node3D) -> void:
	_on_aircraft_eliminated()
	if not respawn_on_elimination:
		return
	_respawn_timer = get_tree().create_timer(RESPAWN_DELAY)
	var timer := _respawn_timer
	await timer.timeout
	if timer == _respawn_timer and is_inside_tree():
		_spawn()


## Аэродром в центре, лес вокруг камеры и кучевые облака.
func _build_world() -> void:
	add_child(GroundBase.airfield(_terrain, Vector2.ZERO))
	_forest = Forest.new()
	_forest.name = "Forest"
	_forest.terrain = _terrain
	add_child(_forest)
	var clouds := CloudField.new()
	clouds.name = "Clouds"
	clouds.preset = WeatherPreset.get_preset(weather_id)
	add_child(clouds)
	if _weather != null:
		_weather.bind_clouds(clouds)


## База (склады, баки) у охраняемого объекта или точки назначения. Объект в центре карты —
## это сам аэродром, второй базы там не нужно.
func _add_depot(at: Vector2) -> void:
	if at.length() < AIRFIELD_RADIUS:
		return
	add_child(GroundBase.depot(_terrain, at))


func _build_environment() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	# Облака в шейдере неба зависят от положения камеры; без этого режима карта отражений
	# пересчитывалась бы каждый кадр.
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 6.0
	environment.fog_enabled = true
	environment.fog_light_color = Color("#b3cbd8")
	environment.fog_density = 0.000022
	environment.fog_aerial_perspective = 0.5
	environment.fog_sky_affect = 0.25
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_color = Color("#fff3df")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	# Тени солнца: на high четыре каскада до 1500 м (самолёт, ангары и деревья вблизи резкие,
	# холмы вдали мягкие), на low два каскада до 350 м; у границы тени плавно сходят на нет.
	# Дальше тени облаков и самолётов рисует шейдер местности.
	var four_splits: bool = GraphicsQuality.value("shadow_splits") >= 4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four_splits \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = GraphicsQuality.value("shadow_distance")
	sun.directional_shadow_split_1 = 0.04 if four_splits else 0.2
	sun.directional_shadow_split_2 = 0.14
	sun.directional_shadow_split_3 = 0.4
	sun.directional_shadow_fade_start = 0.85
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	add_child(sun)

	_weather = Weather.new()
	_weather.name = "Weather"
	_weather.preset = WeatherPreset.get_preset(weather_id)
	_weather.environment = environment
	_weather.sky_material = sky_material
	_weather.sun = sun
	_weather.terrain = _terrain
	add_child(_weather)
	_ground_shadows = GroundShadows.new()
	_ground_shadows.name = "GroundShadows"
	_ground_shadows.terrain = _terrain
	add_child(_ground_shadows)


func _build_hint() -> Label:
	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"DimLabel"
	hint.text = _hint_text()
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return hint
