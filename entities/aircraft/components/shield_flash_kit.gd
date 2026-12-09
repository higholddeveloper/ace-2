class_name ShieldFlashKit
extends Node
## Защитные вспышки: по команде выбрасывает пару вспышек вниз и назад, пока не кончатся.

const SALVO := 2
const COOLDOWN := 0.25  ## с между залпами
const EJECT_SPEED := 18.0  ## м/с относительно самолёта
const TAIL_OFFSET := Vector3(0.0, -0.6, 5.5)

var aircraft: Aircraft
var charges: int = 0

var _cooldown: float = 0.0


func setup(owner_aircraft: Aircraft) -> void:
	aircraft = owner_aircraft
	reset()


func reset() -> void:
	charges = aircraft.definition.flash_count
	_cooldown = 0.0


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if not aircraft.control_input.consume(ControlInput.RELEASE_FLASH):
		return
	if not aircraft.alive or charges <= 0 or _cooldown > 0.0:
		return
	_cooldown = COOLDOWN
	var basis := aircraft.global_transform.basis
	for index in mini(SALVO, charges):
		var sideways := (float(index) - 0.5) * 2.0 * 0.5
		var eject := (basis.y * -1.0 + basis.x * sideways * 0.6 + basis.z * 0.4).normalized() * EJECT_SPEED
		var position := aircraft.global_transform * (TAIL_OFFSET + Vector3(sideways, 0.0, 0.0))
		ShieldFlash.spawn(aircraft, position, aircraft.linear_velocity + eject, aircraft.trackable.side)
		charges -= 1
