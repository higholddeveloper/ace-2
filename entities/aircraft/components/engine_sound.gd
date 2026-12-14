class_name EngineSound
extends Node
## Звук самолёта: гул и свист двигателя по режиму, рёв форсажа и шум ветра по скорости.
## У самолёта игрока звук плоский (слышен везде одинаково), у самолётов AI — в точке мира,
## с затуханием по дальности и допплером. Петли строит AudioManager, здесь меняются только
## громкость и высота тона. Плееры работают всегда, выключенный двигатель просто тихий.

const SILENT_DB := -80.0
const FOLLOW_RATE := 4.0  ## насколько быстро громкость и тон догоняют режим, 1/с
const WIND_START_SPEED := 40.0  ## м/с, медленнее ветра не слышно
const WIND_FULL_SPEED := 350.0  ## м/с, при такой скорости ветер громче всего
const WORLD_UNIT_SIZE := 120.0
const WORLD_MAX_DISTANCE := 7000.0
const PLAYER_OFFSET_DB := 0.0
const WORLD_OFFSET_DB := 6.0  ## у точечного звука запас на затухание

var aircraft: Aircraft
var rumble_db: float = SILENT_DB
var whine_db: float = SILENT_DB
var burner_db: float = SILENT_DB
var wind_db: float = SILENT_DB
var rumble_pitch: float = 1.0
var whine_pitch: float = 1.0
var wind_pitch: float = 1.0

var _players: Dictionary[StringName, Node] = {}
var _offset_db: float = 0.0


func setup(owner_aircraft: Aircraft) -> void:
	aircraft = owner_aircraft
	name = "EngineSound"
	var positional := not aircraft.is_player
	_offset_db = WORLD_OFFSET_DB if positional else PLAYER_OFFSET_DB
	for id: StringName in AudioManager.ENGINE_IDS:
		if positional and id == &"wind":
			continue  # шум ветра слышит только пилот
		var player := _make_player(positional, id)
		_players[id] = player
		add_child(player)
		player.call(&"play")


func has_player(id: StringName) -> bool:
	return _players.has(id)


func _make_player(positional: bool, id: StringName) -> Node:
	var stream := AudioManager.engine_stream(id)
	if not positional:
		var flat := AudioStreamPlayer.new()
		flat.name = String(id)
		flat.bus = AudioManager.SFX_BUS
		flat.stream = stream
		flat.volume_db = SILENT_DB
		return flat
	var spatial := AudioStreamPlayer3D.new()
	spatial.name = String(id)
	spatial.bus = AudioManager.SFX_BUS
	spatial.stream = stream
	spatial.volume_db = SILENT_DB
	spatial.unit_size = WORLD_UNIT_SIZE
	spatial.max_distance = WORLD_MAX_DISTANCE
	spatial.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	return spatial


func _process(delta: float) -> void:
	if aircraft == null or not aircraft.is_inside_tree() or aircraft.propulsion == null:
		return
	update_targets(delta)
	_apply()


## Считает целевые громкость и высоту и подтягивает к ним текущие. Вынесено отдельно, чтобы
## проверка могла вызывать без аудио.
func update_targets(delta: float) -> void:
	var running := aircraft.alive and aircraft.propulsion.fuel > 0.0
	var power := clampf(aircraft.propulsion.power, 0.0, 1.0) if running else 0.0
	var burner := running and aircraft.propulsion.afterburner_active
	var speed := 0.0
	if aircraft.flight_model != null:
		speed = aircraft.flight_model.airspeed
	var follow := clampf(delta * FOLLOW_RATE, 0.0, 1.0)

	var rumble_target := (-22.0 + 10.0 * power) if running else SILENT_DB
	var whine_target := (-36.0 + 16.0 * power * power) if running else SILENT_DB
	var burner_target := -15.0 if burner else SILENT_DB
	var share := clampf((speed - WIND_START_SPEED) / (WIND_FULL_SPEED - WIND_START_SPEED), 0.0, 1.0)
	var wind_target := SILENT_DB
	if aircraft.alive and share >= 0.02:
		wind_target = linear_to_db(share * share * 0.25)

	rumble_db = lerpf(rumble_db, rumble_target, follow)
	whine_db = lerpf(whine_db, whine_target, follow)
	burner_db = lerpf(burner_db, burner_target, follow * 1.5)
	wind_db = lerpf(wind_db, wind_target, follow)
	rumble_pitch = lerpf(rumble_pitch, 0.65 + 0.7 * power, follow)
	whine_pitch = lerpf(whine_pitch, 0.7 + 0.9 * power, follow)
	wind_pitch = lerpf(wind_pitch, 0.8 + 0.5 * share, follow)


func _apply() -> void:
	_tune(&"engine_rumble", rumble_db, rumble_pitch)
	_tune(&"engine_whine", whine_db, whine_pitch)
	_tune(&"engine_burner", burner_db, 1.0)
	_tune(&"wind", wind_db, wind_pitch)


func _tune(id: StringName, volume_db: float, pitch: float) -> void:
	if not _players.has(id):
		return
	var player := _players[id]
	player.set(&"volume_db", maxf(volume_db + _offset_db, SILENT_DB))
	player.set(&"pitch_scale", pitch)
