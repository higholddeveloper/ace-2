class_name FlightStage
extends Node3D
## Общая основа полётных сцен: рельеф, небо, самолёт игрока, камера погони, кабина, HUD
## и переключение вида. Песочница и задания наследуют её и добавляют своё:
## мишени, маршрут, условия задания. Порядок в _ready(): мир → самолёт → _build_stage() →
## первый вылет → _on_stage_ready().

const AIRCRAFT_SCENE := preload("res://entities/aircraft/aircraft.tscn")
const DEFAULT_AIRCRAFT_ID := &"striker_s1"
const RESPAWN_DELAY := 3.0
const DEBUG_KEYS: Array[StringName] = [&"Скорость", &"Высота", &"Атака", &"Перегрузка", &"Тяга"]

var aircraft_id: StringName = DEFAULT_AIRCRAFT_ID
var spawn_altitude: float = 2000.0
var spawn_speed: float = 200.0  ## м/с
## Самолёт возвращается в начальную точку после выбывания (в песочнице да, в задании нет).
var respawn_on_elimination: bool = true

var _aircraft: Aircraft
var _camera: ChaseCamera
var _cockpit: Cockpit
var _hud: Hud
var _in_cockpit: bool = false
var _respawn_timer: SceneTreeTimer


func _ready() -> void:
	var definition := ContentRegistry.get_definition(&"aircraft", aircraft_id) as AircraftDefinition
	if definition == null:
		push_error("%s: нет самолёта «%s» в ContentRegistry" % [name, aircraft_id])
		return

	add_child(TestTerrain.new())
	add_child(TargetRegistry.new())
	_build_environment()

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
	return "S/W тангаж  A/D крен  Q/E рыскание  Shift/Ctrl тяга  Пробел пушка  Tab цель  T сброс цели  Enter снаряд  X оружие  C вспышки  F масштаб РЛС  V вид  Esc выход"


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
	return drone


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


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#2d5f86")
	sky_material.sky_horizon_color = Color("#a9c9d2")
	sky_material.ground_horizon_color = Color("#a9c9d2")
	sky_material.ground_bottom_color = Color("#3a4a50")
	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a9c9d2")
	environment.fog_density = 0.00003
	environment.fog_aerial_perspective = 0.4
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	add_child(sun)


func _build_hint() -> Label:
	var hint := Label.new()
	hint.name = "Hint"
	hint.theme_type_variation = &"DimLabel"
	hint.text = _hint_text()
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return hint
