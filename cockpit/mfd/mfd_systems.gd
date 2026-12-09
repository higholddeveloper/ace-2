class_name MfdSystems
extends MfdPage
## Страница «СИСТЕМЫ»: двигатель, топливо, перегрузка и угол атаки со шкалами и цветами предупреждений.


func _init() -> void:
	title = "СИСТЕМЫ"


func _draw() -> void:
	if aircraft == null or aircraft.flight_model == null:
		return
	var model := aircraft.flight_model
	var params := aircraft.definition.flight
	var propulsion := aircraft.propulsion
	var control := aircraft.flight_control

	_text(Vector2(32.0, 90.0), "ДВИГАТЕЛЬ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	_bar(Vector2(32.0, 124.0), 200.0, "РУД", aircraft.control_input.throttle,
			"%d%%" % roundi(aircraft.control_input.throttle * 100.0), Palette.TURQUOISE)
	_bar(Vector2(32.0, 160.0), 200.0, "РЕЖИМ", propulsion.power, "ФОРСАЖ" if propulsion.afterburner_active else "%d%%" % roundi(propulsion.power * 100.0),
			Palette.CAUTION if propulsion.afterburner_active else Palette.TURQUOISE)
	var max_thrust := params.thrust_afterburner
	_bar(Vector2(32.0, 196.0), 200.0, "ТЯГА", propulsion.thrust / max_thrust, "%d кН" % roundi(propulsion.thrust / 1000.0), Palette.TURQUOISE)

	_text(Vector2(32.0, 250.0), "ТОПЛИВО", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	var fuel := propulsion.fuel_fraction()
	var fuel_color := Palette.OK if fuel >= 0.25 else (Palette.CAUTION if fuel >= 0.1 else Palette.DANGER)
	_bar(Vector2(32.0, 284.0), 200.0, "ОСТАТОК", fuel, "%d кг" % roundi(propulsion.fuel), fuel_color)

	var health := aircraft.damage_model.fraction()
	_bar(Vector2(32.0, 232.0), 200.0, "ЦЕЛОСТНОСТЬ", health, "%d%%" % roundi(health * 100.0),
			Palette.OK if health >= 0.5 else (Palette.CAUTION if health >= 0.25 else Palette.DANGER))

	_text(Vector2(32.0, 338.0), "ПОЛЁТ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	var g_color := Palette.TURQUOISE if model.load_factor < params.g_max * 0.9 else Palette.CAUTION
	_bar(Vector2(32.0, 372.0), 200.0, "ПЕРЕГРУЗКА", (model.load_factor - params.g_min) / (params.g_max - params.g_min),
			"%.1f g" % model.load_factor, g_color)
	var alpha_limit := deg_to_rad(params.alpha_limit_deg)
	var alpha_color := Palette.CAUTION if control.alpha_limited else Palette.TURQUOISE
	_bar(Vector2(32.0, 408.0), 200.0, "УГОЛ АТАКИ", model.alpha / alpha_limit, "%d°" % roundi(rad_to_deg(model.alpha)), alpha_color)
