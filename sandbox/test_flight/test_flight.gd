extends FlightStage
## Песочница полёта: всё из FlightStage плюс мишени-дроны (сбитая возвращается через
## несколько секунд), учебный маршрут из 4 контрольных точек и тренировочная угроза (K).
## Запуск: из главного меню (отладочная сборка) или F6 в редакторе.
## Параметры setup(): aircraft_id — какой самолёт взять из ContentRegistry (по умолчанию striker_s1).
## Начальные условия можно задать из командной строки: godot ... -- altitude=300 speed=90 (метры, м/с).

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

var _route: CheckpointRoute


func setup(params: Dictionary) -> void:
	aircraft_id = params.get("aircraft_id", DEFAULT_AIRCRAFT_ID)


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("altitude="):
			spawn_altitude = argument.trim_prefix("altitude=").to_float()
		elif argument.begins_with("speed="):
			spawn_speed = argument.trim_prefix("speed=").to_float()
	super._ready()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"sandbox_reset"):
		_spawn()
	elif event.is_action_pressed(&"sandbox_threat"):
		_spawn_threat()
	else:
		super._unhandled_input(event)


func _hint_text() -> String:
	return "S/W тангаж  A/D крен  Q/E рыскание  Shift/Ctrl тяга  Пробел пушка  Tab цель  T сброс цели  Enter снаряд  X оружие  C вспышки  F масштаб РЛС  K угроза  V вид  Backspace заново  Esc выход"


## Маршрут для тренировки: четыре точки с плавными поворотами, первая прямо по курсу.
func _build_stage() -> void:
	_route = CheckpointRoute.new()
	_route.name = "CheckpointRoute"
	add_child(_route)
	for entry: Array in ROUTE_POINTS:
		_route.add_point(entry[0] as Vector3, 300.0, entry[1] as float)


func _on_stage_ready() -> void:
	for index in DRONE_ORBITS.size():
		_spawn_orbit_drone(index)


func _on_spawned() -> void:
	if _route != null:
		_route.start(_aircraft)


func _spawn_orbit_drone(orbit_index: int) -> void:
	var orbit: Array = DRONE_ORBITS[orbit_index]
	var drone := _spawn_drone("Drone%d" % orbit_index, orbit[0] as Vector3, orbit[1] as float,
			orbit[2] as float, orbit[3] as float)
	# Сбитую мишень заменяет новая через несколько секунд.
	drone.removed.connect(func() -> void:
		await get_tree().create_timer(DRONE_RESPAWN_DELAY).timeout
		if is_inside_tree():
			_spawn_orbit_drone(orbit_index))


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
