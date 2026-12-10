extends Node3D
## Песочница полёта: тестовый рельеф, небо, самолёт игрока, камера погони и простой HUD.
## Запуск: из главного меню (отладочная сборка) или F6 в редакторе.
## Параметры setup(): aircraft_id — какой самолёт взять из ContentRegistry (по умолчанию striker_s1).

const AIRCRAFT_SCENE := preload("res://entities/aircraft/aircraft.tscn")
const DEFAULT_AIRCRAFT_ID := &"striker_s1"
const SPAWN_ALTITUDE := 2000.0
const SPAWN_SPEED := 200.0  ## м/с
const RESPAWN_DELAY := 3.0
const DRONE_RESPAWN_DELAY := 5.0
## Мишени-дроны: [центр орбиты, радиус, скорость м/с, начальный угол]. Игрок стартует в (0, 2000, 0) курсом на −Z.
const DRONE_ORBITS: Array = [
	[Vector3(0.0, 2100.0, -4500.0), 2500.0, 130.0, PI * 0.5],
	[Vector3(-1500.0, 1800.0, -6000.0), 2000.0, 110.0, PI * 1.5],
	[Vector3(1500.0, 2400.0, -3500.0), 3000.0, 150.0, 0.0],
	# Дальняя мишень за пределами видимости: её видно только на радаре.
	[Vector3(0.0, 3000.0, -28000.0), 3000.0, 200.0, PI * 0.5],
]

## Контрольные точки: [позиция, поворот кольца вокруг вертикали в градусах].
const ROUTE_POINTS: Array = [
	[Vector3(0.0, 2000.0, -2500.0), 0.0],
	[Vector3(1800.0, 2000.0, -5500.0), 20.0],
	[Vector3(0.0, 1800.0, -9000.0), -25.0],
	[Vector3(-2500.0, 1800.0, -6500.0), 60.0],
]

var aircraft_id: StringName = DEFAULT_AIRCRAFT_ID

var _aircraft: Aircraft
var _camera: ChaseCamera
var _cockpit: Cockpit
var _hud: Hud
var _in_cockpit: bool = false
var _respawn_timer: SceneTreeTimer
var _route: CheckpointRoute


func setup(params: Dictionary) -> void:
	aircraft_id = params.get("aircraft_id", DEFAULT_AIRCRAFT_ID)


func _ready() -> void:
	var definition := ContentRegistry.get_definition(&"aircraft", aircraft_id) as AircraftDefinition
	if definition == null:
		push_error("test_flight: нет самолёта «%s» в ContentRegistry" % aircraft_id)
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

	_build_route()
	_spawn()
	_set_view(_cockpit != null)
	for index in DRONE_ORBITS.size():
		_spawn_drone(index)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"sandbox_reset"):
		_spawn()
	elif event.is_action_pressed(&"sandbox_threat"):
		_spawn_threat()
	elif event.is_action_pressed(&"view_toggle") and _cockpit != null:
		_set_view(not _in_cockpit)
	elif event.is_action_pressed(&"pause"):
		if SceneRouter.can_go_back():
			SceneRouter.go_back()
		else:
			get_tree().quit()


func _process(_delta: float) -> void:
	if _aircraft == null:
		return
	var model := _aircraft.flight_model
	DebugOverlay.set_value(&"Скорость", "%d уз   M %.2f" % [roundi(Units.ms_to_knots(model.airspeed)), model.mach])
	DebugOverlay.set_value(&"Высота", "%d фт" % roundi(Units.m_to_feet(model.altitude)))
	DebugOverlay.set_value(&"Атака", "%.1f° (заданная %.1f°)" % [
			rad_to_deg(model.alpha), rad_to_deg(_aircraft.flight_control.alpha_command)])
	DebugOverlay.set_value(&"Перегрузка", "%.1f g (задано %.1f)" % [
			model.load_factor, _aircraft.flight_control.load_command])
	DebugOverlay.set_value(&"Тяга", "%d кН" % roundi(_aircraft.propulsion.thrust / 1000.0))


func _exit_tree() -> void:
	for key: StringName in [&"Скорость", &"Высота", &"Атака", &"Перегрузка", &"Тяга"]:
		DebugOverlay.clear_value(key)


## Начальные условия можно задать из командной строки: godot ... -- altitude=300 speed=90 (метры, м/с).
func _spawn() -> void:
	_respawn_timer = null
	var altitude := SPAWN_ALTITUDE
	var speed := SPAWN_SPEED
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("altitude="):
			altitude = argument.trim_prefix("altitude=").to_float()
		elif argument.begins_with("speed="):
			speed = argument.trim_prefix("speed=").to_float()
	var spawn_transform := Transform3D(Basis.IDENTITY, Vector3(0.0, altitude, 0.0))
	_aircraft.launch(spawn_transform, speed)
	_camera.snap()
	if _route != null:
		_route.start(_aircraft)


## Маршрут для тренировки: четыре точки с плавными поворотами, первая прямо по курсу.
func _build_route() -> void:
	_route = CheckpointRoute.new()
	_route.name = "CheckpointRoute"
	add_child(_route)
	for entry: Array in ROUTE_POINTS:
		_route.add_point(entry[0] as Vector3, 300.0, entry[1] as float)


## Вид из кабины или из-за самолёта; HUD проецируется активной камерой.
func _set_view(cockpit_view: bool) -> void:
	_in_cockpit = cockpit_view and _cockpit != null
	if _in_cockpit:
		_cockpit.set_active(true)
		_hud.camera = _cockpit.camera
	else:
		if _cockpit != null:
			_cockpit.set_active(false)
		_camera.make_current()
		_hud.camera = _camera


## Мишень на круговой орбите: центр, радиус, скорость, начальный угол.
func _spawn_drone(orbit_index: int) -> void:
	var orbit: Array = DRONE_ORBITS[orbit_index]
	var drone := TargetDrone.new()
	drone.name = "Drone%d" % orbit_index
	add_child(drone)
	drone.setup_orbit(orbit[0] as Vector3, orbit[1] as float, orbit[2] as float, orbit[3] as float)
	# Сбитую мишень заменяет новая через несколько секунд.
	drone.removed.connect(func() -> void:
		await get_tree().create_timer(DRONE_RESPAWN_DELAY).timeout
		if is_inside_tree():
			_spawn_drone(orbit_index))


## Тренировочная угроза: снаряд по самолёту игрока из-за хвоста.
## Помогает отработать вспышки (C) и уход с линии полёта снаряда.
func _spawn_threat() -> void:
	var weapon := ContentRegistry.get_definition(&"weapons", &"chase_dart") as WeaponDefinition
	if weapon == null or not _aircraft.alive:
		return
	var basis := _aircraft.global_transform.basis
	var start_position := _aircraft.global_position + basis.z * 3500.0 + Vector3.UP * 100.0
	var direction := (_aircraft.global_position - start_position).normalized()
	var projectile := weapon.scene.instantiate() as Projectile
	projectile.launch_setup(weapon, null, &"enemy", _aircraft.trackable,
			Transform3D(Basis.looking_at(direction, Vector3.UP), start_position),
			_aircraft.linear_velocity + direction * 120.0)
	add_child(projectile)
	EventBus.projectile_launched.emit(projectile, _aircraft)


func _on_destroyed(_source: Node3D) -> void:
	_respawn_timer = get_tree().create_timer(RESPAWN_DELAY)
	var timer := _respawn_timer
	await timer.timeout
	if timer == _respawn_timer:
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
	hint.text = "S/W тангаж  A/D крен  Q/E рыскание  Shift/Ctrl тяга  Пробел пушка  Tab цель  T сброс цели  Enter снаряд  X оружие  C вспышки  F масштаб РЛС  K угроза  V вид  N/M MFD  Backspace заново  Esc выход"
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return hint
