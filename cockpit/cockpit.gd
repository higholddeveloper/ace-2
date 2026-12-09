class_name Cockpit
extends Node3D
## Стилизованная кабина: приборная доска, каркас фонаря, два многофункциональных дисплея
## и табло предупреждений. Дисплеи рисуются в SubViewport и выводятся на модель через
## ViewportTexture с шейдером crt_mfd. Кабина — дочерний узел Aircraft (оси самолёта:
## нос −Z, вверх +Y), поэтому камера пилота движется вместе с ним.
## Размеры подогнаны под среднего истребителя; настоящая модель заменит примитивы.

const EYE_POSITION := Vector3(0.0, 0.78, -2.7)
const CRT_SHADER := preload("res://cockpit/shaders/crt_mfd.gdshader")
const VIEWPORT_SIZE := Vector2i(512, 512)

var aircraft: Aircraft
var camera: Camera3D

var _left: MfdScreen
var _right: MfdScreen


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "EyeCamera"
	camera.position = EYE_POSITION
	camera.fov = 80.0
	camera.near = 0.05
	camera.far = 80000.0
	add_child(camera)

	_build_interior()
	var left_pages: Array[Script] = [MfdRadar, MfdStores, MfdAttitude, MfdSystems]
	var right_pages: Array[Script] = [MfdNav, MfdSystems]
	var warning_pages: Array[Script] = [MfdWarnings]
	# Нижний край экранов должен быть выше доски (0,46 м): при наклоне 27° полувысота 0,13 м даёт 0,116 м.
	_left = _add_screen("MfdLeft", Vector3(-0.22, 0.585, -3.3), Vector2(0.26, 0.26), left_pages)
	_right = _add_screen("MfdRight", Vector3(0.22, 0.585, -3.3), Vector2(0.26, 0.26), right_pages)
	_add_screen("Warnings", Vector3(0.0, 0.575, -3.3), Vector2(0.15, 0.22), warning_pages)


## Включает или выключает вид из кабины: камера, видимость самой кабины и скрытие внешней модели.
func set_active(active: bool) -> void:
	visible = active
	if active:
		camera.make_current()
	var model := aircraft.get_node_or_null("Model") as Node3D
	if model != null:
		model.visible = not active


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"mfd_left_next"):
		_left.next_page()
	elif event.is_action_pressed(&"mfd_right_next"):
		_right.next_page()


func _build_interior() -> void:
	var shell := _material(Palette.GRAPHITE, 0.85)
	var panel := _material(Palette.GRAPHITE_LIGHT, 0.7)
	var trim := _material(Palette.TURQUOISE_DIM, 0.4)
	trim.emission_enabled = true
	trim.emission = Palette.TURQUOISE
	trim.emission_energy_multiplier = 0.35

	# Приборная доска: верх на высоте 0,46 м, дальний край скрывает землю ниже −15° под горизонтом.
	_add_box("Dash", Vector3(0.0, 0.23, -3.45), Vector3(1.4, 0.46, 0.9), panel, Vector3.ZERO)
	# Боковые пульты.
	for side: float in [-1.0, 1.0]:
		_add_box("Console%d" % int(side), Vector3(side * 0.72, 0.3, -2.7), Vector3(0.28, 0.45, 2.2), shell, Vector3.ZERO)
		_add_box("ConsoleTrim%d" % int(side), Vector3(side * 0.575, 0.53, -2.7), Vector3(0.01, 0.01, 1.8), trim, Vector3.ZERO)
		# Стойки и рейки фонаря.
		_add_box("Pillar%d" % int(side), Vector3(side * 0.6, 0.95, -3.7), Vector3(0.05, 1.1, 0.06), shell, Vector3(-28.0, 0.0, 0.0))
		_add_box("Rail%d" % int(side), Vector3(side * 0.68, 1.05, -2.0), Vector3(0.05, 0.05, 3.2), shell, Vector3.ZERO)
	_add_box("Bow", Vector3(0.0, 1.38, -3.45), Vector3(1.4, 0.06, 0.06), shell, Vector3.ZERO)


## Экран на модели: SubViewport со страницами и четырёхугольник с шейдером ЭЛТ.
func _add_screen(screen_name: String, at: Vector3, size_m: Vector2, pages: Array[Script]) -> MfdScreen:
	var viewport := SubViewport.new()
	viewport.name = screen_name + "Viewport"
	viewport.size = VIEWPORT_SIZE
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var screen := MfdScreen.new()
	screen.name = screen_name
	viewport.add_child(screen)
	screen.setup(aircraft, pages)

	var material := ShaderMaterial.new()
	material.shader = CRT_SHADER
	material.set_shader_parameter(&"screen_texture", viewport.get_texture())
	var quad := QuadMesh.new()
	quad.size = size_m
	var instance := MeshInstance3D.new()
	instance.name = screen_name + "Quad"
	instance.mesh = quad
	instance.material_override = material
	instance.position = at
	instance.rotation_degrees = Vector3(-27.0, 0.0, 0.0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return screen


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_box(box_name: String, at: Vector3, size_m: Vector3, material: Material, rotation_deg: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size_m
	var instance := MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation_degrees = rotation_deg
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
