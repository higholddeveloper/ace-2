class_name RadarDefinition
extends ContentDefinition
## Описание бортового радара: дальность, сектор обзора, скорость сканирования и память контактов.

## Дальность обнаружения цели с эталонным размером, м.
@export var max_range: float = 60000.0
## Эталонный размер цели, м²: дальность обнаружения растёт как корень четвёртой степени из размера цели.
@export var reference_size: float = 5.0
## Половина сектора по азимуту и по углу места, градусов.
@export var azimuth_deg: float = 60.0
@export var elevation_deg: float = 25.0
## Время полного прохода луча по сектору (из края в край), с.
@export var scan_period: float = 2.4
## Половина ширины луча, градусов.
@export var beam_half_width_deg: float = 3.0
## Сколько секунд контакт живёт без обновления.
@export var contact_memory: float = 4.0
## Множитель дальности для целей ниже горизонта носителя: отражения от земли мешают смотреть вниз.
@export_range(0.1, 1.0) var look_down_factor: float = 0.75
## Масштабы страницы радара, км от низа экрана до верха.
@export var range_scales_km: PackedFloat32Array = PackedFloat32Array([20.0, 40.0, 80.0])


## Дальность обнаружения цели с заданным размером, м.
func detection_range(radar_size: float) -> float:
	return max_range * pow(maxf(radar_size, 0.0) / reference_size, 0.25)


func validate() -> PackedStringArray:
	var problems := super.validate()
	if max_range <= 0.0 or reference_size <= 0.0:
		problems.append("радар: max_range и reference_size должны быть больше нуля")
	if azimuth_deg <= 0.0 or elevation_deg <= 0.0 or beam_half_width_deg <= 0.0:
		problems.append("радар: сектор и ширина луча должны быть больше нуля")
	if scan_period <= 0.0 or contact_memory < scan_period:
		problems.append("радар: contact_memory не может быть меньше scan_period")
	if range_scales_km.is_empty():
		problems.append("радар: не заданы масштабы range_scales_km")
	return problems
