extends Node
## Проверка визуальных эффектов: взрыв и искры собираются из частиц и сами удаляются,
## сигнал для звука не теряется, у каждого самолёта есть пламя сопел, оно растёт с режимом
## двигателя и гаснет на обломках, дым и огонь включаются по повреждениям. В headless
## эффекты по умолчанию не строятся; проверка включает их через EffectKit.force_visuals.
## Запуск как сцены (нужны автозагрузки):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/check_effects.tscn

var _failures: int = 0
var _impacts: Array[StringName] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	add_child(TargetRegistry.new())
	EventBus.impact.connect(func(_position: Vector3, kind: StringName) -> void: _impacts.append(kind))

	print("== В headless без включения эффекты не строятся")
	_check(not EffectKit.visuals_enabled(), "visuals_enabled() ложно в headless")
	Effects.explosion(self, Vector3(0.0, 50.0, 0.0), 10.0)
	_check(get_node_or_null("Explosion") == null, "взрыв без графики не создаёт узлов")
	_check(_impacts == [&"explosion"], "сигнал impact для звука уходит и без графики")

	EffectKit.force_visuals = true
	print("\n== Взрыв и искры")
	_impacts.clear()
	Effects.explosion(self, Vector3(0.0, 50.0, 0.0), 10.0)
	var blast := get_node_or_null("Explosion")
	_check(blast != null, "взрыв создан")
	if blast != null:
		for part in ["Flash", "Glow", "Fireball", "Debris", "Smoke"]:
			_check(blast.get_node_or_null(part) != null, "в взрыве есть %s" % part)
		_check(blast.global_position.is_equal_approx(Vector3(0.0, 50.0, 0.0)), "взрыв стоит в точке попадания")
		var smoke := blast.get_node_or_null("Smoke") as CPUParticles3D
		var fire := blast.get_node_or_null("Fireball") as CPUParticles3D
		_check(smoke != null and fire != null and smoke.lifetime > fire.lifetime * 3.0, "дым живёт заметно дольше огня")
		_check(smoke != null and not smoke.local_coords, "частицы в мировых координатах")
	_check(_impacts == [&"explosion"], "импакт взрыва передан звуку")
	Effects.spark(self, Vector3(5.0, 5.0, 5.0))
	var spark := get_node_or_null("Spark") as CPUParticles3D
	_check(spark != null and spark.one_shot, "искры созданы одним выбросом")
	_check(_impacts.size() == 2 and _impacts[1] == &"spark", "импакт искр передан звуку")
	await get_tree().create_timer(1.0).timeout
	_check(not is_instance_valid(spark) or spark.is_queued_for_deletion(), "искры удаляются сами")

	print("\n== Пламя и повреждения самолётов")
	for definition in ContentRegistry.get_all(&"aircraft"):
		await _check_aircraft(definition as AircraftDefinition)

	await _check_missile_trail()

	GraphicsQuality.override = ""
	EffectKit.force_visuals = false
	print("\nПровалено проверок: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check_aircraft(definition: AircraftDefinition) -> void:
	var aircraft := (load("res://entities/aircraft/aircraft.tscn") as PackedScene).instantiate() as Aircraft
	aircraft.definition = definition
	add_child(aircraft)
	aircraft.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 3000.0, 0.0)), 200.0, 0.0)
	var effects := aircraft.get_node_or_null("AircraftEffects") as AircraftEffects
	_check(effects != null, "%s: есть AircraftEffects" % definition.id)
	if effects == null:
		aircraft.queue_free()
		return
	var model := aircraft.get_node("Model")
	var nozzles := model.find_children("Nozzle*", "Node3D", true, false).size()
	var expected_engines = model.get_child(0).get("engines")
	if expected_engines != null:
		_check(nozzles == int(expected_engines), "%s: сопел столько же, сколько двигателей (%d)" % [definition.id, nozzles])
	var flames := model.find_children("Flame?", "Node3D", true, false)
	_check(flames.size() == maxi(nozzles, 1), "%s: пламя на каждое сопло (%d)" % [definition.id, flames.size()])
	_check(model.find_children("FlameCore?", "Node3D", true, false).size() == flames.size(), "%s: у каждого пламени есть сердцевина" % definition.id)

	var lengths := {}
	for mode: Array in [[&"idle", 0.0, false], [&"military", 0.8, false], [&"burner", 1.0, true]]:
		aircraft.propulsion.power = mode[1]
		aircraft.propulsion.afterburner_active = mode[2]
		for step in 30:
			effects._update_flames(0.05)
		lengths[mode[0]] = (flames[0] as Node3D).scale.z
	_check(lengths[&"military"] > lengths[&"idle"], "%s: пламя растёт с газом (%.1f > %.1f)" % [definition.id, lengths[&"military"], lengths[&"idle"]])
	_check(lengths[&"burner"] > lengths[&"military"] * 1.8, "%s: форсаж даёт длинный язык (%.1f)" % [definition.id, lengths[&"burner"]])

	var smoke := effects.get_node("DamageSmoke") as CPUParticles3D
	var fire := effects.get_node("DamageFire") as CPUParticles3D
	effects._update_damage()
	_check(not smoke.emitting and not fire.emitting, "%s: целый самолёт не дымит" % definition.id)
	aircraft.damage_model.hit_points = aircraft.damage_model.max_hit_points * 0.4
	effects._update_damage()
	_check(smoke.emitting and not fire.emitting, "%s: при 40%% прочности дым без огня" % definition.id)
	aircraft.damage_model.hit_points = aircraft.damage_model.max_hit_points * 0.15
	effects._update_damage()
	_check(smoke.emitting and fire.emitting, "%s: при 15%% прочности дым и огонь" % definition.id)
	aircraft.damage_model.reset()
	effects._update_damage()
	_check(not smoke.emitting and not fire.emitting, "%s: после ремонта дым гаснет" % definition.id)

	aircraft.damage_model.take_damage(INF, null)
	await get_tree().physics_frame
	for step in 40:
		effects._update_flames(0.05)
	effects._update_damage()
	_check(not aircraft.alive, "%s: самолёт уничтожен" % definition.id)
	_check(not (flames[0] as Node3D).visible, "%s: на обломках пламя сопла погасло" % definition.id)
	_check(smoke.emitting and fire.emitting, "%s: обломки дымят и горят" % definition.id)
	aircraft.queue_free()
	await get_tree().physics_frame


func _check_missile_trail() -> void:
	print("\n== Дымовой шлейф ракеты (сплошная лента, на любом качестве графики)")
	for level in GraphicsQuality.LEVELS:
		GraphicsQuality.override = level
		var trail := SmokeTrail.new()
		trail.set_process(false)
		add_child(trail)
		# 400 м/с, шаг физики 1/60 с: между кадрами ракета проходит около 6.7 м.
		var position := Vector3(0.0, 1500.0, 0.0)
		var largest_gap := 0.0
		var previous := position
		for frame in 360:
			position += Vector3(0.0, 0.0, -400.0 / 60.0)
			trail.move_to(position)
			trail.step(1.0 / 60.0)
			largest_gap = maxf(largest_gap, position.distance_to(previous))
			previous = position
		trail.rebuild(Vector3(0.0, 1500.0, 500.0))
		var mesh := trail.mesh as ImmediateMesh
		_check(mesh.get_surface_count() == 1, "%s: лента построена" % level)
		var points := trail.point_count()
		_check(points >= 100 and points <= SmokeTrail.MAX_POINTS + 1,
				"%s: у ленты %d точек за 6 с полёта (устаревшие убраны)" % [level, points])
		var arrays := mesh.surface_get_arrays(0)
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		_check(vertices.size() == points * 2, "%s: по две вершины на точку" % level)
		# Дальше всего от сопла самая старая точка: она шире и прозрачнее свежей.
		var old_width := vertices[0].distance_to(vertices[1])
		var young_width := vertices[vertices.size() - 2].distance_to(vertices[vertices.size() - 1])
		_check(old_width > young_width * 3.0, "%s: к хвосту шлейф расширяется (%.1f > %.1f м)" % [level, old_width, young_width])
		_check(colors[0].a < colors[colors.size() / 2].a, "%s: старый дым прозрачнее среднего" % level)
		var tail := (vertices[vertices.size() - 2] + vertices[vertices.size() - 1]) * 0.5
		_check(tail.distance_to(position) < 0.01, "%s: голова ленты у сопла" % level)
		var span := absf(vertices[0].z - tail.z)
		_check(span > 1000.0, "%s: шлейф тянется на %d м" % [level, int(span)])
		var step_gap := 0.0
		for index in range(2, vertices.size(), 2):
			step_gap = maxf(step_gap, vertices[index].distance_to(vertices[index - 2]))
		_check(step_gap <= SmokeTrail.SPACING + 7.0, "%s: в ленте нет разрывов (самый большой %.1f м)" % [level, step_gap])

		trail.finish()
		var frozen := trail.point_count()
		trail.move_to(position + Vector3(0.0, 0.0, -500.0))
		_check(trail.point_count() == frozen, "%s: после finish() лента не растёт" % level)
		trail.step(SmokeTrail.LIFETIME + 0.1)
		_check(trail.is_queued_for_deletion(), "%s: догоревший шлейф удаляется сам" % level)
		await get_tree().physics_frame

	print("  -- ракета целиком")
	GraphicsQuality.override = GraphicsQuality.LOW
	var weapon := ContentRegistry.get_definition(&"weapons", &"chase_dart") as WeaponDefinition
	var projectile := weapon.scene.instantiate() as Projectile
	var start := Vector3(0.0, 2000.0, 0.0)
	projectile.launch_setup(weapon, null, &"player", null, Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), start),
			Vector3(0.0, 0.0, -300.0))
	add_child(projectile)
	for frame in 30:
		await get_tree().physics_frame
	var smoke := projectile.get_node_or_null("SmokeTrail") as SmokeTrail
	_check(smoke != null, "у летящей ракеты есть шлейф")
	if smoke != null:
		_check(smoke.point_count() >= 10, "за полсекунды полёта в шлейфе %d точек" % smoke.point_count())
		var nozzle := projectile.global_transform * Projectile.NOZZLE
		smoke.rebuild(Vector3(0.0, 2000.0, 500.0))
		var vertices := (smoke.mesh as ImmediateMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var head := (vertices[vertices.size() - 2] + vertices[vertices.size() - 1]) * 0.5
		_check(head.distance_to(nozzle) < 0.5, "голова шлейфа у сопла ракеты (%.2f м)" % head.distance_to(nozzle))
		projectile._burst(projectile.global_position)
		await get_tree().physics_frame
		_check(is_instance_valid(smoke) and smoke.get_parent() == self, "после взрыва шлейф остаётся в сцене и догорает")
		_check(is_instance_valid(smoke) and not smoke.emitting, "после взрыва шлейф перестаёт расти")
		if is_instance_valid(smoke):
			smoke.queue_free()
	await get_tree().physics_frame


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
