class_name SmokeTrail
extends MeshInstance3D
## Дымовой шлейф ракеты: сплошная лента вдоль пройденного пути. В отличие от частиц не рвётся на
## отдельные клубки на большой скорости и не зависит от качества графики. Лента лежит в мировых
## координатах, а к ракете привязана только свежая «голова». Точки стареют: лента расширяется,
## светлеет и тает; когда не осталось ни одной, узел сам удаляется.

const SHADER := preload("res://entities/effects/smoke_trail.gdshader")
const LIFETIME := 3.6  ## с жизни точки
const SPACING := 7.0  ## м между сохранёнными точками
const MAX_POINTS := 200
const WIDTH_START := 1.0  ## м
const WIDTH_END := 9.0  ## м
const ALPHA_MAX := 0.75
const FADE_IN := 0.04  ## с, за которые у сопла дым набирает плотность
const WARM := Color(1.0, 0.92, 0.75)
const COOL := Color(0.8, 0.82, 0.85)

var emitting: bool = true

var _points: Array[Vector3] = []
var _ages: Array[float] = []
var _head: Vector3 = Vector3.ZERO
var _has_head: bool = false
var _mesh: ImmediateMesh


func _init() -> void:
	name = "SmokeTrail"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh = ImmediateMesh.new()
	mesh = _mesh
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material_override = material


func _process(delta: float) -> void:
	step(delta)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	rebuild(camera.global_position if camera != null else Vector3.INF)


## Ракета сообщает, где сейчас сопло. Голова следует за ним точно, новая точка ленты
## сохраняется, когда ракета отлетела на SPACING.
func move_to(position: Vector3) -> void:
	if not emitting:
		return
	_head = position
	_has_head = true
	if _points.is_empty() or _points[_points.size() - 1].distance_to(position) >= SPACING:
		_commit()


## Двигатель выключен или ракета сработала: лента больше не растёт, а догорает.
func finish() -> void:
	if emitting and _has_head:
		_commit()
	emitting = false


## Число точек ленты, включая голову (для проверок).
func point_count() -> int:
	return _points.size() + (1 if _has_head and emitting else 0)


func step(delta: float) -> void:
	for index in _ages.size():
		_ages[index] += delta
	while not _ages.is_empty() and _ages[0] >= LIFETIME:
		_points.remove_at(0)
		_ages.remove_at(0)
	if not emitting and _points.is_empty() and is_inside_tree():
		queue_free()


## Пересобирает ленту. camera — положение камеры: лента разворачивается к ней боком;
## Vector3.INF означает «камеры нет», тогда боковая ось берётся от вертикали.
func rebuild(camera: Vector3) -> void:
	_mesh.clear_surfaces()
	var points: Array[Vector3] = _points.duplicate()
	var ages: Array[float] = _ages.duplicate()
	if emitting and _has_head:
		points.append(_head)
		ages.append(0.0)
	var count := points.size()
	if count < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in count:
		var behind := points[maxi(index - 1, 0)]
		var ahead := points[mini(index + 1, count - 1)]
		var along := ahead - behind
		if along.length_squared() < 0.0001:
			along = Vector3.FORWARD
		along = along.normalized()
		var view: Vector3 = Vector3.UP if camera == Vector3.INF else camera - points[index]
		var side := along.cross(view)
		if side.length_squared() < 0.0001:
			side = along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP)
		side = side.normalized()
		var life := clampf(ages[index] / LIFETIME, 0.0, 1.0)
		var width := lerpf(WIDTH_START, WIDTH_END, sqrt(life))
		width *= 1.0 + 0.12 * sin(float(index) * 1.9 + points[index].x * 0.01)
		var tint := WARM.lerp(COOL, clampf(life * 3.0, 0.0, 1.0))
		var alpha := ALPHA_MAX * pow(1.0 - life, 1.5) * clampf(ages[index] / FADE_IN, 0.0, 1.0)
		var color := Color(tint.r, tint.g, tint.b, alpha)
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(0.0, 0.0))
		_mesh.surface_add_vertex(points[index] - side * width * 0.5)
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(1.0, 0.0))
		_mesh.surface_add_vertex(points[index] + side * width * 0.5)
	_mesh.surface_end()


func _commit() -> void:
	_points.append(_head)
	_ages.append(0.0)
	if _points.size() > MAX_POINTS:
		_points.remove_at(0)
		_ages.remove_at(0)
