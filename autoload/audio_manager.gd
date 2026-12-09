extends Node
## Музыка с плавной сменой треков, звуки интерфейса и тональные сигналы предупреждений кабины.
## Сигналы слушают EventBus: звучит самое важное из активных предупреждений (уровень, затем
## порядок появления), остальные ждут своей очереди. Уровень ADVISORY молчит.
## Громкость шин задаёт Settings; шины описаны в default_bus_layout.tres.

const MUSIC_BUS := &"Music"
const UI_BUS := &"UI"
const WARNING_BUS := &"Voice"
const UI_VOICES := 4
const SILENT_DB := -60.0
const SAMPLE_RATE := 22050
const WARNING_VOLUME_DB := -8.0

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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in range(2):
		_music_players.append(_make_player(MUSIC_BUS, "Music%d" % i))
	for i: int in range(UI_VOICES):
		_ui_players.append(_make_player(UI_BUS, "Ui%d" % i))
	_warning_player = _make_player(WARNING_BUS, "Warning")
	_warning_player.volume_db = WARNING_VOLUME_DB
	EventBus.warning_raised.connect(_on_warning_raised)
	EventBus.warning_cleared.connect(_on_warning_cleared)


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


## Строит зацикленный 16-битный моно-сигнал из синусоидальных всплесков с короткими фронтами.
func _synthesize(pattern: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	const FADE_SECONDS := 0.006
	for segment: Vector2 in pattern:
		var count := int(segment.y * SAMPLE_RATE)
		var fade := maxi(int(FADE_SECONDS * SAMPLE_RATE), 1)
		for i in count:
			var sample := 0.0
			if segment.x > 0.0:
				var envelope := minf(minf(float(i) / fade, float(count - i) / fade), 1.0)
				sample = sin(TAU * segment.x * float(i) / SAMPLE_RATE) * envelope * 0.6
			data.append(0)
			data.append(0)
			data.encode_s16(data.size() - 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = data.size() / 2
	return stream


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
