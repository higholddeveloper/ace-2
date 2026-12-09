class_name Radar
extends Node
## Бортовой радар. Луч ходит по сектору перед носом; цель попадает в список контактов,
## когда луч проходит через неё, она в пределах дальности (зависит от размера цели) и не закрыта
## рельефом. Контакт без обновления дольше contact_memory исчезает. Работает с частотой 10 Гц.
## Режимы сопровождения добавляются следующими шагами этапа 4.

enum Mode { SCAN }

const UPDATE_INTERVAL := 0.1  ## с
const LOS_MARGIN := 12.0  ## м: луч видимости заканчивается перед целью, чтобы не задеть её тело

var aircraft: Aircraft
var definition: RadarDefinition
var mode: Mode = Mode.SCAN
## Отсчёт времени радара, с.
var time: float = 0.0
## Азимут луча относительно носа, рад (вправо положительный).
var beam_azimuth: float = 0.0
var contacts: Array[RadarContact] = []
var range_index: int = 1

var _since_update: float = 0.0
var _beam_direction: float = 1.0
var _registry: TargetRegistry


func setup(owner_aircraft: Aircraft) -> void:
	aircraft = owner_aircraft
	definition = aircraft.definition.radar
	range_index = clampi(1, 0, definition.range_scales_km.size() - 1)


func reset() -> void:
	contacts.clear()
	beam_azimuth = 0.0
	_beam_direction = 1.0
	_since_update = 0.0


func range_scale_m() -> float:
	return definition.range_scales_km[range_index] * 1000.0


func cycle_range() -> void:
	range_index = (range_index + 1) % definition.range_scales_km.size()


func mode_name() -> String:
	return Mode.keys()[mode]


func contact_for(target: Trackable) -> RadarContact:
	for contact in contacts:
		if contact.target == target:
			return contact
	return null


func _physics_process(delta: float) -> void:
	if aircraft.control_input.consume(ControlInput.RADAR_RANGE):
		cycle_range()
	time += delta
	_since_update += delta
	if _since_update < UPDATE_INTERVAL:
		return
	var step := _since_update
	_since_update = 0.0
	if not aircraft.alive:
		contacts.clear()
		return
	if _registry == null:
		_registry = TargetRegistry.find(self)
		if _registry == null:
			return
	_sweep(step)
	_drop_stale_contacts()


## Двигает луч и обновляет контакты у целей в пройденном лучом интервале азимутов.
func _sweep(step: float) -> void:
	var half_sector := deg_to_rad(definition.azimuth_deg)
	var rate := 2.0 * half_sector / definition.scan_period
	var previous := beam_azimuth
	beam_azimuth += _beam_direction * rate * step
	if absf(beam_azimuth) > half_sector:
		beam_azimuth = clampf(beam_azimuth, -half_sector, half_sector)
		_beam_direction = -_beam_direction
	var beam_half := deg_to_rad(definition.beam_half_width_deg)
	var low := minf(previous, beam_azimuth) - beam_half
	var high := maxf(previous, beam_azimuth) + beam_half

	var to_local := aircraft.global_transform.affine_inverse()
	var origin := aircraft.global_position
	for target in _registry.hostiles_of(aircraft.trackable.side, origin):
		var local := to_local * target.world_position()
		var azimuth := atan2(local.x, -local.z)
		if azimuth < low or azimuth > high or absf(azimuth) > half_sector:
			continue
		if not _can_detect(target, local):
			continue
		var contact := contact_for(target)
		if contact == null:
			contact = RadarContact.new(target)
			contacts.append(contact)
		contact.update(target.world_position(), target.velocity, time)


## Дальность, угол места и прямая видимость; local — положение цели в осях самолёта.
func _can_detect(target: Trackable, local: Vector3) -> bool:
	var distance := local.length()
	var elevation := atan2(local.y, Vector2(local.x, local.z).length())
	if absf(elevation) > deg_to_rad(definition.elevation_deg):
		return false
	var limit := definition.detection_range(target.radar_size)
	if local.y < 0.0:
		limit *= definition.look_down_factor
	if distance > limit:
		return false
	return _has_line_of_sight(target.world_position(), distance)


func _has_line_of_sight(target_position: Vector3, distance: float) -> bool:
	var origin := aircraft.global_position
	var direction := (target_position - origin) / maxf(distance, 0.001)
	var query := PhysicsRayQueryParameters3D.create(origin, target_position - direction * LOS_MARGIN)
	query.exclude = [aircraft.get_rid()]
	return aircraft.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _drop_stale_contacts() -> void:
	for index in range(contacts.size() - 1, -1, -1):
		var contact := contacts[index]
		if not is_instance_valid(contact.target) or contact.age(time) > definition.contact_memory:
			contacts.remove_at(index)
