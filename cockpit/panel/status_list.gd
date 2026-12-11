class_name StatusList
extends PanelGauge
## Список состояния в левой колонке: квадрат-индикатор (зелёный, жёлтый, красный),
## подпись и полоска запаса для двигателя, пушки, снарядов, бомб, вспышек и перегрузки.


func _init() -> void:
	style = Style.CARD


func _draw_content() -> void:
	var inner := inner_rect()
	draw_line(Vector2(inner.position.x + 16.0, inner.position.y + 44.0), Vector2(inner.end.x - 16.0, inner.position.y + 44.0),
			Palette.TURQUOISE, 2.0)
	text(Vector2(inner.position.x + 18.0, inner.position.y + 32.0), "СОСТОЯНИЕ", HORIZONTAL_ALIGNMENT_LEFT, 16, Palette.TEXT_DIM)
	var rows := _rows()
	for index in rows.size():
		var row: Array = rows[index]
		var y := inner.position.y + 92.0 + index * (54.0 if rows.size() <= 5 else 47.0)
		var indicator: Color = row[2]
		draw_rect(Rect2(Vector2(inner.position.x + 18.0, y - 14.0), Vector2(22.0, 22.0)), indicator)
		text(Vector2(inner.position.x + 56.0, y - 6.0), row[0] as String, HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT)
		var track := Rect2(Vector2(inner.position.x + 56.0, y), Vector2(inner.size.x - 56.0 - 18.0, 12.0))
		draw_rect(track, Color(Palette.TURQUOISE, 0.15))
		var fill := track
		fill.size.x *= clampf(row[1] as float, 0.0, 1.0)
		draw_rect(fill, Palette.TURQUOISE_BRIGHT)


## Строки: [подпись, доля 0…1, цвет индикатора].
func _rows() -> Array:
	var propulsion := aircraft.propulsion
	var weapons := aircraft.weapon_system
	var rows: Array = []

	var engine_color := Palette.OK
	if propulsion.fuel <= 0.0 or not aircraft.alive:
		engine_color = Palette.DANGER
	elif propulsion.afterburner_active:
		engine_color = Palette.CAUTION
	rows.append(["ДВИГАТЕЛЬ  %d%%" % roundi(propulsion.power * 100.0), propulsion.power, engine_color])

	if weapons.gun_definition != null:
		var ammo := float(weapons.gun_ammo) / weapons.gun_definition.ammo
		rows.append(["ПУШКА  %d" % weapons.gun_ammo, ammo, Palette.stock_color(ammo, Palette.OK)])

	# Снаряды и бомбы отдельными строками: загружено сейчас против загрузки вылета.
	for bombs: bool in [false, true]:
		var capacity := 0
		for weapon in weapons.loadout_list():
			if weapon != null and weapon.is_bomb() == bombs:
				capacity += 1
		if capacity == 0:
			continue
		var loaded := 0
		for weapon in weapons.stores:
			if weapon != null and weapon.is_bomb() == bombs:
				loaded += 1
		var share := float(loaded) / capacity
		rows.append(["%s  %d" % ["БОМБЫ" if bombs else "СНАРЯДЫ", loaded], share, Palette.stock_color(share, Palette.OK, 0.3)])

	var flashes := aircraft.definition.flash_count
	if flashes > 0:
		var share := float(aircraft.shield_flash.charges) / flashes
		rows.append(["ВСПЫШКИ  %d" % aircraft.shield_flash.charges, share, Palette.stock_color(share, Palette.OK)])

	var load := aircraft.flight_model.load_factor
	var g_max := aircraft.definition.flight.g_max
	var g_color := Palette.OK
	if aircraft.warning_system.active.has(&"over_g"):
		g_color = Palette.alert_color(aircraft.warning_system.active[&"over_g"] as Palette.Alert)
	rows.append(["ПЕРЕГРУЗКА  %.1f" % load, absf(load) / g_max, g_color])
	return rows
