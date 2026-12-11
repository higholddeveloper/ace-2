class_name AircraftDefinition
extends ContentDefinition
## Описание самолёта: модель, кабина, параметры полёта, прочность и оснащение.
## Радар задаётся отдельным ресурсом (radar); предупреждение о захвате добавится на этапе 4.

## Класс машины: fighter, interceptor, attack (подпись в ангаре — role_name()).
@export var role: StringName = &"fighter"
## Место в списке ангара (меньше — выше).
@export var hangar_order: int = 0
@export var model_scene: PackedScene
## Сцена кабины; общая для нескольких самолётов или своя. Получает самолёт через свойство aircraft.
@export var cockpit_scene: PackedScene
@export var flight: FlightModelParams
@export var hit_points: float = 100.0
## Условный размер для радара, м²: от него зависит, с какого расстояния самолёт виден на радаре.
@export var radar_size: float = 5.0
## Силуэт вид сверху для карточки на панели и для ангара; пусто — силуэт по умолчанию.
@export var silhouette: AircraftSilhouette

@export_group("Датчики")
@export var radar: RadarDefinition

@export_group("Вооружение")
@export var gun: WeaponDefinition
@export var hardpoints: Array[HardpointDefinition] = []
## Оружие по умолчанию: элемент i относится к hardpoints[i]; пустое место — точка свободна.
@export var default_weapons: Array[WeaponDefinition] = []
@export var flash_count: int = 30


const ROLE_NAMES: Dictionary[StringName, String] = {
	&"fighter": "истребитель",
	&"interceptor": "перехватчик",
	&"attack": "штурмовик",
}


func role_name() -> String:
	return ROLE_NAMES.get(role, String(role))


## Тяговооружённость с полным топливом без подвесок, на максимальном режиме.
func thrust_to_weight() -> float:
	if flight == null:
		return 0.0
	return flight.max_thrust() / ((flight.mass_empty + flight.fuel_capacity) * 9.81)


func validate() -> PackedStringArray:
	var problems := super.validate()
	if model_scene == null:
		problems.append("не задана model_scene")
	if flight == null:
		problems.append("не заданы параметры полёта flight")
	else:
		problems.append_array(flight.validate())
	if hit_points <= 0.0:
		problems.append("hit_points должны быть больше нуля")
	if radar_size <= 0.0:
		problems.append("radar_size должна быть больше нуля")
	if radar != null:
		problems.append_array(radar.validate())
	if gun != null and gun.category != WeaponDefinition.Category.GUN:
		problems.append("gun: «%s» не является пушкой" % gun.id)
	if default_weapons.size() > hardpoints.size():
		problems.append("default_weapons длиннее списка hardpoints")
	for index in mini(default_weapons.size(), hardpoints.size()):
		var weapon := default_weapons[index]
		if weapon != null and not hardpoints[index].accepts(weapon):
			problems.append("точка «%s» не принимает «%s»" % [hardpoints[index].id, weapon.id])
	return problems
