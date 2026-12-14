extends Node
## Проверка звука двигателя без аудиооборудования: петли построены и зациклены без щелчка на
## стыке, у самолёта игрока звук плоский с ветром, у самолётов AI — в точке мира без ветра,
## громкость и высота идут за режимом двигателя, форсаж и ветер включаются по условиям,
## на обломках и без топлива двигатель молчит.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_engine_sound.tscn

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	add_child(TargetRegistry.new())
	print("== Петли")
	for id: StringName in AudioManager.ENGINE_IDS:
		var stream := AudioManager.engine_stream(id)
		_check(stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s: зациклен" % id)
		if stream == null:
			continue
		var length := stream.get_length()
		_check(absf(length - AudioManager.ENGINE_LOOP_SECONDS) < 0.01, "%s: длина %.2f с" % [id, length])
		var samples := _samples(stream)
		var peak := 0.0
		for value in samples:
			peak = maxf(peak, absf(value))
		_check(peak > 0.5, "%s: не тишина (пик %.2f)" % [id, peak])
		var jump := absf(samples[0] - samples[samples.size() - 1])
		var step := 0.0
		for index in range(1, 400):
			step = maxf(step, absf(samples[index] - samples[index - 1]))
		_check(jump <= maxf(step * 1.5, 0.05), "%s: стык петли без щелчка (скачок %.3f, обычный шаг %.3f)" % [id, jump, step])
	_check(AudioManager.engine_stream(&"engine_rumble") == AudioManager.engine_stream(&"engine_rumble"), "петля строится один раз")

	print("\n== Игрок и AI")
	var player := _make_aircraft(true)
	var enemy := _make_aircraft(false)
	var player_sound := player.engine_sound
	var enemy_sound := enemy.engine_sound
	_check(player_sound != null and enemy_sound != null, "у обоих самолётов есть EngineSound")
	for id: StringName in AudioManager.ENGINE_IDS:
		_check(player_sound.has_player(id), "игрок: плеер %s" % id)
	_check(not enemy_sound.has_player(&"wind"), "AI: ветра нет")
	_check(enemy_sound.has_player(&"engine_rumble") and enemy_sound.get_node("engine_rumble") is AudioStreamPlayer3D, "AI: звук двигателя в точке мира")
	_check(player_sound.get_node("engine_rumble") is AudioStreamPlayer, "игрок: звук плоский")
	_check((player_sound.get_node("engine_rumble") as AudioStreamPlayer).playing, "игрок: гул играет")

	print("\n== Режимы")
	_settle(player, 0.0, false, 40.0)
	var idle_rumble := player_sound.rumble_db
	var idle_pitch := player_sound.rumble_pitch
	var idle_whine := player_sound.whine_db
	_settle(player, 0.8, false, 40.0)
	_check(player_sound.rumble_db > idle_rumble + 3.0, "газ громче гул (%.1f > %.1f дБ)" % [player_sound.rumble_db, idle_rumble])
	_check(player_sound.rumble_pitch > idle_pitch + 0.3, "газ выше тон (%.2f > %.2f)" % [player_sound.rumble_pitch, idle_pitch])
	_check(player_sound.whine_db > idle_whine, "газ громче свист")
	_check(player_sound.burner_db < -60.0, "без форсажа рёва нет")
	_settle(player, 1.0, true, 40.0)
	_check(player_sound.burner_db > -22.0, "форсаж включает рёв (%.1f дБ)" % player_sound.burner_db)
	_settle(player, 1.0, false, 40.0)
	_check(player_sound.burner_db < -60.0, "рёв гаснет вместе с форсажем")
	var slow_wind := _wind(player, 30.0)
	var fast_wind := _wind(player, 300.0)
	_check(slow_wind < -50.0 and fast_wind > slow_wind + 25.0, "ветер растёт со скоростью (%.0f → %.0f дБ)" % [slow_wind, fast_wind])
	_check(_wind(player, 300.0) > _wind(player, 150.0), "на 300 м/с ветер громче, чем на 150")

	print("\n== Молчание")
	player.propulsion.fuel = 0.0
	_settle(player, 0.8, false, 200.0)
	_check(player_sound.rumble_db < -60.0 and player_sound.whine_db < -60.0, "без топлива двигатель молчит")
	player.propulsion.fuel = 500.0
	_settle(player, 0.8, false, 200.0)
	_check(player_sound.rumble_db > -26.0, "с топливом снова гудит")
	player.alive = false
	_settle(player, 0.8, true, 200.0)
	_check(player_sound.rumble_db < -60.0 and player_sound.burner_db < -60.0 and player_sound.wind_db < -60.0, "на обломках всё затихает")

	player.queue_free()
	enemy.queue_free()
	await get_tree().physics_frame
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _make_aircraft(is_player: bool) -> Aircraft:
	var aircraft := (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	aircraft.definition = ContentRegistry.get_definition(&"aircraft", &"striker_s1")
	aircraft.is_player = is_player
	add_child(aircraft)
	aircraft.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 3000.0, 0.0)), 200.0, 0.7)
	aircraft.freeze = true
	return aircraft


## Ставит режим двигателя и прогоняет сглаживание до установившегося значения.
func _settle(aircraft: Aircraft, power: float, burner: bool, speed: float) -> void:
	aircraft.propulsion.power = power
	aircraft.propulsion.afterburner_active = burner
	aircraft.flight_model.airspeed = speed
	for step in 60:
		aircraft.engine_sound.update_targets(0.1)


func _wind(aircraft: Aircraft, speed: float) -> float:
	aircraft.alive = true
	_settle(aircraft, 0.8, false, speed)
	return aircraft.engine_sound.wind_db


func _samples(stream: AudioStreamWAV) -> PackedFloat32Array:
	var data := stream.data
	var out := PackedFloat32Array()
	out.resize(data.size() / 2)
	for index in out.size():
		out[index] = data.decode_s16(index * 2) / 32768.0
	return out


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
