class_name ControlStrip
extends PanelGauge
## Нижний ряд: две кнопки (масштаб РЛС и режим ВОЗДУХ/ЗЕМЛЯ), экран сообщений со значком
## выбранного оружия и запасами, малый компас и сведения о цели. Кнопки показывают
## состояние; нажимаются клавишами F и X.

const COMPASS_LETTERS: Dictionary[int, String] = {0: "С", 90: "В", 180: "Ю", 270: "З"}
const ICON_AREA_WIDTH := 150.0  ## левая часть экрана сообщений под значок оружия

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
	var selected := weapons.selected_weapon()
	var weapon_text := "ПУСТО"
	if selected != null:
		weapon_text = "%s ×%d" % ["ЗЕМЛЯ" if selected.is_bomb() else "ВОЗДУХ", weapons.count_of(selected)]
	_key_button(BUTTON_WEAPON, "X", weapon_text)

	_draw_messages(weapons)
	_draw_compass()
	if weapons.mode() == WeaponSystem.Mode.GROUND:
		_draw_ground_target()
	else:
		_draw_target(weapons)


func _key_button(rect: Rect2, key: String, label: String) -> void:
	draw_button(rect, Palette.METAL, Palette.METAL_LIGHT, 3)
	draw_line(rect.position + Vector2(12.0, 5.0), Vector2(rect.end.x - 12.0, rect.position.y + 5.0), Color(Color.WHITE, 0.25), 2.0)
	text(rect.get_center() + Vector2(0.0, 7.0), label, HORIZONTAL_ALIGNMENT_CENTER, 17, Color.WHITE)
	text(rect.position + Vector2(rect.size.x * 0.5, -10.0), key, HORIZONTAL_ALIGNMENT_CENTER, 14, Palette.TEXT_DIM)


## Экран сообщений: слева значок выбранного оружия, справа главное предупреждение
## (или «ГОТОВ»), внизу строка запасов.
func _draw_messages(weapons: WeaponSystem) -> void:
	var selected := weapons.selected_weapon()
	var icon_center := Vector2(SCREEN_CELL.position.x + ICON_AREA_WIDTH * 0.5, SCREEN_CELL.position.y + 40.0)
	if selected != null:
		draw_weapon_icon(icon_center, 104.0, selected, Palette.TURQUOISE_BRIGHT)
		text(Vector2(icon_center.x, SCREEN_CELL.position.y + 86.0), "%s ×%d" % [selected.display_name.to_upper(), weapons.count_of(selected)],
				HORIZONTAL_ALIGNMENT_CENTER, 14, Palette.TEXT)
	else:
		draw_weapon_icon(icon_center, 104.0, null, Color(Palette.TURQUOISE, 0.25))
		text(Vector2(icon_center.x, SCREEN_CELL.position.y + 86.0), "ПОДВЕСКА ПУСТА", HORIZONTAL_ALIGNMENT_CENTER, 14, Palette.DANGER)
	var divider_x := SCREEN_CELL.position.x + ICON_AREA_WIDTH
	draw_line(Vector2(divider_x, SCREEN_CELL.position.y + 12.0), Vector2(divider_x, SCREEN_CELL.position.y + 96.0), Palette.METAL_DARK, 2.0)
	draw_line(Vector2(SCREEN_CELL.position.x + 12.0, SCREEN_CELL.position.y + 104.0),
			Vector2(SCREEN_CELL.end.x - 12.0, SCREEN_CELL.position.y + 104.0), Palette.METAL_DARK, 2.0)

	var center_x := (divider_x + SCREEN_CELL.end.x) * 0.5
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
	var message_size := 26 if text_width(message, 26) < SCREEN_CELL.end.x - divider_x - 16.0 else 20
	text(Vector2(center_x, SCREEN_CELL.position.y + 62.0), message, HORIZONTAL_ALIGNMENT_CENTER, message_size, message_color)

	var parts: Array[String] = []
	var colors: Array[Color] = []
	if weapons.gun_definition != null:
		parts.append("ЗАРЯДЫ %d" % weapons.gun_ammo)
		colors.append(Palette.stock_color(float(weapons.gun_ammo) / weapons.gun_definition.ammo, Palette.TURQUOISE_BRIGHT))
	var projectiles := 0
	for projectile in weapons.available_projectiles():
		projectiles += weapons.count_of(projectile)
	if weapons.carries_projectiles():
		parts.append("СНАРЯДЫ %d" % projectiles)
		colors.append(Palette.TURQUOISE_BRIGHT if projectiles > 0 else Palette.DANGER)
	if weapons.carries_bombs():
		parts.append("БОМБЫ %d" % weapons.bomb_count())
		colors.append(Palette.TURQUOISE_BRIGHT if weapons.bomb_count() > 0 else Palette.DANGER)
	var flash_capacity := aircraft.definition.flash_count
	if flash_capacity > 0:
		parts.append("ВСПЫШКИ %d" % aircraft.shield_flash.charges)
		colors.append(Palette.stock_color(float(aircraft.shield_flash.charges) / flash_capacity, Palette.TURQUOISE_BRIGHT))
	var font_size := 16
	var gap := 18.0
	var total := gap * (parts.size() - 1)
	for part in parts:
		total += text_width(part, font_size)
	if total > SCREEN_CELL.size.x - 20.0:
		font_size = 14
		gap = 12.0
		total = gap * (parts.size() - 1)
		for part in parts:
			total += text_width(part, font_size)
	var x := SCREEN_CELL.get_center().x - total * 0.5
	for index in parts.size():
		text(Vector2(x, SCREEN_CELL.position.y + 126.0), parts[index], HORIZONTAL_ALIGNMENT_LEFT, font_size, colors[index])
		x += text_width(parts[index], font_size) + gap


## Малый компас под картой: картушка поворачивается за курсом, указатель смотрит вверх,
## под ним курс цифрами.
func _draw_compass() -> void:
	var center := ICON_CELL.get_center() + Vector2(0.0, -12.0)
	var radius := 46.0
	var forward := -aircraft.global_transform.basis.z
	var heading := fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	draw_arc(center, radius, 0.0, TAU, 56, Palette.TURQUOISE, 2.0, true)
	for degrees in range(0, 360, 10):
		var direction := _compass_direction(float(degrees) - heading)
		var length := 8.0 if degrees % 30 == 0 else 4.0
		draw_line(center + direction * (radius - 2.0), center + direction * (radius - 2.0 - length),
				Palette.TURQUOISE_BRIGHT, 2.0 if degrees % 30 == 0 else 1.2, true)
	for degrees: int in COMPASS_LETTERS:
		var at := center + _compass_direction(float(degrees) - heading) * (radius - 20.0)
		var letter_color := Palette.TARGET if degrees == 0 else Color.WHITE
		text(at + Vector2(0.0, 6.0), COMPASS_LETTERS[degrees], HORIZONTAL_ALIGNMENT_CENTER, 16, letter_color)
	draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -radius - 6.0), center + Vector2(7.0, -radius + 6.0),
			center + Vector2(-7.0, -radius + 6.0)]), Palette.CAUTION)
	draw_circle(center, 3.0, Palette.TURQUOISE_BRIGHT)
	text(Vector2(center.x, ICON_CELL.end.y - 10.0), "КУРС %03d" % posmod(roundi(heading), 360), HORIZONTAL_ALIGNMENT_CENTER, 16, Color.WHITE)


static func _compass_direction(degrees: float) -> Vector2:
	var angle := deg_to_rad(degrees)
	return Vector2(sin(angle), -cos(angle))


## Режим ЗЕМЛЯ: ближайшая наземная мишень — дальность и пеленг, и подсказка про прицел.
func _draw_ground_target() -> void:
	var left := TARGET_CELL.position.x + 16.0
	var nearest: GroundTarget = null
	var best := INF
	for node in aircraft.get_tree().get_nodes_in_group(GroundTarget.GROUP):
		var target := node as GroundTarget
		if target == null or target.is_queued_for_deletion():
			continue
		var distance := aircraft.global_position.distance_to(target.global_position)
		if distance < best:
			best = distance
			nearest = target
	text(Vector2(left, TARGET_CELL.position.y + 28.0), "ЗЕМЛЯ", HORIZONTAL_ALIGNMENT_LEFT, 15, Palette.TARGET)
	if nearest == null:
		text(Vector2(left, TARGET_CELL.position.y + 62.0), "МИШЕНЕЙ НЕТ", HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
		text(Vector2(left, TARGET_CELL.position.y + 112.0), "X — сменить оружие", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)
		return
	var offset := nearest.global_position - aircraft.global_position
	var bearing := fposmod(rad_to_deg(atan2(offset.x, -offset.z)), 360.0)
	text(Vector2(left, TARGET_CELL.position.y + 60.0), "МИШЕНЬ  %.1f км" % (best / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TARGET)
	text(Vector2(left, TARGET_CELL.position.y + 88.0), "ПЕЛЕНГ  %03d" % posmod(roundi(bearing), 360), HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
	text(Vector2(left, TARGET_CELL.position.y + 116.0), "кружок на мишень, Enter", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)


## Режим ВОЗДУХ: состояние цели (тусклое — нет, жёлтое — выбрана, зелёное — захват)
## и расстояние до неё.
func _draw_target(weapons: WeaponSystem) -> void:
	var target := weapons.designated if weapons.designated != null and is_instance_valid(weapons.designated) else null
	var color := Color(Palette.TURQUOISE_BRIGHT, 0.6)
	var status := "ЦЕЛИ НЕТ"
	if target != null:
		color = Palette.OK if weapons.locked else Palette.CAUTION
		status = "ЗАХВАТ" if weapons.locked else "ЦЕЛЬ"
	var left := TARGET_CELL.position.x + 16.0
	draw_circle(Vector2(left + 6.0, TARGET_CELL.position.y + 23.0), 6.0, color)
	text(Vector2(left + 20.0, TARGET_CELL.position.y + 29.0), status, HORIZONTAL_ALIGNMENT_LEFT, 15, color)
	if target != null:
		var position := target.world_position()
		text(Vector2(left, TARGET_CELL.position.y + 60.0), "ДАЛЬН  %.1f км" % (aircraft.global_position.distance_to(position) / 1000.0),
				HORIZONTAL_ALIGNMENT_LEFT, 18, color)
		text(Vector2(left, TARGET_CELL.position.y + 88.0), "ВЫСОТА  %d м" % roundi(position.y), HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
		text(Vector2(left, TARGET_CELL.position.y + 116.0), "Tab — следующая", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)
	else:
		var contacts := aircraft.radar.contacts.size() if aircraft.radar != null else 0
		text(Vector2(left, TARGET_CELL.position.y + 60.0), "КОНТАКТЫ  %d" % contacts, HORIZONTAL_ALIGNMENT_LEFT, 18, Palette.TEXT)
		text(Vector2(left, TARGET_CELL.position.y + 116.0), "Tab — выбрать", HORIZONTAL_ALIGNMENT_LEFT, 14, Palette.TEXT_DIM)
