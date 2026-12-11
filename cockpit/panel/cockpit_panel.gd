class_name CockpitPanel
extends Control
## Плоская приборная панель кабины по эскизу docs/sample_cabina.jpeg: окно фонаря сверху,
## левая колонка (самолёт и состояние), ряд из пяти приборов (на месте компаса — полётная
## карта) и нижний ряд кнопок.
## Раскладка задана в макете 1920×1080 и масштабируется целиком, чтобы круги оставались
## кругами; лишние поля по бокам закрашиваются фоном панели.

const DESIGN_SIZE := Vector2(1920.0, 1080.0)
## Прямоугольник главного стекла в макете: в нём рисуется HUD, на его центр смотрит камера.
const GLASS_RECT := Rect2(412.0, 102.0, 1384.0, 460.0)

var aircraft: Aircraft

var _design: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_design = Control.new()
	_design.name = "Design"
	_design.size = DESIGN_SIZE
	_design.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_design)

	var frame := PanelFrame.new()
	frame.name = "Frame"
	frame.size = DESIGN_SIZE
	_design.add_child(frame)

	_add("Clock", PanelClock.new(), Rect2(1690.0, 14.0, 212.0, 62.0))
	_add("Objective", PanelObjective.new(), Rect2(318.0, 42.0, 1360.0, 36.0))
	_add("AircraftCard", AircraftCard.new(), Rect2(24.0, 318.0, 258.0, 276.0))
	_add("StatusList", StatusList.new(), Rect2(24.0, 624.0, 258.0, 376.0))
	_add("Radar", RadarScope.new(), Rect2(322.0, 582.0, 366.0, 312.0))
	_add("Attitude", AttitudeBall.new(), Rect2(702.0, 582.0, 276.0, 312.0))
	_add("Map", PanelMap.new(), Rect2(992.0, 582.0, 262.0, 312.0))
	_add("FlightData", FlightDataBlock.new(), Rect2(1268.0, 582.0, 352.0, 312.0))
	_add("Throttle", ThrottleGauge.new(), Rect2(1634.0, 582.0, 268.0, 312.0))
	_add("ControlStrip", ControlStrip.new(), Rect2(318.0, 910.0, 1248.0, 158.0))
	_add("StatusButtons", StatusButtons.new(), Rect2(1576.0, 910.0, 330.0, 158.0))

	resized.connect(_fit)
	_fit()


## Центр главного стекла в координатах экрана: туда смотрит камера кабины.
func view_center() -> Vector2:
	return glass_rect().get_center()


## Главное стекло в координатах экрана (для HUD).
func glass_rect() -> Rect2:
	var factor := _design.scale.x
	return Rect2(_design.position + GLASS_RECT.position * factor, GLASS_RECT.size * factor)


func _add(gauge_name: String, gauge: PanelGauge, rect: Rect2) -> void:
	gauge.name = gauge_name
	gauge.aircraft = aircraft
	gauge.position = rect.position
	gauge.size = rect.size
	_design.add_child(gauge)


func _fit() -> void:
	if _design == null:
		return
	var factor := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	if factor <= 0.0:
		return
	_design.scale = Vector2(factor, factor)
	_design.position = ((size - DESIGN_SIZE * factor) * 0.5).floor()
	queue_redraw()


func _draw() -> void:
	# Поля вокруг макета, если окно шире или выше 16:9.
	var design_rect := Rect2(_design.position, DESIGN_SIZE * _design.scale.x)
	var bg := Palette.PANEL_BG
	draw_rect(Rect2(0.0, 0.0, design_rect.position.x, size.y), bg)
	draw_rect(Rect2(design_rect.end.x, 0.0, size.x - design_rect.end.x, size.y), bg)
	draw_rect(Rect2(0.0, 0.0, size.x, design_rect.position.y), bg)
	draw_rect(Rect2(0.0, design_rect.end.y, size.x, size.y - design_rect.end.y), bg)
