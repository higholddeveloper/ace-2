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


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if condition else "FAIL", text])
	if not condition:
		_failures += 1
