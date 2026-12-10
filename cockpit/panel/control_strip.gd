class_name ControlStrip
extends PanelGauge
## Нижний ряд: две кнопки (масштаб РЛС и выбранный снаряд), экран сообщений с запасами,
## значок цели и сведения о цели. Кнопки показывают состояние; нажимаются клавишами F и X.

const BUTTON_RADAR := Rect2(40.0, 60.0, 144.0, 58.0)
const BUTTON_WEAPON := Rect2(214.0, 60.0, 144.0, 58.0)
const SCREEN_CELL := Rect2(378.0, 12.0, 466.0, 134.0)
const ICON_CELL := Rect2(848.0, 12.0, 168.0, 134.0)
const TARGET_CELL := Rect2(1020.0, 12.0, 216.0, 134.0)


func _draw_content() -> void:
	var weapons := aircraft.weapon_system
	for cell: Rect2 in [SCREEN_CELL, ICON_CELL, TARGET_CELL]:
		draw_rect(cell, Palette.SCREEN)
		draw_rect(cell, Palette.METAL_DARK, false, 3.0)

	var radar_text := "РЛС %d КМ" % roundi(aircraft.radar.range_scale_m() / 1000.0) if aircraft.radar != null else "РЛС НЕТ"
	_key_button(BUTTON_RADAR, "F", radar_text)
	var selected := weapons.selected_projectile()
	var weapon_text := "СНАРЯД ×%d" % weapons.count_of(selected) if selected != null else "СНАРЯДОВ 0"
	_key_button(BUTTON_WEAPON, "X", weapon_text)

	_draw_messages(weapons)
	_draw_target(weapons)


func _key_button(rect: Rect2, key: String, label: String) -> void:
	draw_button(rect, Palette.METAL, Palette.METAL_LIGHT, 3)
	draw_line(rect.position + Vector2(12.0, 5.0), Vector2(rect.end.x - 12.0, rect.position.y + 5.0), Color(Color.WHITE, 0.25), 2.0)
	text(rect.get_center() + Vector2(0.0, 7.0), label, HORIZONTAL_ALIGNMENT_CENTER, 17, Color.WHITE)
	text(rect.position + Vector2(rect.size.x * 0.5, -10.0), key, HORIZONTAL_ALIGNMENT_CENTER, 14, Palette.TEXT_DIM)


## Экран сообщений: главное предупреждение (или «ГОТОВ») и строка запасов.
func _draw_messages(weapons: WeaponSystem) -> void:
	var center_x := SCREEN_CELL.get_center().x
	var message := "ГОТОВ"
	var message_color := Palette.OK
	if not aircraft.alive:
		message = "САМОЛЁТ ВЫБЫЛ"
		message_color = Palette.DANGER
	else:
		var warnings := aircraft.warning_system
		for id in warnings.sorted_active():
			if warnings.active[id] >= Palette.Alert.ADVISORY:
				message = warnings.text_for(id)
				message_color = Palette.alert_color(warnings.active[id] as Palette.Alert)
				break
	text(Vector2(center_x, SCREEN_CELL.position.y + 54.0), message, HORIZONTAL_ALIGNMENT_CENTER, 26, message_color)

	var parts: Array[String] = []
	var colors: Array[Color] = []
	if weapons.gun_definition != null:
		parts.append("ЗАРЯДЫ %d" % weapons.gun_ammo)
		colors.append(Palette.stock_color(float(weapons.gun_ammo) / weapons.gun_definition.ammo, Palette.TURQUOISE_BRIGHT))
	var projectiles := 0
	for projectile in weapons.available_projectiles():
		projectiles += weapons.count_of(projectile)
	parts.append("СНАРЯДЫ %d" % projectiles)
	colors.append(Palette.TURQUOISE_BRIGHT if projectiles > 0 else Palette.DANGER)
	var flash_capacity := aircraft.definition.flash_count
	if flash_capacity > 0:
		parts.append("ВСПЫШКИ %d" % aircraft.shield_flash.charges)
		colors.append(Palette.stock_color(float(aircraft.shield_flash.charges) / flash_capacity, Palette.TURQUOISE_BRIGHT))
	var gap := 28.0
	var total := gap * (parts.size() - 1)
	for part in parts:
		total += text_width(part, 18)
	var x := center_x - total * 0.5
	for index in parts.size():
		text(Vector2(x, SCREEN_CELL.position.y + 104.0), parts[index], HORIZONTAL_ALIGNMENT_LEFT, 18, colors[index])
		x += text_width(parts[index], 18) + gap


## Значок цели (тусклый — нет, жёлтый — выбрана, зелёный — захват) и расстояние до неё.
func _draw_target(weapons: WeaponSystem) -> void:
	var target := weapons.designated if weapons.designated != null and is_instance_valid(weapons.designated) else null
	var color := Color(Palette.TURQUOISE, 0.45)
	var status := "ЦЕЛИ НЕТ"
	if target != null:
		color = Palette.OK if weapons.locked else Palette.CAUTION
		status = "ЗАХВАТ" if weapons.locked else "ЦЕЛЬ"
	draw_orbit_icon(ICON_CELL.get_center() + Vector2(0.0, -10.0), color)
	text(Vector2(ICON_CELL.get_center().x, ICON_CELL.end.y - 12.0), status, HORIZONTAL_ALIGNMENT_CENTER, 15, color)

	var left := TARGET_CELL.position.x + 16.0
	if target != null:
		var position := target.world_position()
		text(Vector2(left, TARGET_CELL.position.y + 40.0), "ДАЛЬН  %.1f км" % (aircraft.global_position.distance_to(position) / 1000.0),
				HORIZONTAL_ALIGNMENT_LEFT, 18, color)
		text(Vector2(left, TARGET_CELL.position.y + 74.0), "ВЫСОТА  %d м" % roundi(position.y), HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
		text(Vector2(left, TARGET_CELL.position.y + 108.0), "Tab — следующая", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)
	else:
		var contacts := aircraft.radar.contacts.size() if aircraft.radar != null else 0
		text(Vector2(left, TARGET_CELL.position.y + 40.0), "КОНТАКТЫ  %d" % contacts, HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
		text(Vector2(left, TARGET_CELL.position.y + 74.0), "Tab — выбрать", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)
