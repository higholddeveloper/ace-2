extends Node
## Снимает кадры для ручной оценки HUD и MFD: песочница с мишенями, выбранная цель, малый
## запас зарядов и вспышек. Нужна графика (не --headless). Пишет PNG в каталог из аргумента out=:
##   Godot_v4.7.2-stable_win64_console.exe --path . res://tools/capture_cockpit.tscn -- out=C:/temp/frames

const SANDBOX := preload("res://sandbox/test_flight/test_flight.tscn")

var _out: String = ""


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("out="):
			_out = argument.trim_prefix("out=")
	_run.call_deferred()


func _run() -> void:
	var sandbox := SANDBOX.instantiate()
	add_child(sandbox)
	await get_tree().create_timer(1.0).timeout
	var aircraft := _find_aircraft(sandbox)
	if aircraft == null:
		push_error("capture_cockpit: самолёт не найден")
		get_tree().quit(1)
		return

	# Свой экран MFD в отдельном SubViewport: оба нужных кадра без игры с переключением страниц.
	var screens: Array[MfdScreen] = []
	var viewports: Array[SubViewport] = []
	for pages: Array[Script] in [[MfdRadar] as Array[Script], [MfdStores] as Array[Script]]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(512, 512)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var screen := MfdScreen.new()
		viewport.add_child(screen)
		add_child(viewport)
		screen.setup(aircraft, pages)
		viewports.append(viewport)
		screens.append(screen)

	# Ждём, пока радар увидит мишени, и выбираем цель.
	await get_tree().create_timer(6.0).timeout
	aircraft.control_input.pulse(ControlInput.TARGET_NEXT)
	await get_tree().create_timer(1.0).timeout
	_save("hud_normal", get_viewport())
	_save("mfd_radar", viewports[0])
	_save("mfd_stores", viewports[1])

	# Малые запасы: цвета должны смениться на жёлтый и красный.
	aircraft.weapon_system.gun_ammo = 40
	aircraft.shield_flash.charges = 0
	aircraft.propulsion.fuel = aircraft.definition.flight.fuel_capacity * 0.15
	for index in aircraft.weapon_system.stores.size():
		aircraft.weapon_system.stores[index] = null
	await get_tree().create_timer(1.0).timeout
	_save("hud_low", get_viewport())
	_save("mfd_stores_low", viewports[1])
	get_tree().quit()


func _find_aircraft(root: Node) -> Aircraft:
	for child in root.get_children():
		if child is Aircraft:
			return child
	return null


func _save(frame_name: String, viewport: Viewport) -> void:
	if _out.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var image := viewport.get_texture().get_image()
	image.save_png("%s/%s.png" % [_out, frame_name])
