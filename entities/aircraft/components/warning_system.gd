class_name WarningSystem
extends Node
## Система предупреждений самолёта. Десять раз в секунду собирает условия (сваливание,
## близость земли, перегрузка, топливо), назначает уровень и публикует изменения в EventBus.
## Кабина читает active и показывает сообщения, AudioManager слушает шину и играет сигналы.

const CHECK_INTERVAL := 0.1
const RADAR_RANGE := 6000.0
const PULL_UP_TIME := 7.0  ## с до удара, при которой включается «вытягивай»
const PULL_UP_RELEASE_TIME := 9.5
const LOW_ALTITUDE := 300.0  ## м над землёй

const TEXTS: Dictionary[StringName, String] = {
	&"pull_up": "ВЫТЯГИВАЙ",
	&"low_altitude": "МАЛАЯ ВЫСОТА",
	&"stall": "СВАЛИВАНИЕ",
	&"alpha_limit": "ПРЕДЕЛ УГЛА АТАКИ",
	&"over_g": "ПЕРЕГРУЗКА",
	&"fuel_low": "МАЛО ТОПЛИВА",
	&"fuel_critical": "ТОПЛИВО НА ИСХОДЕ",
	&"fuel_out": "ТОПЛИВО ВЫРАБОТАНО",
	&"projectile": "СНАРЯД НА КУРСЕ",
	&"damage": "ПОВРЕЖДЕНИЯ",
	&"ammo_low": "МАЛО ЗАРЯДОВ",
	&"ammo_out": "ПУШКА ПУСТА",
	&"projectiles_out": "СНАРЯДЫ ВЫШЛИ",
	&"flash_out": "ВСПЫШКИ ВЫШЛИ",
}

## Доля зарядов пушки, ниже которой включается «мало зарядов».
const AMMO_LOW_FRACTION := 0.2
## Сколько секунд сообщение о боезапасе звучит как предупреждение (CAUTION), после чего
## остаётся тихой подсказкой (ADVISORY): иначе сигнал гудел бы весь остаток полёта.
const AMMO_ANNOUNCE_TIME := 3.0

var aircraft: Aircraft
## Активные предупреждения: id → уровень (Palette.Alert).
var active: Dictionary[StringName, int] = {}
## Высота над землёй под самолётом, м. INF — земли нет в пределах дальности.
var radar_altitude: float = INF

var _since_check: float = 0.0
var _incoming: Array[Node3D] = []
## Сколько секунд сообщение о боезапасе уже активно: id → время. Условие пропало — запись удаляется.
var _ammo_age: Dictionary[StringName, float] = {}


func setup(owner_aircraft: Aircraft) -> void:
	aircraft = owner_aircraft
	# Пуск снаряды по нашему самолёту: предупреждение живёт, пока снаряд летит.
	EventBus.projectile_launched.connect(_on_projectile_launched)


## Активные предупреждения от самых важных к менее важным.
func sorted_active() -> Array[StringName]:
	var ids: Array[StringName] = active.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return active[a] > active[b] or (active[a] == active[b] and String(a) < String(b)))
	return ids


func text_for(id: StringName) -> String:
	return TEXTS.get(id, String(id))


func highest_level() -> int:
	var level := Palette.Alert.NORMAL as int
	for id: StringName in active:
		level = maxi(level, active[id])
	return level


func _physics_process(delta: float) -> void:
	_since_check += delta
	if _since_check < CHECK_INTERVAL:
		return
	_since_check = 0.0
	_update()


func _exit_tree() -> void:
	if EventBus.projectile_launched.is_connected(_on_projectile_launched):
		EventBus.projectile_launched.disconnect(_on_projectile_launched)
	_apply({})


func _on_projectile_launched(projectile: Node3D, target: Node3D) -> void:
	if target == aircraft:
		_incoming.append(projectile)


func _update() -> void:
	if aircraft == null or not aircraft.alive:
		radar_altitude = INF
		_incoming.clear()
		_ammo_age.clear()
		_apply({})
		return
	radar_altitude = _measure_radar_altitude()

	var model := aircraft.flight_model
	var params := aircraft.definition.flight
	var wanted: Dictionary[StringName, int] = {}

	var sink_rate := -aircraft.linear_velocity.y
	var time_to_impact := radar_altitude / sink_rate if sink_rate > 1.0 else INF
	var pull_up_limit := PULL_UP_RELEASE_TIME if active.has(&"pull_up") else PULL_UP_TIME
	if time_to_impact < pull_up_limit and model.airspeed > 40.0:
		wanted[&"pull_up"] = Palette.Alert.WARNING
	elif radar_altitude < LOW_ALTITUDE and model.airspeed > 40.0:
		wanted[&"low_altitude"] = Palette.Alert.CAUTION

	var stalled := absf(model.alpha) > deg_to_rad(params.stall_alpha_deg)
	var maxed_out_slow := aircraft.flight_control.alpha_limited and model.airspeed < 100.0 and model.alpha > 0.0
	if stalled or maxed_out_slow:
		wanted[&"stall"] = Palette.Alert.WARNING
	elif aircraft.flight_control.alpha_limited:
		wanted[&"alpha_limit"] = Palette.Alert.ADVISORY

	if model.load_factor > params.g_max * 0.98:
		wanted[&"over_g"] = Palette.Alert.CAUTION

	for index in range(_incoming.size() - 1, -1, -1):
		var projectile := _incoming[index]
		if not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			_incoming.remove_at(index)
	if not _incoming.is_empty():
		wanted[&"projectile"] = Palette.Alert.WARNING
	if aircraft.damage_model.fraction() < 0.5:
		wanted[&"damage"] = Palette.Alert.CAUTION

	var fuel := aircraft.propulsion.fuel_fraction()
	if aircraft.propulsion.fuel <= 0.0:
		wanted[&"fuel_out"] = Palette.Alert.WARNING
	elif fuel < 0.1:
		wanted[&"fuel_critical"] = Palette.Alert.WARNING
	elif fuel < 0.25:
		wanted[&"fuel_low"] = Palette.Alert.CAUTION

	_update_ammo(wanted)
	_apply(wanted)


## Боезапас: мало/нет зарядов, нет снарядов на подвеске, нет вспышек. Сообщение есть только
## у того, чем самолёт вообще оснащён (самолёт без пушки не жалуется на пустую пушку).
func _update_ammo(wanted: Dictionary[StringName, int]) -> void:
	var weapons := aircraft.weapon_system
	var gun := weapons.gun_definition
	var conditions: Dictionary[StringName, bool] = {
		&"ammo_low": gun != null and weapons.gun_ammo > 0 \
				and float(weapons.gun_ammo) / gun.ammo <= AMMO_LOW_FRACTION,
		&"ammo_out": gun != null and weapons.gun_ammo <= 0,
		&"projectiles_out": weapons.carries_projectiles() and weapons.available_projectiles().is_empty(),
		&"flash_out": aircraft.definition.flash_count > 0 and aircraft.shield_flash.charges <= 0,
	}
	for id: StringName in conditions:
		if not conditions[id]:
			_ammo_age.erase(id)
			continue
		var age: float = _ammo_age.get(id, 0.0)
		wanted[id] = Palette.Alert.CAUTION if age < AMMO_ANNOUNCE_TIME else Palette.Alert.ADVISORY
		_ammo_age[id] = age + CHECK_INTERVAL


## Приводит active к желаемому набору и сообщает шине о разнице.
func _apply(wanted: Dictionary[StringName, int]) -> void:
	for id: StringName in active.keys():
		if not wanted.has(id):
			active.erase(id)
			if _announces():
				EventBus.warning_cleared.emit(id)
	for id: StringName in wanted:
		if active.get(id, -1) != wanted[id]:
			active[id] = wanted[id]
			if _announces():
				EventBus.warning_raised.emit(id, wanted[id])


## Предупреждения в общую шину (кабина, звук) публикует только самолёт игрока;
## AI-пилот читает active напрямую.
func _announces() -> bool:
	return aircraft != null and aircraft.is_player


## Снаряды, которые сейчас летят в этот самолёт (живые узлы).
func incoming_projectiles() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for projectile in _incoming:
		if is_instance_valid(projectile) and not projectile.is_queued_for_deletion():
			result.append(projectile)
	return result


func _measure_radar_altitude() -> float:
	# Небольшой сдвиг по горизонтали: луч, идущий ровно по ребру треугольников рельефа, может промахнуться.
	var from := aircraft.global_position + Vector3(0.31, 0.0, 0.17)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * RADAR_RANGE)
	query.exclude = [aircraft.get_rid()]
	var hit := aircraft.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	return from.y - (hit["position"] as Vector3).y
