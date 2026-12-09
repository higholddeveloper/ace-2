class_name ShieldFlash
extends Node3D
## Защитная вспышка: ярко горит несколько секунд и отстаёт от самолёта. Это Trackable,
## поэтому снаряды могут переключиться на неё.

const BURN_TIME := 4.5  ## с, яркое горение
const FADE_TIME := 1.5  ## с, угасание
const PEAK_GLOW := 5.0
const TAIL_GLOW := 2.0  ## яркость в конце горения
const AIR_DRAG := 0.6  ## 1/с, торможение относительно воздуха

var velocity: Vector3 = Vector3.ZERO

var _age: float = 0.0
var _trackable: Trackable
var _light: OmniLight3D


## Создаёт вспышку в точке с начальной скоростью (скорость самолёта плюс выброс).
static func spawn(context: Node, position: Vector3, start_velocity: Vector3, owner_side: StringName) -> ShieldFlash:
	var flash := ShieldFlash.new()
	flash.name = "ShieldFlash"
	flash.velocity = start_velocity
	var parent := context.get_tree().current_scene
	parent.add_child(flash)
	flash.global_position = position
	flash._trackable.side = owner_side
	return flash


func _ready() -> void:
	_trackable = Trackable.new()
	_trackable.name = "Trackable"
	_trackable.is_flash = true
	_trackable.directional_glow = false
	_trackable.glow = PEAK_GLOW
	add_child(_trackable)

	var glow := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	glow.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#fff0c0")
	glow.material_override = material
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)

	_light = OmniLight3D.new()
	_light.light_color = Color("#ffd080")
	_light.light_energy = 3.0
	_light.omni_range = 60.0
	add_child(_light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= BURN_TIME + FADE_TIME:
		queue_free()
		return
	velocity += (Vector3(0.0, -Units.G0, 0.0) - velocity * AIR_DRAG) * delta
	global_position += velocity * delta

	var brightness: float
	if _age < BURN_TIME:
		brightness = lerpf(PEAK_GLOW, TAIL_GLOW, _age / BURN_TIME)
	else:
		brightness = lerpf(TAIL_GLOW, 0.0, (_age - BURN_TIME) / FADE_TIME)
	_trackable.glow = brightness
	_light.light_energy = brightness * 0.6
