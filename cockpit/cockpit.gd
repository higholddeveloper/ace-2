class_name Cockpit
extends Node3D
## Кабина: камера пилота и плоская приборная панель поверх изображения (эскиз —
## docs/sample_cabina.jpeg). Кабина — дочерний узел Aircraft (оси самолёта: нос −Z,
## вверх +Y), поэтому камера движется вместе с ним. Панель закрывает низ и бока экрана,
## мир виден в окне фонаря; проекция камеры сдвинута так, чтобы направление носа
## приходилось на центр стекла, а не на центр экрана.

const EYE_POSITION := Vector3(0.0, 0.78, -2.7)
const FOV_DEG := 80.0  ## вертикальный угол обзора, если бы окно было на весь экран
const NEAR := 0.05

var aircraft: Aircraft
var camera: Camera3D
var panel: CockpitPanel

var _layer: CanvasLayer


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "EyeCamera"
	camera.position = EYE_POSITION
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 2.0 * NEAR * tan(deg_to_rad(FOV_DEG * 0.5))
	camera.near = NEAR
	camera.far = 80000.0
	add_child(camera)

	# Слой ниже слоя HUD (1): HUD рисуется поверх стекла.
	_layer = CanvasLayer.new()
	_layer.name = "PanelLayer"
	_layer.layer = 0
	_layer.visible = false
	add_child(_layer)
	panel = CockpitPanel.new()
	panel.name = "CockpitPanel"
	panel.aircraft = aircraft
	_layer.add_child(panel)


## Включает или выключает вид из кабины: камера, панель и скрытие внешней модели.
func set_active(active: bool) -> void:
	visible = active
	_layer.visible = active
	if active:
		_update_projection()
		camera.make_current()
	var model := aircraft.get_node_or_null("Model") as Node3D
	if model != null:
		model.visible = not active


## Главное стекло в координатах экрана: HUD рисуется только в нём.
func hud_rect() -> Rect2:
	return panel.glass_rect()


func _process(_delta: float) -> void:
	if visible:
		_update_projection()


## Сдвиг усечённой пирамиды: ось камеры проходит через центр стекла.
func _update_projection() -> void:
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var center := panel.view_center()
	var ndc := Vector2((center.x - screen.x * 0.5) / (screen.x * 0.5), (screen.y * 0.5 - center.y) / (screen.y * 0.5))
	var half_height := camera.size * 0.5
	var half_width := half_height * screen.x / screen.y
	camera.frustum_offset = Vector2(-ndc.x * half_width, -ndc.y * half_height)
