class_name Aircraft
extends RigidBody3D
## Базовый самолёт: тело с собственным расчётом сил. Корень собирает независимые компоненты
## (аэродинамика, FBW, двигатель) и передаёт им состояние физики. Команды приходят
## только через control_input, поэтому источником может быть игрок, ИИ или повтор.

## Самолёт уничтожен: сбит или разбился о землю. source — кто сбил (null при падении).
signal destroyed(source: Node3D)

## Свои самолёты под управлением AI (ведомый при сопровождении): их показывают стекло и карта.
const FRIENDLY_GROUP := &"friendly_aircraft"
## Все самолёты сцены, живые и обломки: по группе их находят тени на земле и огни.
const GROUP := &"aircraft"

@export var definition: AircraftDefinition
## Самолёт игрока: только он подаёт сигналы кабины (предупреждения, звук пушки, захват) и
## пользуется помощью в прицеливании. У самолётов AI-пилотов — false.
@export var is_player: bool = true
## Сторона для радаров и наведения: свои не видят своих целями.
@export var side: StringName = &"player"

var control_input := ControlInput.new()
var flight_model: FlightModel
var flight_control: FlightControlSystem
var propulsion: Propulsion
var warning_system: WarningSystem
var damage_model: DamageModel
var weapon_system: WeaponSystem
var shield_flash: ShieldFlashKit
var engine_sound: EngineSound
var lights: AircraftLights
var radar: Radar  ## null, если у самолёта нет радара
var trackable: Trackable
var alive: bool = true

var _launch_transform := Transform3D.IDENTITY
var _launch_velocity := Vector3.ZERO
var _launch_pending: bool = false


func _ready() -> void:
	if definition == null:
		push_error("Aircraft: не задано definition")
		set_physics_process(false)
		return
	var params := definition.flight

	flight_model = FlightModel.new()
	flight_model.name = "FlightModel"
	flight_model.setup(params)
	add_child(flight_model)

	flight_control = FlightControlSystem.new()
	flight_control.name = "FlightControl"
	flight_control.setup(params)
	add_child(flight_control)

	propulsion = Propulsion.new()
	propulsion.name = "Propulsion"
	propulsion.setup(params)
	add_child(propulsion)

	damage_model = DamageModel.new()
	damage_model.name = "DamageModel"
	damage_model.setup(definition.hit_points)
	damage_model.destroyed.connect(_on_destroyed)
	add_child(damage_model)

	trackable = Trackable.new()
	trackable.name = "Trackable"
	trackable.side = side
	trackable.radar_size = definition.radar_size
	add_child(trackable)

	warning_system = WarningSystem.new()
	warning_system.name = "WarningSystem"
	warning_system.setup(self)
	add_child(warning_system)

	if definition.model_scene != null:
		($Model as Node3D).add_child(definition.model_scene.instantiate())

	add_to_group(GROUP)

	var effects := AircraftEffects.new()
	add_child(effects)
	effects.setup(self)

	lights = AircraftLights.new()
	add_child(lights)
	lights.setup(self)

	engine_sound = EngineSound.new()
	add_child(engine_sound)
	engine_sound.setup(self)

	weapon_system = WeaponSystem.new()
	weapon_system.name = "WeaponSystem"
	weapon_system.setup(self)
	add_child(weapon_system)

	shield_flash = ShieldFlashKit.new()
	shield_flash.name = "ShieldFlash"
	shield_flash.setup(self)
	add_child(shield_flash)

	if definition.radar != null:
		radar = Radar.new()
		radar.name = "Radar"
		radar.setup(self)
		add_child(radar)

	inertia = params.inertia
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	_update_mass()


## Ставит самолёт в точку с заданным курсом и скоростью, заправляет и возвращает к жизни.
## Вызывается и при первом появлении, и при повторном вылете.
func launch(spawn_transform: Transform3D, speed: float, throttle: float = 0.7) -> void:
	alive = true
	control_input.reset(throttle)
	propulsion.refuel()
	propulsion.power = throttle
	damage_model.reset()
	weapon_system.reset()
	shield_flash.reset()
	if radar != null:
		radar.reset()
	_update_mass()
	_launch_transform = spawn_transform
	_launch_velocity = -spawn_transform.basis.z * speed
	_launch_pending = true
	global_transform = spawn_transform
	reset_physics_interpolation()


func _physics_process(_delta: float) -> void:
	_update_mass()
	# Тепловая заметность растёт с режимом двигателя, на форсаже ещё вдвое-втрое.
	trackable.glow = 0.6 + 1.4 * propulsion.power + (1.0 if propulsion.afterburner_active else 0.0)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _launch_pending:
		_launch_pending = false
		state.transform = _launch_transform
		state.linear_velocity = _launch_velocity
		state.angular_velocity = Vector3.ZERO
	if not alive:
		return
	flight_model.update_kinematics(state)
	var thrust := propulsion.update(state.step, control_input.throttle,
			flight_model.density_ratio, flight_model.mach)
	flight_model.apply_forces(state, mass, thrust)
	state.apply_torque(flight_control.compute_torque(state, flight_model, control_input, mass))


func _update_mass() -> void:
	var total := definition.flight.mass_empty + propulsion.fuel + weapon_system.stores_mass()
	if absf(total - mass) > 1.0:
		mass = total


func _on_body_entered(_body: Node) -> void:
	if alive:
		damage_model.take_damage(INF, null)


func _on_destroyed(source: Node3D) -> void:
	alive = false
	Effects.explosion(self, global_position, 14.0)
	destroyed.emit(source)
