extends Node
## Проверка звуков боя без графики и без прослушивания: потоки построены и не пусты, сигналы
## EventBus включают и выключают звуки, самолёт игрока подаёт сигналы пушки, звуки в мире
## ограничены по числу и убираются. Тембр на слух проверяется вручную в sandbox/test_flight.
## Запускается как сцена (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_sounds.tscn

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _check(condition: bool, text: String) -> void:
	if condition:
		print("  OK   ", text)
	else:
		print("  FAIL ", text)
		_failures += 1


func _run() -> void:
	_check_streams()
	await _check_gun_signals()
	await _check_world_sounds()
	_check_one_shots()
	await _check_aircraft_gun()
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _peak(stream: AudioStreamWAV) -> int:
	var top := 0
	for i in range(0, stream.data.size(), 2):
		top = maxi(top, absi(stream.data.decode_s16(i)))
	return top


func _check_streams() -> void:
	print("\n== Построенные звуки")
	for id: StringName in AudioManager.SFX_IDS:
		var stream := AudioManager.sfx_stream(id)
		_check(stream != null and stream.data.size() > 0, "%s: поток не пуст" % id)
		if stream == null:
			continue
		_check(stream.format == AudioStreamWAV.FORMAT_16_BITS and not stream.stereo, "%s: 16 бит, моно" % id)
		_check(_peak(stream) > 3000, "%s: не тишина (пик %d из 32767)" % [id, _peak(stream)])
	var gun := AudioManager.sfx_stream(&"gun_loop")
	_check(gun.loop_mode == AudioStreamWAV.LOOP_FORWARD and gun.get_length() > 0.1 and gun.get_length() < 0.3,
			"очередь пушки зациклена, длина %.2f с" % gun.get_length())
	_check(AudioManager.sfx_stream(&"explosion").loop_mode == AudioStreamWAV.LOOP_DISABLED
			and AudioManager.sfx_stream(&"explosion").get_length() > 1.0, "взрыв не зациклен, длиннее 1 с")
	_check(AudioManager.sfx_stream(&"spark").get_length() < 0.15, "искра короче 0.15 с")
	_check(AudioManager.sfx_stream(&"launch") != AudioManager.sfx_stream(&"explosion"), "звуки различаются")


func _check_gun_signals() -> void:
	print("\n== Сигналы пушки")
	EventBus.gun_started.emit(null)
	await get_tree().process_frame
	_check(AudioManager.gun_is_sounding() and AudioManager.is_gun_playing(), "gun_started включает звук")
	EventBus.gun_started.emit(null)
	EventBus.gun_stopped.emit(null)
	_check(AudioManager.gun_is_sounding(), "два стрелка, остановился один: звук идёт")
	EventBus.gun_stopped.emit(null)
	_check(not AudioManager.gun_is_sounding(), "остановились оба: звук выключен")
	await get_tree().create_timer(AudioManager.GUN_FADE_OUT + 0.15).timeout
	_check(not AudioManager.is_gun_playing(), "после спада плеер остановлен")
	EventBus.gun_stopped.emit(null)
	EventBus.gun_stopped.emit(null)
	EventBus.gun_started.emit(null)
	_check(AudioManager.gun_is_sounding(), "лишние gun_stopped не уводят счётчик в минус")
	EventBus.gun_stopped.emit(null)
	await get_tree().create_timer(AudioManager.GUN_FADE_OUT + 0.15).timeout


func _world_players() -> int:
	return get_tree().current_scene.find_children("*", "AudioStreamPlayer3D", true, false).size()


func _check_world_sounds() -> void:
	print("\n== Звуки в точках мира")
	_check(AudioManager.world_sound_count() == 0, "в начале мировых звуков нет")
	EventBus.impact.emit(Vector3(10.0, 0.0, 0.0), &"explosion")
	_check(AudioManager.world_sound_count() == 1 and _world_players() == 1, "взрыв создал один плеер")
	EventBus.impact.emit(Vector3(10.0, 0.0, 0.0), &"spark")
	EventBus.impact.emit(Vector3(10.0, 0.0, 0.0), &"spark")
	_check(AudioManager.world_sound_count() == 2, "две искры подряд: озвучена одна")
	for i in 30:
		EventBus.impact.emit(Vector3(0.0, 0.0, -50.0 * i), &"explosion")
	_check(AudioManager.world_sound_count() == AudioManager.MAX_WORLD_SOUNDS,
			"лимит одновременных звуков: %d" % AudioManager.MAX_WORLD_SOUNDS)
	EventBus.impact.emit(Vector3.ZERO, &"unknown_kind")
	_check(AudioManager.world_sound_count() == AudioManager.MAX_WORLD_SOUNDS, "неизвестный вид эффекта игнорируется")
	var life := AudioManager.sfx_stream(&"explosion").get_length() + 0.6
	await get_tree().create_timer(life).timeout
	_check(AudioManager.world_sound_count() == 0 and _world_players() == 0, "плееры убраны после звучания")


func _check_one_shots() -> void:
	print("\n== Разовые звуки и связь с эффектами")
	EventBus.projectile_launched.emit(null, null)
	_check(AudioManager.last_sfx == &"launch", "пуск снаряда озвучен")
	EventBus.lock_acquired.emit(null, null)
	_check(AudioManager.last_sfx == &"lock_on", "захват цели озвучен")
	EventBus.lock_lost.emit(null)
	_check(AudioManager.last_sfx == &"lock_lost", "потеря захвата озвучена")
	Effects.explosion(self, Vector3(0.0, 0.0, -100.0), 5.0)
	_check(AudioManager.last_sfx == &"explosion", "Effects.explosion озвучивается")


func _check_aircraft_gun() -> void:
	print("\n== Пушка самолёта подаёт сигналы")
	await get_tree().create_timer(2.0).timeout  # даём дозвучать взрывам
	add_child(TargetRegistry.new())
	var aircraft := (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1") as AircraftDefinition
	add_child(aircraft)
	await get_tree().physics_frame
	aircraft.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 2000.0, 0.0)), 200.0, 1.0)
	await get_tree().physics_frame
	aircraft.control_input.fire_gun = true
	await _wait_until(func() -> bool: return AudioManager.gun_is_sounding(), 1.0)
	_check(AudioManager.gun_is_sounding(), "очередь самолёта включила звук")
	aircraft.control_input.fire_gun = false
	await _wait_until(func() -> bool: return not AudioManager.gun_is_sounding(), 1.0)
	_check(not AudioManager.gun_is_sounding(), "конец очереди выключил звук")
	aircraft.control_input.fire_gun = true
	await _wait_until(func() -> bool: return AudioManager.gun_is_sounding(), 1.0)
	aircraft.queue_free()
	await _wait_until(func() -> bool: return not AudioManager.gun_is_sounding(), 1.0)
	_check(not AudioManager.gun_is_sounding(), "удаление самолёта посреди очереди выключает звук")


func _wait_until(condition: Callable, timeout: float) -> void:
	var elapsed := 0.0
	while elapsed < timeout and not condition.call():
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
