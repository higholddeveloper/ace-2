class_name GroundTarget
extends StaticBody3D
## Наземная мишень: неподвижный блок на земле с яркой разметкой, чтобы его было видно
## с высоты. Выбывает от бомбы (урон по DamageModel). В радар и выбор цели не попадает:
## наземные мишени показывают карта и маркеры режима «ЗЕМЛЯ» на стекле (группа GROUP).

## Мишень выбыла или удалена.
signal removed

const GROUP := &"ground_target"
const HIT_POINTS := 120.0
const SIZE := Vector3(22.0, 7.0, 14.0)
const RING_RADIUS := 34.0

var _damage_model: DamageModel


func _ready() -> void:
	add_to_group(GROUP)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SIZE
	shape.shape = box
	shape.position = Vector3(0.0, SIZE.y * 0.5, 0.0)
	add_child(shape)
	_build_visual()

	_damage_model = DamageModel.new()
	_damage_model.name = "DamageModel"
	_damage_model.setup(HIT_POINTS)
	_damage_model.destroyed.connect(_on_destroyed)
	add_child(_damage_model)


## Точка прицеливания: середина крыши.
func aim_point() -> Vector3:
	return global_position + Vector3(0.0, SIZE.y, 0.0)


func _on_destroyed(_source: Node3D) -> void:
	Effects.explosion(self, aim_point(), 26.0)
	removed.emit()
	queue_free()


func _build_visual() -> void:
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = SIZE
	body.mesh = body_mesh
	body.position = Vector3(0.0, SIZE.y * 0.5, 0.0)
	body.material_override = _material(Color("#5a3a32"), false)
	add_child(body)

	# Полосы на крыше: видно сверху, с какой стороны заходить.
	var stripe_material := _material(Color("#f2f2ee"), true)
	for offset: float in [-SIZE.x * 0.28, 0.0, SIZE.x * 0.28]:
		var stripe := MeshInstance3D.new()
		var stripe_mesh := BoxMesh.new()
		stripe_mesh.size = Vector3(2.2, 0.2, SIZE.z * 0.9)
		stripe.mesh = stripe_mesh
		stripe.position = Vector3(offset, SIZE.y + 0.1, 0.0)
		stripe.material_override = stripe_material
		add_child(stripe)

	# Кольцо разметки вокруг мишени.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RING_RADIUS - 2.5
	torus.outer_radius = RING_RADIUS
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.position = Vector3(0.0, 0.4, 0.0)
	ring.material_override = _material(Palette.TARGET, true)
	add_child(ring)


static func _material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
