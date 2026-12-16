extends Node
## Музыка с плавной сменой треков, звуки интерфейса, тональные сигналы предупреждений кабины
## и звуки боя (очередь пушки, пуск снаряда, захват цели, взрыв, искры попадания).
## Сигналы слушает EventBus: из предупреждений звучит самое важное из активных (уровень, затем
## порядок появления), остальные ждут своей очереди. Уровень ADVISORY молчит.
## Все звуки боя синтезируются в коде при запуске (внешних файлов нет); зерно шума фиксировано,
## поэтому звук одинаков при каждом запуске. Громкость шин задаёт Settings; шины описаны в
## default_bus_layout.tres.

const MUSIC_BUS := &"Music"
const UI_BUS := &"UI"
const WARNING_BUS := &"Voice"
const UI_VOICES := 4
const SILENT_DB := -60.0
const SAMPLE_RATE := 22050
const WARNING_VOLUME_DB := -8.0
const SFX_BUS := &"SFX"
const SFX_VOICES := 4
const SFX_IDS: Array[StringName] = [&"gun_loop", &"launch", &"explosion", &"spark", &"lock_on", &"lock_lost"]
## Зацикленные звуки двигателя и ветра: громкость и высоту потом задаёт EngineSound.
const ENGINE_IDS: Array[StringName] = [&"engine_rumble", &"engine_whine", &"engine_burner", &"wind"]
const ENGINE_LOOP_SECONDS := 2.0
const ENGINE_SEAM_SECONDS := 0.12  ## нахлёст шума, чтобы стык петли не щёлкал
const MAX_WORLD_SOUNDS := 10  ## одновременно звучащих звуков в точках мира
const SPARK_MIN_INTERVAL_MSEC := 60  ## искры попадания чаще не озвучиваются
const GUN_PULSE_RATE := 25.0  ## условный ритм звука пушки, имп/с (не равен темпу стрельбы)
const GUN_PULSES := 4
const GUN_VOLUME_DB := -8.0
const GUN_FADE_OUT := 0.05
const SYNTH_SEED := 20261210

## Рисунок сигнала: пары (частота Гц, длительность с); частота 0 — пауза. Рисунок повторяется.
const TONE_PATTERNS: Dictionary[StringName, Array] = {
	&"stall": [Vector2(1100.0, 0.12), Vector2(0.0, 0.08)],
	&"pull_up": [Vector2(800.0, 0.25), Vector2(1300.0, 0.25)],
	&"over_g": [Vector2(700.0, 0.15), Vector2(0.0, 0.35)],
	&"projectile": [Vector2(1500.0, 0.07), Vector2(0.0, 0.06), Vector2(1500.0, 0.07), Vector2(0.0, 0.06),
			Vector2(1500.0, 0.07), Vector2(0.0, 0.3)],
}
const CAUTION_PATTERN: Array = [Vector2(660.0, 0.12), Vector2(0.0, 0.1), Vector2(660.0, 0.12), Vector2(0.0, 1.6)]
const WARNING_PATTERN: Array = [Vector2(1000.0, 0.15), Vector2(0.0, 0.15)]

var _warning_player: AudioStreamPlayer
var _active_warnings: Dictionary[StringName, int] = {}  # порядок вставки = порядок появления
var _playing_warning: StringName = &""
var _playing_level: int = -1
var _tone_cache: Dictionary[String, AudioStreamWAV] = {}

var _music_players: Array[AudioStreamPlayer] = []
var _music_tweens: Array[Tween] = [null, null]
var _active_music: int = 0
var _ui_players: Array[AudioStreamPlayer] = []
var _next_ui: int = 0

var _sfx_streams: Dictionary[StringName, AudioStreamWAV] = {}
var _engine_streams: Dictionary[StringName, AudioStreamWAV] = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _next_sfx: int = 0
var _gun_player: AudioStreamPlayer
var _gun_tween: Tween
var _gun_sources: int = 0  # сколько самолётов сейчас ведут очередь
var _world_sounds: int = 0
var _last_spark_msec: int = -SPARK_MIN_INTERVAL_MSEC
## Последний озвученный эффект (для автопроверок).
var last_sfx: StringName = &""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in range(2):
		_music_players.append(_make_player(MUSIC_BUS, "Music%d" % i))
	for i: int in range(UI_VOICES):
		_ui_players.append(_make_player(UI_BUS, "Ui%d" % i))
	_warning_player = _make_player(WARNING_BUS, "Warning")
	_warning_player.volume_db = WARNING_VOLUME_DB
	_gun_player = _make_player(SFX_BUS, "Gun")
	_gun_player.volume_db = GUN_VOLUME_DB
	for i: int in range(SFX_VOICES):
		_sfx_players.append(_make_player(SFX_BUS, "Sfx%d" % i))
	for id: StringName in SFX_IDS:
		sfx_stream(id)  # строим заранее, чтобы первый взрыв не подвесил кадр
	for id: StringName in ENGINE_IDS:
		engine_stream(id)
	EventBus.warning_raised.connect(_on_warning_raised)
	EventBus.warning_cleared.connect(_on_warning_cleared)
	EventBus.gun_started.connect(_on_gun_started)
	EventBus.gun_stopped.connect(_on_gun_stopped)
	EventBus.projectile_launched.connect(_on_projectile_launched)
	EventBus.lock_acquired.connect(_on_lock_acquired)
	EventBus.lock_lost.connect(_on_lock_lost)
	EventBus.impact.connect(_on_impact)


func play_music(stream: AudioStream, fade_time: float = 1.5) -> void:
	var current := _music_players[_active_music]
	if current.playing and current.stream == stream:
		return
	_fade(_active_music, SILENT_DB, fade_time, true)
	_active_music = 1 - _active_music
	var next := _music_players[_active_music]
	next.stream = stream
	next.volume_db = SILENT_DB
	next.play()
	_fade(_active_music, 0.0, fade_time, false)


func stop_music(fade_time: float = 1.5) -> void:
	_fade(_active_music, SILENT_DB, fade_time, true)


func play_ui(stream: AudioStream, volume_db: float = 0.0) -> void:
	var player := _ui_players[_next_ui]
	_next_ui = (_next_ui + 1) % UI_VOICES
	player.stream = stream
	player.volume_db = volume_db
	player.play()


## Звук боя по идентификатору (см. SFX_IDS); строится при первом обращении и кэшируется.
func sfx_stream(id: StringName) -> AudioStreamWAV:
	if not _sfx_streams.has(id):
		_sfx_streams[id] = _build_sfx(id)
	return _sfx_streams[id]


## Петля двигателя или ветра по идентификатору (см. ENGINE_IDS); строится один раз.
func engine_stream(id: StringName) -> AudioStreamWAV:
	if not _engine_streams.has(id):
		_engine_streams[id] = _build_engine(id)
	return _engine_streams[id]


func gun_is_sounding() -> bool:
	return _gun_sources > 0


func is_gun_playing() -> bool:
	return _gun_player.playing


func world_sound_count() -> int:
	return _world_sounds


# Сигналы кабины (пушка, пуск, захват) звучат только для самолёта игрока. От чужих самолётов
# слышны лишь взрывы и попадания — они озвучиваются в своей точке.

## Источник сигнала — самолёт игрока (или не самолёт вовсе, например мишень в проверках).
static func _is_player(node: Node) -> bool:
	return not (node is Aircraft) or (node as Aircraft).is_player


func _on_gun_started(shooter: Node3D) -> void:
	if not _is_player(shooter):
		return
	_gun_sources += 1
	if _gun_tween != null:
		_gun_tween.kill()
		_gun_tween = null
	_gun_player.volume_db = GUN_VOLUME_DB
	if not _gun_player.playing:
		_gun_player.stream = sfx_stream(&"gun_loop")
		_gun_player.play()
	last_sfx = &"gun_loop"


func _on_gun_stopped(shooter: Node3D) -> void:
	if not _is_player(shooter):
		return
	_gun_sources = maxi(_gun_sources - 1, 0)
	if _gun_sources > 0 or not _gun_player.playing:
		return
	# Короткий спад вместо резкой остановки, чтобы не было щелчка.
	_gun_tween = create_tween()
	_gun_tween.tween_property(_gun_player, "volume_db", SILENT_DB, GUN_FADE_OUT)
	_gun_tween.tween_callback(_gun_player.stop)


func _on_projectile_launched(projectile: Node3D, _target: Node3D) -> void:
	var shooter: Node3D = (projectile as Projectile).shooter() if projectile is Projectile else null
	if shooter != null and not _is_player(shooter):
		return
	_play_sfx(&"launch", -2.0)


func _on_lock_acquired(owner: Node3D, _target: Node3D) -> void:
	if not _is_player(owner):
		return
	_play_sfx(&"lock_on", -6.0)


func _on_lock_lost(owner: Node3D) -> void:
	if not _is_player(owner):
		return
	_play_sfx(&"lock_lost", -8.0)


func _on_impact(position: Vector3, kind: StringName) -> void:
	match kind:
		&"explosion":
			_play_at(&"explosion", position, 4.0, 300.0, 9000.0)
		&"spark":
			var now := Time.get_ticks_msec()
			if now - _last_spark_msec < SPARK_MIN_INTERVAL_MSEC:
				return
			_last_spark_msec = now
			_play_at(&"spark", position, -4.0, 60.0, 1500.0)


func _play_sfx(id: StringName, volume_db: float = 0.0) -> void:
	var player := _sfx_players[_next_sfx]
	_next_sfx = (_next_sfx + 1) % SFX_VOICES
	player.stream = sfx_stream(id)
	player.volume_db = volume_db
	player.play()
	last_sfx = id


## Разовый звук в точке мира; плеер сам удаляется по таймеру (не зависит от аудиодрайвера).
func _play_at(id: StringName, position: Vector3, volume_db: float, unit_size: float, max_distance: float) -> void:
	if _world_sounds >= MAX_WORLD_SOUNDS:
		return
	var stream := sfx_stream(id)
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = SFX_BUS
	player.volume_db = volume_db
	player.unit_size = unit_size
	player.max_distance = max_distance
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else self
	parent.add_child(player)
	player.global_position = position
	player.play()
	_world_sounds += 1
	last_sfx = id
	get_tree().create_timer(stream.get_length() + 0.25).timeout.connect(_release_world_sound.bind(player))


func _release_world_sound(player: AudioStreamPlayer3D) -> void:
	_world_sounds = maxi(_world_sounds - 1, 0)
	if is_instance_valid(player):
		player.queue_free()


func _on_warning_raised(warning_id: StringName, level: int) -> void:
	_active_warnings.erase(warning_id)  # повторное появление встаёт в конец очереди
	_active_warnings[warning_id] = level
	_refresh_warning_tone()


func _on_warning_cleared(warning_id: StringName) -> void:
	_active_warnings.erase(warning_id)
	_refresh_warning_tone()


func _refresh_warning_tone() -> void:
	var best := &""
	var best_level := Palette.Alert.CAUTION - 1
	for warning_id: StringName in _active_warnings:
		if _active_warnings[warning_id] >= best_level:
			best = warning_id
			best_level = _active_warnings[warning_id]
	if best.is_empty():
		_playing_warning = &""
		_playing_level = -1
		_warning_player.stop()
		return
	if best == _playing_warning and best_level == _playing_level and _warning_player.playing:
		return
	_playing_warning = best
	_playing_level = best_level
	_warning_player.stream = _tone_for(best, best_level)
	_warning_player.play()


func _tone_for(warning_id: StringName, level: int) -> AudioStreamWAV:
	var key := "%s:%d" % [warning_id, level]
	if not _tone_cache.has(key):
		var pattern: Array = TONE_PATTERNS.get(warning_id, WARNING_PATTERN if level >= Palette.Alert.WARNING else CAUTION_PATTERN)
		_tone_cache[key] = _synthesize(pattern)
	return _tone_cache[key]


## Строит 16-битный моно-сигнал из синусоидальных всплесков с короткими фронтами.
## loop = true — зацикленный сигнал предупреждения, false — разовый.
func _synthesize(pattern: Array, loop: bool = true) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	const FADE_SECONDS := 0.006
	for segment: Vector2 in pattern:
		var count := int(segment.y * SAMPLE_RATE)
		var fade := maxi(int(FADE_SECONDS * SAMPLE_RATE), 1)
		for i in count:
			var sample := 0.0
			if segment.x > 0.0:
				var envelope := minf(minf(float(i) / fade, float(count - i) / fade), 1.0)
				sample = sin(TAU * segment.x * float(i) / SAMPLE_RATE) * envelope * 0.6
			samples.append(sample)
	return _to_wav(samples, loop)


## Переводит вещественные отсчёты в моно-поток. peak > 0 нормирует громкость до этого пика.
func _to_wav(samples: PackedFloat32Array, loop: bool, peak: float = 0.0) -> AudioStreamWAV:
	var gain := 1.0
	if peak > 0.0:
		var top := 0.0001
		for value: float in samples:
			top = maxf(top, absf(value))
		gain = peak / top
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _build_sfx(id: StringName) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = SYNTH_SEED
	match id:
		&"gun_loop":
			return _build_gun_loop(rng)
		&"launch":
			return _build_launch(rng)
		&"explosion":
			return _build_explosion(rng)
		&"spark":
			return _build_spark(rng)
		&"lock_on":
			return _synthesize([Vector2(900.0, 0.07), Vector2(0.0, 0.03), Vector2(1300.0, 0.1)], false)
		&"lock_lost":
			return _synthesize([Vector2(700.0, 0.09), Vector2(0.0, 0.03), Vector2(450.0, 0.13)], false)
	push_error("AudioManager: неизвестный звук %s" % id)
	return null


## Петли двигателя из шума: шум сшивается нахлёстом, поэтому стык не слышен.
func _build_engine(id: StringName) -> AudioStreamWAV:
	# Реактивный двигатель — это шум, а не тоны: гул — низкий шум с неровной громкостью, свист
	# турбины — узкополосный шум (резонатор на белом шуме, у него «живая» высота, а не чистая
	# синусоида), форсаж — широкий рёв с потрескиванием, ветер — шорох. Петля сшита нахлёстом.
	var rng := RandomNumberGenerator.new()
	rng.seed = SYNTH_SEED + 7
	var count := int(ENGINE_LOOP_SECONDS * SAMPLE_RATE)
	var seam := int(ENGINE_SEAM_SECONDS * SAMPLE_RATE)
	var total := count + seam
	var noise := PackedFloat32Array()
	noise.resize(total)
	# Неровность громкости: медленно меняющийся шум (около 5–9 Гц), общий для всей петли.
	var wobble := PackedFloat32Array()
	wobble.resize(total)
	var wob := 0.0
	var low := 0.0
	var low2 := 0.0
	var low3 := 0.0
	var smooth := 0.05
	match id:
		&"engine_burner":
			smooth = 0.22
		&"wind":
			smooth = 0.4
	# Резонаторы свиста: частоты и добротность, пара для биения.
	var f1 := 2350.0
	var f2 := 3450.0
	var r1 := 0.9965
	var r2 := 0.995
	var c1 := 2.0 * r1 * cos(TAU * f1 / SAMPLE_RATE)
	var c2 := 2.0 * r2 * cos(TAU * f2 / SAMPLE_RATE)
	var y1a := 0.0
	var y1b := 0.0
	var y2a := 0.0
	var y2b := 0.0
	for i in total:
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * smooth
		low2 += (low - low2) * 0.5
		low3 += (white - low3) * 0.012
		wob += (rng.randf_range(-1.0, 1.0) - wob) * 0.0009
		wobble[i] = wob
		match id:
			&"wind":
				noise[i] = low - low2  # убираем низ: остаётся шорох
			&"engine_whine":
				var y1 := white * 0.05 + c1 * y1a - r1 * r1 * y1b
				y1b = y1a
				y1a = y1
				var y2 := white * 0.05 + c2 * y2a - r2 * r2 * y2b
				y2b = y2a
				y2a = y2
				noise[i] = y1 + y2 * 0.55 + (white - low) * 0.03
			&"engine_rumble":
				noise[i] = low * 1.3 + low3 * 3.2
			_:
				noise[i] = low
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var value := noise[i]
		var shake := wobble[i]
		if i < seam:
			var mix := float(i) / seam
			value = noise[i] * mix + noise[count + i] * (1.0 - mix)
			shake = wobble[i] * mix + wobble[count + i] * (1.0 - mix)
		match id:
			&"engine_rumble":
				# Неровный гул: громкость качается шумом, а не ровной синусоидой.
				samples[i] = value * (1.0 + shake * 14.0)
			&"engine_whine":
				samples[i] = value * (1.0 + shake * 9.0)
			&"engine_burner":
				var crackle := 1.0 + shake * 12.0
				samples[i] = value * 3.0 * crackle
			&"wind":
				samples[i] = value * 6.0
	return _to_wav(samples, true, 0.8)


## Очередь пушки: ритмичные хлопки из сглаженного шума и низкого удара. Зацикливается.
func _build_gun_loop(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var period := int(SAMPLE_RATE / GUN_PULSE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(period * GUN_PULSES)
	var low := 0.0
	for pulse in GUN_PULSES:
		for i in period:
			var t := float(i) / SAMPLE_RATE
			low += (rng.randf_range(-1.0, 1.0) - low) * 0.35
			var thump := sin(TAU * 95.0 * t) * exp(-t * 45.0)
			samples[pulse * period + i] = low * exp(-t * 70.0) * 0.9 + thump * 0.5
	return _to_wav(samples, true, 0.7)


## Пуск снаряда: шипение, которое густеет (фильтр закрывается), и падающий по тону гул.
func _build_launch(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var count := int(0.9 * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * lerpf(0.5, 0.04, minf(t / 0.6, 1.0))
		phase += TAU * lerpf(320.0, 110.0, minf(t / 0.7, 1.0)) / SAMPLE_RATE
		var envelope := minf(t / 0.04, 1.0) * exp(-t * 3.5)
		samples[i] = (low * 0.9 + sin(phase) * 0.25) * envelope
	return _to_wav(samples, false, 0.75)


## Взрыв: глухой шум с быстрым ударом и затухающим низким гулом.
func _build_explosion(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var count := int(1.5 * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * lerpf(0.14, 0.03, minf(t / 1.2, 1.0))
		phase += TAU * lerpf(75.0, 30.0, minf(t / 1.2, 1.0)) / SAMPLE_RATE
		var attack := minf(t / 0.01, 1.0)
		samples[i] = (low * 4.0 * exp(-t * 3.0) + sin(phase) * exp(-t * 2.2) * 0.8) * attack
	return _to_wav(samples, false, 0.85)


## Искра попадания: короткий сухой щелчок из высокочастотного шума.
func _build_spark(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var count := int(0.07 * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		samples[i] = (noise - previous) * exp(-t * 80.0)
		previous = noise
	return _to_wav(samples, false, 0.6)


func _fade(index: int, target_db: float, duration: float, stop_after: bool) -> void:
	var player := _music_players[index]
	if _music_tweens[index] != null:
		_music_tweens[index].kill()
	if not player.playing:
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", target_db, duration)
	if stop_after:
		tween.tween_callback(player.stop)
	_music_tweens[index] = tween


func _make_player(bus: StringName, player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus
	add_child(player)
	return player
