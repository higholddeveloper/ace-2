extends Node
## Проверка света без графики: у солнца четыре каскада теней на 1500 м; погода задаёт плотность
## теней, свечение, тени облаков и яркость огней; карта теней облаков рисуется (чистое небо над
## стартом, облака занимают заметную, но не большую часть земли, тень сдвинута в сторону от
## солнца); тени самолётов передаются шейдеру местности; огни самолёта: красный и зелёный на
## законцовках, два вспыхивания белого маяка и одно красного за период, на обломках всё погашено.
## Печатает OK или FAIL, код выхода 1 при провале.
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_lighting.tscn

const MISSION_FLIGHT := preload("res://scenes/mission/mission_flight.tscn")

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("Ошибки ContentRegistry: ", ContentRegistry.errors)
	EffectKit.force_visuals = true
	_presets_test()
	_quality_test()
	_apply_test()
	_cloud_shadow_test()
	await _scene_test()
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
	var clear := WeatherPreset.get_preset(&"clear")
	var overcast := WeatherPreset.get_preset(&"overcast")
	var dusk := WeatherPreset.get_preset(&"dusk")
	var haze := WeatherPreset.get_preset(&"haze")
	_check(is_equal_approx(clear.shadow_opacity, 1.0), "ясно: тени солнца в полную силу")
	_check(overcast.shadow_opacity < 0.5, "сплошная облачность: тени бледные")
	_check(clear.cloud_shadow > overcast.cloud_shadow and dusk.cloud_shadow >= clear.cloud_shadow,
			"тени облаков: ясно %.2f > облачно %.2f, закат %.2f не слабее ясного" % [
					clear.cloud_shadow, overcast.cloud_shadow, dusk.cloud_shadow])
	_check(dusk.glow > clear.glow and haze.glow > clear.glow, "свечение сильнее в дымке и на закате")
	_check(overcast.nav_light > clear.nav_light and dusk.nav_light > clear.nav_light,
			"огни ярче в пасмурную погоду и на закате, чем днём")
	for preset_id in WeatherPreset.ids():
		var preset := WeatherPreset.get_preset(preset_id)
		_check(preset.shadow_opacity >= 0.0 and preset.shadow_opacity <= 1.0 and preset.cloud_shadow >= 0.0
				and preset.cloud_shadow <= 1.0 and preset.glow >= 0.0 and preset.glow <= 1.0
				and preset.nav_light > 0.0, "«%s»: числа света в пределах" % preset_id)


func _quality_test() -> void:
	print("\n== Качество графики")
	_check(GraphicsQuality.level() == GraphicsQuality.LOW, "по умолчанию качество low (слабая видеокарта)")
	var previous := -1.0
	var previous_shadow := -1.0
	var previous_trees := -1.0
	for level in GraphicsQuality.LEVELS:
		GraphicsQuality.override = level
		var particles: float = GraphicsQuality.value("particles")
		var shadow: float = GraphicsQuality.value("shadow_distance")
		var trees: float = GraphicsQuality.value("tree_radius")
		_check(particles > previous and shadow >= previous_shadow and trees >= previous_trees and particles <= 1.0,
				"«%s»: частиц %.0f%%, тени %.0f м, лес %.0f м" % [level, particles * 100.0, shadow, trees])
		previous = particles
		previous_shadow = shadow
		previous_trees = trees
	GraphicsQuality.override = GraphicsQuality.HIGH
	_check(GraphicsQuality.scaled_amount(60) == 60 and GraphicsQuality.scaled_amount(1) == 1, "high: частиц без изменений")
	GraphicsQuality.override = GraphicsQuality.LOW
	_check(GraphicsQuality.scaled_amount(60) == 24 and GraphicsQuality.scaled_amount(1) == 1
			and GraphicsQuality.scaled_amount(3) >= 2, "low: 60 частиц → 24, вспышка одна")
	var emitter := EffectKit.particles(50, 1.0, false)
	_check(emitter.amount == 20, "EffectKit.particles режет число частиц по качеству (%d)" % emitter.amount)
	emitter.free()
	GraphicsQuality.override = ""
	_check(Settings.get_value("video", "quality") == "low", "настройка video/quality по умолчанию low")


func _apply_test() -> void:
	print("\n== Применение")
	for preset_id in WeatherPreset.ids():
		var weather := Weather.new()
		weather.preset = WeatherPreset.get_preset(preset_id)
		weather.environment = Environment.new()
		weather.sun = DirectionalLight3D.new()
		var terrain := TestTerrain.new()
		weather.terrain = terrain
		add_child(terrain)
		add_child(weather)
		var preset := weather.preset
		_check(is_equal_approx(weather.sun.shadow_opacity, preset.shadow_opacity), "«%s»: плотность теней солнца" % preset_id)
		_check(weather.environment.glow_enabled == GraphicsQuality.value("glow")
				and is_equal_approx(weather.environment.glow_intensity, preset.glow), "«%s»: свечение по качеству" % preset_id)
		_check(is_equal_approx(terrain.get_shader_value(&"cloud_shadow_strength"), preset.cloud_shadow),
				"«%s»: сила теней облаков в шейдере" % preset_id)
		_check(is_equal_approx(AircraftLights.intensity, preset.nav_light), "«%s»: яркость огней" % preset_id)
		var slant: Vector2 = terrain.get_shader_value(&"sun_slant")
		var expected_length := 1.0 / tan(deg_to_rad(-preset.sun_pitch_deg))
		_check(is_equal_approx(slant.length(), minf(expected_length, Weather.MAX_SLANT)),
				"«%s»: сдвиг тени %.2f м на метр высоты" % [preset_id, slant.length()])
		weather.sun.free()
		weather.queue_free()
		terrain.queue_free()
	# Яркость огней и карта облаков у «чистой» сцены по умолчанию возвращаются к ясной погоде.
	AircraftLights.intensity = 1.0
	# Без местности Weather не падает.
	var bare := Weather.new()
	add_child(bare)
	bare.bind_clouds(null)
	_check(true, "Weather без местности и облаков не падает")
	bare.queue_free()

	# Направление тени: солнце в yaw −35° светит в сторону −Z и −X, тень уезжает дальше от солнца,
	# то есть сдвиг (к солнцу) направлен против луча.
	var weather := Weather.new()
	weather.preset = WeatherPreset.get_preset(&"clear")
	var slant := weather.sun_slant()
	var ray := Vector3(0.0, 0.0, -1.0).rotated(Vector3.RIGHT, deg_to_rad(weather.preset.sun_pitch_deg)) \
			.rotated(Vector3.UP, deg_to_rad(weather.preset.sun_yaw_deg))
	_check(slant.dot(Vector2(ray.x, ray.z)) < 0.0, "сдвиг смотрит к солнцу, против направления луча")
	weather.free()


func _cloud_shadow_test() -> void:
	print("\n== Тени облаков")
	var clouds := CloudField.new()
	clouds.preset = WeatherPreset.get_preset(&"clear")
	add_child(clouds)
	var image := clouds.shadow_image
	_check(image != null and image.get_width() == CloudField.SHADOW_MAP_SIZE
			and image.get_height() == CloudField.SHADOW_MAP_SIZE and image.get_format() == Image.FORMAT_R8,
			"карта теней: R8 %d×%d" % [CloudField.SHADOW_MAP_SIZE, CloudField.SHADOW_MAP_SIZE])
	_check(clouds.shadow_map != null and clouds.shadow_map.get_width() == CloudField.SHADOW_MAP_SIZE, "текстура карты готова")
	_check(clouds.shadow_at(Vector2.ZERO) == 0.0 and clouds.shadow_at(Vector2(2500.0, 0.0)) == 0.0,
			"над стартом тени нет")
	_check(clouds.shadow_at(Vector2(1e7, 0.0)) == 0.0, "за пределами карты тени нет")
	var covered := 0
	var dense := 0
	var data := image.get_data()
	for value in data:
		if value > 25:
			covered += 1
		if value > 150:
			dense += 1
	var share := float(covered) / data.size()
	_check(share > 0.002 and share < 0.5, "облака закрывают %.1f%% карты (от 0,2 до 50; кучевых скоплений немного)" % (share * 100.0))
	_check(dense > 100, "есть плотные тёмные места (%d точек)" % dense)
	# Под центром скопления тень плотная.
	var under := 0
	for index in clouds.cluster_count():
		var centre: Vector2 = CloudField.layout(index)["center"]
		if clouds.shadow_at(centre) > 0.2:
			under += 1
	_check(under > clouds.cluster_count() * 0.5, "под центрами скоплений тень: %d из %d" % [under, clouds.cluster_count()])
	var puffs: Array = CloudField.layout(3)["puffs"]
	_check(puffs.size() >= 6 and puffs.size() <= 12 and CloudField.layout(3) == CloudField.layout(3), "расклад скопления повторяется")
	clouds.queue_free()

	var overcast := CloudField.new()
	overcast.preset = WeatherPreset.get_preset(&"overcast")
	add_child(overcast)
	var thick := 0
	for value in overcast.shadow_image.get_data():
		if value > 25:
			thick += 1
	_check(thick > covered, "облачно: облаков и теней больше, чем ясно (%d > %d)" % [thick, covered])
	overcast.queue_free()


func _scene_test() -> void:
	print("\n== Сцена")
	var scene := MISSION_FLIGHT.instantiate() as MissionFlight
	scene.setup({"mission_id": &"range_targets", "auto_advance": false})
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	var distance: float = GraphicsQuality.value("shadow_distance")
	var four_splits: bool = GraphicsQuality.value("shadow_splits") >= 4
	_check(sun != null and sun.directional_shadow_mode == (DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four_splits
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS), "солнце: каскадов теней по уровню «%s»" % GraphicsQuality.level())
	_check(sun != null and is_equal_approx(sun.directional_shadow_max_distance, distance)
			and distance <= FlightStage.SHADOW_DISTANCE, "тени солнца до %.0f м" % distance)
	_check(sun != null and sun.directional_shadow_fade_start > 0.5 and sun.directional_shadow_blend_splits,
			"тени плавно сходят на нет у границы")
	var world_environment := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_check(world_environment != null and world_environment.environment.glow_enabled == GraphicsQuality.value("glow"),
			"свечение в окружении по уровню качества")
	var terrains := scene.find_children("*", "TestTerrain", true, false)
	var terrain := terrains[0] as TestTerrain if not terrains.is_empty() else null
	_check(terrain != null and terrain.get_shader_value(&"cloud_map") is Texture2D, "местность получила карту теней облаков")

	var shadows := scene.get_node_or_null("GroundShadows") as GroundShadows
	_check(shadows != null, "в сцене есть GroundShadows")
	var aircraft_list := get_tree().get_nodes_in_group(Aircraft.GROUP)
	_check(not aircraft_list.is_empty(), "самолёты состоят в группе (%d)" % aircraft_list.size())
	if shadows != null and terrain != null:
		shadows.update()
		_check(shadows.count >= 1 and shadows.count <= GroundShadows.MAX_CASTERS, "тени самолётов переданы: %d" % shadows.count)
		var first: Vector4 = terrain.get_shader_value(&"shadow_caster_0")
		_check(first.w > 1.0 and first.y > -100.0, "радиус тени самолёта %.1f м" % first.w)
		var filled := 0
		for index in GroundShadows.MAX_CASTERS:
			if (terrain.get_shader_value(StringName("shadow_caster_%d" % index)) as Vector4).w > 0.0:
				filled += 1
		_check(filled == shadows.count, "заполнено ячеек тени: %d из %d" % [filled, shadows.count])

	var player: Aircraft = null
	for node in aircraft_list:
		var aircraft := node as Aircraft
		if aircraft != null and aircraft.alive and aircraft.lights != null and aircraft.is_in_group(Aircraft.FRIENDLY_GROUP):
			player = aircraft
			break
	if player == null and not aircraft_list.is_empty():
		player = aircraft_list[0] as Aircraft
	_check(player != null and player.lights != null, "у самолёта есть огни")
	if player != null and player.lights != null:
		_lights_test(player)
	scene.queue_free()
	await get_tree().process_frame


func _lights_test(player: Aircraft) -> void:
	print("\n== Огни самолёта")
	var lights := player.lights
	for node_name in ["TipLeftGlow", "TipRightGlow", "StrobeGlow", "BeaconGlow", "Strobe", "Beacon"]:
		_check(lights.get_parent().find_child(node_name, true, false) != null, "есть %s" % node_name)
	var left := lights.get_parent().find_child("TipLeftGlow", true, false) as MeshInstance3D
	var right := lights.get_parent().find_child("TipRightGlow", true, false) as MeshInstance3D
	var left_color := (left.material_override as StandardMaterial3D).albedo_color
	var right_color := (right.material_override as StandardMaterial3D).albedo_color
	_check(left_color.r > left_color.g and right_color.g > right_color.r, "слева красный, справа зелёный")
	_check(left.global_position.x < player.global_position.x and right.global_position.x > player.global_position.x
			or left.global_position.distance_to(right.global_position) > 3.0, "огни разнесены по крыльям")
	var tail := lights.get_parent().find_child("Strobe", true, false) as Node3D
	var beacon := lights.get_parent().find_child("Beacon", true, false) as Node3D
	_check(tail != null and beacon != null and tail.global_position.z != beacon.global_position.z
			or tail.global_position.y != beacon.global_position.y, "маяки в разных местах")

	AircraftLights.intensity = 1.0
	lights.time = 0.0
	var strobe_edges := 0
	var beacon_edges := 0
	var strobe_frames := 0
	var previous_strobe := false
	var previous_beacon := false
	var frames := 0
	var steady_always := true
	var step := 0.01
	for i in int(3.0 * AircraftLights.STROBE_PERIOD / step):
		lights.step(step)
		frames += 1
		if lights.strobe_on and not previous_strobe:
			strobe_edges += 1
		if lights.beacon_on and not previous_beacon:
			beacon_edges += 1
		strobe_frames += 1 if lights.strobe_on else 0
		previous_strobe = lights.strobe_on
		previous_beacon = lights.beacon_on
		steady_always = steady_always and left.visible and right.visible
	_check(strobe_edges == 6, "белый маяк: два вспыхивания за период, за три периода %d" % strobe_edges)
	_check(float(strobe_frames) / frames < 0.2 and strobe_frames > 0, "маяк горит недолго: %.0f%% времени" % (100.0 * strobe_frames / frames))
	var expected_beacons := int(3.0 * AircraftLights.STROBE_PERIOD / AircraftLights.BEACON_PERIOD)
	_check(absi(beacon_edges - expected_beacons) <= 1, "красный маяк: %d вспышек (ждали около %d)" % [beacon_edges, expected_beacons])
	_check(steady_always, "огни законцовок горят ровно")

	# Яркость: на закате свечение материала законцовки выше, чем днём.
	var tips: Array[StandardMaterial3D] = lights._tips
	_check(not tips.is_empty(), "материалы законцовок найдены (%d)" % tips.size())
	if not tips.is_empty():
		AircraftLights.intensity = 1.0
		lights.step(0.0)
		var day := tips[0].emission_energy_multiplier
		AircraftLights.intensity = 2.2
		lights.step(0.0)
		var night := tips[0].emission_energy_multiplier
		_check(night > day * 2.0, "на закате законцовки ярче: %.2f против %.2f" % [night, day])
	AircraftLights.intensity = 0.0
	lights.step(0.0)
	_check(not left.visible and not lights.strobe_on and not lights.beacon_on, "яркость 0 — всё погашено")
	AircraftLights.intensity = 1.0
	lights.step(0.0)
	_check(left.visible, "и снова горят")
	player.alive = false
	lights.step(0.0)
	_check(not left.visible and not right.visible and not lights.strobe_on and not lights.beacon_on,
			"на обломках огни погашены")
	player.alive = true
