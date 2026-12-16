extends Node
## Проверка погоды без графики: четыре набора (ясно, дымка, облачно, закат) есть и
## различаются как положено (в дымку и пасмурно ближе горизонт, на закате солнце низко), «ясно»
## совпадает с прежним небом игры; Weather выставляет цвета неба, солнце и туман; число
## кучевых облаков следует погоде; задания знают свою погоду и сцена применяет её.
## Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_weather.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")
const SKY_SHADER := preload("res://world/sky/sky.gdshader")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	_presets_test()
	_apply_test()
	_clouds_test()
	await _missions_test()
	print("Провалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	if condition:
		print("OK   ", text)
	else:
		_failures += 1
		print("FAIL ", text)


# --- Проверки ---

func _presets_test() -> void:
	print("\n== Наборы")
	var expected: Array[StringName] = [&"clear", &"haze", &"overcast", &"dusk"]
	for preset_id in expected:
		var preset := WeatherPreset.get_preset(preset_id)
		_check(WeatherPreset.has(preset_id) and preset.id == preset_id and not preset.title.is_empty(),
				"набор «%s»: есть, название «%s»" % [preset_id, preset.title])
	_check(WeatherPreset.ids().size() == expected.size(), "наборов ровно %d" % expected.size())
	_check(WeatherPreset.get_preset(&"нет_такой").id == WeatherPreset.CLEAR, "неизвестный id — ясная погода")
	_check(not WeatherPreset.has(&"нет_такой"), "has() не знает лишнего")

	var clear := WeatherPreset.get_preset(&"clear")
	# «Ясно» — небо, каким оно было до погоды: цифры из прежнего flight_stage.
	_check(is_equal_approx(clear.sun_pitch_deg, -42.0) and is_equal_approx(clear.sun_energy, 1.25)
			and clear.sun_color.is_equal_approx(Color("#fff3df")), "ясно: солнце как раньше")
	_check(is_equal_approx(clear.fog_density, 0.000022) and clear.fog_color.is_equal_approx(Color("#b3cbd8"))
			and is_equal_approx(clear.fog_aerial, 0.5) and is_equal_approx(clear.fog_sky_affect, 0.25),
			"ясно: туман как раньше")
	_check(is_equal_approx(clear.high_coverage, 0.42) and is_equal_approx(clear.cumulus, 1.0),
			"ясно: облака как раньше")

	var haze := WeatherPreset.get_preset(&"haze")
	var overcast := WeatherPreset.get_preset(&"overcast")
	var dusk := WeatherPreset.get_preset(&"dusk")
	_check(haze.visibility() < overcast.visibility() and overcast.visibility() < clear.visibility(),
			"видимость: дымка %.0f < облачно %.0f < ясно %.0f м" % [haze.visibility(), overcast.visibility(), clear.visibility()])
	_check(overcast.sun_energy < clear.sun_energy,
			"солнца меньше: облачно %.2f < ясно %.2f" % [overcast.sun_energy, clear.sun_energy])
	_check(dusk.sun_pitch_deg > -15.0, "закат: солнце низко (%.0f°)" % dusk.sun_pitch_deg)
	_check(dusk.horizon.r > dusk.horizon.b and dusk.sun_color.r > dusk.sun_color.b, "закат: горизонт и солнце тёплые")
	for preset_id in expected:
		var preset := WeatherPreset.get_preset(preset_id)
		_check(preset.fog_density > 0.0 and preset.puff_opacity > 0.0 and preset.puff_opacity <= 1.0
				and preset.sun_energy > 0.0 and preset.cumulus > 0.0 and preset.high_coverage >= 0.0
				and preset.high_coverage <= 1.0, "«%s»: числа в допустимых пределах" % preset_id)


func _make(preset_id: StringName) -> Weather:
	var weather := Weather.new()
	weather.preset = WeatherPreset.get_preset(preset_id)
	weather.environment = Environment.new()
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	weather.sky_material = material
	weather.sun = DirectionalLight3D.new()
	return weather


func _apply_test() -> void:
	print("\n== Применение")
	for preset_id in WeatherPreset.ids():
		var weather := _make(preset_id)
		add_child(weather)
		var preset := weather.preset
		var env := weather.environment
		var sky := weather.sky_material
		var ok := is_equal_approx(env.fog_density, preset.fog_density) \
				and env.fog_light_color.is_equal_approx(preset.fog_color) \
				and is_equal_approx(env.fog_sky_affect, preset.fog_sky_affect) \
				and is_equal_approx(env.ambient_light_energy, preset.ambient_energy)
		_check(ok, "«%s»: туман и свет окружения" % preset_id)
		var sky_ok: bool = (sky.get_shader_parameter(&"zenith_color") as Color).is_equal_approx(preset.zenith) \
				and (sky.get_shader_parameter(&"horizon_color") as Color).is_equal_approx(preset.horizon) \
				and is_equal_approx(sky.get_shader_parameter(&"cloud_coverage"), preset.high_coverage)
		_check(sky_ok, "«%s»: цвета неба и облака в шейдере" % preset_id)
		_check(is_equal_approx(weather.sun.light_energy, preset.sun_energy)
				and is_equal_approx(weather.sun.rotation_degrees.x, preset.sun_pitch_deg)
				and weather.sun.light_color.is_equal_approx(preset.sun_color), "«%s»: солнце" % preset_id)
		weather.sun.free()
		weather.queue_free()
	# Без окружения, неба и солнца Weather не падает (сцена без части узлов).
	var bare := Weather.new()
	add_child(bare)
	bare.apply()
	_check(true, "Weather без окружения, неба и солнца не падает")
	bare.queue_free()


func _clouds_test() -> void:
	print("\n== Облака")
	var counts: Dictionary[StringName, int] = {}
	for preset_id in WeatherPreset.ids():
		var clouds := CloudField.new()
		clouds.preset = WeatherPreset.get_preset(preset_id)
		counts[preset_id] = clouds.cluster_count()
		clouds.free()
	_check(counts[&"clear"] == CloudField.CLUSTERS, "ясно: прежние %d скоплений" % CloudField.CLUSTERS)
	_check(counts[&"overcast"] > counts[&"clear"] ,
			"облачно скоплений больше (%d)" % counts[&"overcast"])
	_check(counts[&"haze"] < counts[&"clear"], "в дымку скоплений меньше (%d)" % counts[&"haze"])

	# Скопление — один MultiMesh: вызовов отрисовки столько же, сколько скоплений, а не клубов.
	var headless_clouds := CloudField.new()
	add_child(headless_clouds)
	_check(headless_clouds.get_child_count() == 0, "в headless облака не строятся")
	headless_clouds.queue_free()
	EffectKit.force_visuals = true
	var field := CloudField.new()
	add_child(field)
	_check(field.get_child_count() == CloudField.CLUSTERS, "облака построены: %d скоплений" % field.get_child_count())
	var puffs := 0
	var all_multimesh := true
	var data_ok := true
	var nearest := INF
	for cluster in field.get_children():
		var instance := cluster.get_node_or_null("Puffs") as MultiMeshInstance3D
		if instance == null or cluster.get_child_count() != 1:
			all_multimesh = false
			continue
		var multimesh := instance.multimesh
		puffs += multimesh.instance_count
		all_multimesh = all_multimesh and multimesh.use_custom_data and multimesh.custom_aabb.size.length() > 0.0
		for index in multimesh.instance_count:
			var shade := multimesh.get_instance_custom_data(index).r
			data_ok = data_ok and shade >= 0.0 and shade <= 1.0
		var at := (cluster as Node3D).position
		nearest = minf(nearest, Vector2(at.x, at.z).length())
	_check(all_multimesh, "каждое скопление — один MultiMeshInstance3D с данными оттенка и габаритом")
	_check(puffs >= CloudField.CLUSTERS * 6 and puffs <= CloudField.CLUSTERS * 12, "клубов %d (6–12 на скопление)" % puffs)
	_check(data_ok, "оттенок каждого клуба в пределах 0..1")
	_check(nearest >= CloudField.CLEAR_RADIUS - 1.0, "над стартом облаков нет (ближайшее в %.0f м)" % nearest)
	field.queue_free()
	EffectKit.force_visuals = false


func _missions_test() -> void:
	print("\n== Задания")
	var assigned := {
		&"patrol_far_line": &"haze",
		&"defense_ring": &"dusk",
		&"intercept_strike": &"overcast",
		&"escort_strike": &"overcast",
	}
	for mission_id: StringName in assigned:
		var mission := ContentRegistry.get_definition(&"missions", mission_id) as MissionDefinition
		_check(mission != null and mission.weather == assigned[mission_id] and mission.validate().is_empty(),
				"%s: погода «%s», задание корректно" % [mission_id, assigned[mission_id]])
	var plain := ContentRegistry.get_definition(&"missions", &"range_targets") as MissionDefinition
	_check(plain.weather == WeatherPreset.CLEAR, "range_targets: ясно по умолчанию")
	var broken := plain.duplicate() as MissionDefinition
	broken.weather = &"метель"
	_check(not broken.validate().is_empty(), "неизвестная погода задания — ошибка проверки")
	var every_valid := true
	for definition in ContentRegistry.get_all(&"missions"):
		var mission := definition as MissionDefinition
		every_valid = every_valid and WeatherPreset.has(mission.weather)
	_check(every_valid, "у всех заданий погода из известных")

	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"escort_strike", "auto_advance": false})
	add_child(scene)
	await get_tree().process_frame
	var world_environment := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	var cloudy := WeatherPreset.get_preset(&"overcast")
	_check(scene.weather_id == &"overcast", "сцена получила погоду задания")
	_check(world_environment != null and is_equal_approx(world_environment.environment.fog_density, cloudy.fog_density),
			"сцена: туман пасмурной погоды")
	_check(sun != null and is_equal_approx(sun.light_energy, cloudy.sun_energy), "сцена: солнце пасмурной погоды")
	_check(scene.get_node_or_null("Weather") != null, "в сцене есть узел Weather")
	scene.queue_free()
	var plain_scene := MISSION_FLIGHT.instantiate() as MissionFlight
	plain_scene.setup({"mission_id": &"range_targets", "auto_advance": false})
	add_child(plain_scene)
	await get_tree().process_frame
	var plain_sun := plain_scene.get_node_or_null("Sun") as DirectionalLight3D
	_check(plain_sun != null and is_equal_approx(plain_sun.light_energy, 1.25), "ясное задание: солнце прежнее")
	plain_scene.queue_free()
