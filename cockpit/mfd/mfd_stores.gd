class_name MfdStores
extends MfdPage
## Страница «ВООРУЖЕНИЕ»: схема точек подвески, остаток боеприпасов и вспышек, выбранная цель.


func _init() -> void:
	title = "ВООРУЖЕНИЕ"


func _draw() -> void:
	if aircraft == null or aircraft.weapon_system == null:
		return
	var weapons := aircraft.weapon_system
	var hardpoints := aircraft.definition.hardpoints

	# Схема вида сверху: нос вверху, подвески по положению на крыле.
	var center := Vector2(256.0, 190.0)
	draw_line(center + Vector2(0.0, -70.0), center + Vector2(0.0, 80.0), Palette.TURQUOISE_DIM, 6.0)
	draw_line(center + Vector2(-110.0, 20.0), center + Vector2(110.0, 20.0), Palette.TURQUOISE_DIM, 4.0)
	var selected := weapons.selected_projectile()
	for index in hardpoints.size():
		var position := center + Vector2(hardpoints[index].position.x * 22.0, hardpoints[index].position.z * 12.0)
		var weapon: WeaponDefinition = weapons.stores[index] if index < weapons.stores.size() else null
		var color := Palette.PANEL_BORDER
		if weapon != null:
			color = Palette.OK if weapon == selected else Palette.TURQUOISE
		var rect := Rect2(position - Vector2(8.0, 22.0), Vector2(16.0, 44.0))
		draw_rect(rect, Color(color, 0.35 if weapon != null else 0.0))
		draw_rect(rect, color, false, 2.0)

	_text(Vector2(32.0, 330.0), "ПУШКА", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	if weapons.gun_definition != null:
		var ammo_fraction := float(weapons.gun_ammo) / weapons.gun_definition.ammo
		_bar(Vector2(32.0, 358.0), 180.0, "ЗАРЯДЫ", ammo_fraction, "%d" % weapons.gun_ammo,
				Palette.stock_color(ammo_fraction, Palette.TURQUOISE))
	_text(Vector2(32.0, 396.0), "СНАРЯДЫ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	var row := 0
	for projectile in weapons.available_projectiles():
		_text(Vector2(32.0, 424.0 + row * 28.0), "%s %s  x%d" % [">" if projectile == selected else " ", projectile.display_name, weapons.count_of(projectile)],
				HORIZONTAL_ALIGNMENT_LEFT, Palette.OK if projectile == selected else Palette.TURQUOISE_BRIGHT)
		row += 1
	if row == 0:
		_text(Vector2(32.0, 424.0), "НЕТ", HORIZONTAL_ALIGNMENT_LEFT, Palette.DANGER if weapons.carries_projectiles() else Palette.CAUTION)

	_text(Vector2(300.0, 330.0), "ВСПЫШКИ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	var flash_capacity := aircraft.definition.flash_count
	var flash_color := Palette.stock_color(float(aircraft.shield_flash.charges) / flash_capacity, Palette.TURQUOISE_BRIGHT) \
			if flash_capacity > 0 else Palette.TEXT_DIM
	_text(Vector2(300.0, 362.0), "%d" % aircraft.shield_flash.charges, HORIZONTAL_ALIGNMENT_LEFT, flash_color, 30)
	_text(Vector2(300.0, 396.0), "ЦЕЛЬ", HORIZONTAL_ALIGNMENT_LEFT, Palette.TEXT_DIM, 16)
	var status := "НЕТ"
	var status_color := Palette.TEXT_DIM
	if weapons.designated != null:
		status = "ЗАХВАТ" if weapons.locked else "ВЫБРАНА"
		status_color = Palette.OK if weapons.locked else Palette.CAUTION
	_text(Vector2(300.0, 424.0), status, HORIZONTAL_ALIGNMENT_LEFT, status_color)
