extends Node3D
## Процедурная модель реактивного самолёта (нос — −Z). Размеры и компоновка задаются
## свойствами, поэтому разные самолёты — это разные .tscn с этим же скриптом
## (striker: placeholder_jet.tscn, остальные — models/<id>_jet.tscn).
## Геометрия строится в коде при загрузке: фюзеляж и гондолы — лофтингом по сечениям,
## крылья, оперение и наплывы — несущими поверхностями с профилем, фонарь — стеклянным
## эллипсоидом. Цвет задаётся цветом вершин: верх окраски, светлое брюхо, тёмный обтекатель
## носа и цветные законцовки. Сопла — узлы Nozzle*, по ним ставится пламя.
## Заменяется настоящей моделью из assets/ без правки кода: достаточно указать другую
## model_scene в AircraftDefinition.

@export_group("Фюзеляж")
@export var fuselage_length: float = 13.5
@export var fuselage_radius: float = 0.85
@export var nose_length: float = 3.0
@export var canopy_z: float = -3.0

@export_group("Крыло")
@export var wing_span: float = 9.4
@export var wing_root_chord: float = 4.4
@export var wing_tip_chord: float = 1.4
@export var wing_sweep_deg: float = 32.0
@export var wing_z: float = 1.2
@export var wing_y: float = -0.12
## Поперечное V крыла: плюс — концы выше корня, минус — ниже.
@export var wing_dihedral_deg: float = 0.0
## Наплыв крыла вдоль фюзеляжа к кабине, м по длине (0 — нет).
@export var lerx_length: float = 3.0

@export_group("Оперение")
@export var tail_span: float = 5.6
@export var tail_z: float = 5.6
@export var tail_y: float = -0.1
## Два киля (с развалом наружу) или один по оси.
@export var twin_fins: bool = true
@export var fin_height: float = 2.4
@export var fin_offset_x: float = 1.4
@export var fin_z: float = 4.8

@export_group("Двигатели")
## 1 — один двигатель в фюзеляже, 2 — две гондолы по бокам.
@export_range(1, 2) var engines: int = 2
@export var engine_offset_x: float = 1.3
@export var engine_y: float = -0.15
@export var engine_radius: float = 0.55
@export var engine_length: float = 7.0
@export var engine_z: float = 2.6

@export_group("Окраска")
@export var hull_color: Color = Color("#262d34")
@export var accent_color: Color = Color("#39d0c8")

const RING_POINTS := 24
const AIRFOIL_SAMPLES := 9
const SECTION_STEP := 0.55  ## шаг сечений фюзеляжа, м
const SUPER_EXPONENT := 2.6  ## 2 — эллипс, больше — «скруглённый прямоугольник»
const BELLY_SHARE := 0.88  ## нижняя половина сечения чуть площе верхней
const NOSE_OVERHANG := 0.4  ## какая доля длины носа выступает за фюзеляж
const NOZZLE_LENGTH := 0.55
const BELLY_LIGHTEN := 0.12
const RADOME_DARKEN := 0.4

var _hull_material: StandardMaterial3D
var _dark_material: StandardMaterial3D


func _ready() -> void:
	_hull_material = _vertex_material(0.42)
	_dark_material = _material(Palette.METAL_DARK, 0.6)
	_build_fuselage()
	_build_canopy()
	_build_wings()
	_build_tail()
	_build_engines()
	_build_wing_lights()


# --- фюзеляж, гондолы, сопла -------------------------------------------------------------

## Радиус фюзеляжа в точке z: заострённый нос, цилиндр, сужение к хвосту.
func _fuselage_radius_at(z: float) -> float:
	var nose_tip := _nose_tip_z()
	var tail := fuselage_length * 0.5
	var nose_end := nose_tip + nose_length
	if z < nose_end:
		var s := clampf((z - nose_tip) / nose_length, 0.0, 1.0)
		return fuselage_radius * (0.04 + 0.96 * (1.0 - pow(1.0 - s, 1.9)))
	var taper_start := tail - fuselage_length * 0.32
	if z <= taper_start:
		return fuselage_radius
	var u := clampf((z - taper_start) / (tail - taper_start), 0.0, 1.0)
	return fuselage_radius * lerpf(1.0, _tail_taper(), smoothstep(0.0, 1.0, u))


func _tail_taper() -> float:
	return 0.55 if engines == 2 else 0.78


func _nose_tip_z() -> float:
	return -fuselage_length * 0.5 - nose_length * NOSE_OVERHANG


func _build_fuselage() -> void:
	var nose_tip := _nose_tip_z()
	var tail := fuselage_length * 0.5
	var count := int(ceil((tail - nose_tip) / SECTION_STEP)) + 1
	var belly := hull_color.lightened(BELLY_LIGHTEN)
	var radome := hull_color.darkened(RADOME_DARKEN)
	var sections: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	for index in count:
		var z := lerpf(nose_tip, tail, float(index) / (count - 1))
		var radius := _fuselage_radius_at(z)
		var ring := PackedVector3Array()
		var paint := PackedColorArray()
		for point in RING_POINTS:
			var angle := TAU * point / RING_POINTS
			var spot := _superellipse(angle, radius * 0.94, radius * (BELLY_SHARE if sin(angle) < 0.0 else 1.0))
			ring.append(Vector3(spot.x, spot.y, z))
			var base := hull_color.lerp(belly, smoothstep(0.05, -0.55, sin(angle)))
			if z < nose_tip + nose_length * 0.55:
				base = radome
			paint.append(base)
		sections.append(ring)
		colors.append(paint)
	var mesh := _skin(sections, colors, false, Color(0, 0, 0, 0), hull_color.darkened(0.5))
	_add_mesh("Fuselage", mesh, _hull_material, Vector3.ZERO)

	if engines == 1:
		_build_belly_intake()


## Воздухозаборник одномоторного: обтекатель под фюзеляжем и тёмное жерло спереди.
func _build_belly_intake() -> void:
	var front := -fuselage_length * 0.5 + nose_length + 1.0
	var length := 3.2
	var width := fuselage_radius * 0.95
	var height := fuselage_radius * 0.7
	var fairing := BoxMesh.new()
	fairing.size = Vector3(width, height, length)
	var instance := _add_mesh("IntakeFairing", fairing, _hull_material, Vector3(0.0, -fuselage_radius * 0.66, front + length * 0.5))
	instance.material_override = _material(hull_color.lightened(BELLY_LIGHTEN), 0.45)
	var mouth := BoxMesh.new()
	mouth.size = Vector3(width * 0.8, height * 0.72, 0.12)
	_add_mesh("IntakeMouth", mouth, _dark_material, Vector3(0.0, -fuselage_radius * 0.68, front - 0.01))


func _build_engines() -> void:
	if engines == 2:
		for side: float in [-1.0, 1.0]:
			_build_nacelle(side)
	else:
		var radius := fuselage_radius * _tail_taper()
		_add_nozzle("Nozzle", Vector3(0.0, 0.0, fuselage_length * 0.5 + NOZZLE_LENGTH - 0.05), radius * 0.96)


func _build_nacelle(side: float) -> void:
	var centre_x := side * engine_offset_x
	var profile: Array[Vector2] = [
		Vector2(-0.5, 0.97), Vector2(-0.44, 1.06), Vector2(-0.1, 1.1), Vector2(0.25, 1.04), Vector2(0.5, 0.88),
	]
	var sections: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	var belly := hull_color.lightened(BELLY_LIGHTEN)
	for station in profile:
		var z := engine_z + station.x * engine_length
		var ring := PackedVector3Array()
		var paint := PackedColorArray()
		for point in RING_POINTS:
			var angle := TAU * point / RING_POINTS
			var spot := _superellipse(angle, engine_radius * station.y, engine_radius * station.y)
			ring.append(Vector3(centre_x + spot.x, engine_y + spot.y, z))
			paint.append(hull_color.lerp(belly, smoothstep(0.05, -0.55, sin(angle))))
		sections.append(ring)
		colors.append(paint)
	# Передний срез — тёмное жерло воздухозаборника.
	var mesh := _skin(sections, colors, false, Color("#0d0f11"), Color("#1a1a1a"))
	_add_mesh("EngineLeft" if side < 0.0 else "EngineRight", mesh, _hull_material, Vector3.ZERO)
	_add_nozzle("NozzleLeft" if side < 0.0 else "NozzleRight",
			Vector3(centre_x, engine_y, engine_z + engine_length * 0.5 + NOZZLE_LENGTH - 0.1), engine_radius * 0.86)


## Сопло: короткий раструб, начало координат узла — центр заднего среза. Размер узла по X и Y
## равен диаметру среза: по нему AircraftEffects подбирает ширину пламени.
func _add_nozzle(node_name: String, at: Vector3, radius: float) -> void:
	var profile: Array[Vector2] = [Vector2(-NOZZLE_LENGTH, 1.0), Vector2(-0.12, 1.07), Vector2(0.0, 1.12)]
	var sections: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	for station in profile:
		var ring := PackedVector3Array()
		var paint := PackedColorArray()
		for point in RING_POINTS:
			var angle := TAU * point / RING_POINTS
			ring.append(Vector3(cos(angle) * radius * station.y, sin(angle) * radius * station.y, station.x))
			paint.append(Color("#3a3d41").lerp(Color("#6a6f75"), float(point % 2) * 0.35))
		sections.append(ring)
		colors.append(paint)
	var mesh := _skin(sections, colors, false, Color(0, 0, 0, 0), Color("#25190f"))
	_add_mesh(node_name, mesh, _vertex_material(0.55), at)


func _build_canopy() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 20
	sphere.rings = 10
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.27, 0.4, 0.82)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.85
	glass.roughness = 0.08
	var length := clampf(fuselage_length * 0.2, 2.2, 4.4)
	var instance := _add_mesh("Canopy", sphere, glass, Vector3(0.0, fuselage_radius * 0.72, canopy_z))
	instance.scale = Vector3(fuselage_radius * 0.95, fuselage_radius * 1.3, length)


# --- несущие поверхности ------------------------------------------------------------------

func _build_wings() -> void:
	var half := wing_span * 0.5
	var root_x := fuselage_radius * 0.5
	var span := half - root_x
	var root_front := wing_z - wing_root_chord * 0.5
	var mesh := _surface_mesh(span, wing_root_chord, wing_tip_chord, wing_sweep_deg, 0.075, 0.14)
	for side: float in [-1.0, 1.0]:
		_place_surface("Wing", mesh, side, Vector3(side * root_x, wing_y, root_front), side * wing_dihedral_deg)
	if lerx_length > 0.0:
		var lerx_span := fuselage_radius * 0.95
		var lerx_root := lerx_length + 0.8
		var lerx_sweep := rad_to_deg(atan(lerx_length * 0.85 / lerx_span))
		var lerx_mesh := _surface_mesh(lerx_span, lerx_root, 0.5, lerx_sweep, 0.05, 0.0)
		for side: float in [-1.0, 1.0]:
			_place_surface("Lerx", lerx_mesh, side, Vector3(side * fuselage_radius * 0.55, wing_y + 0.04, root_front - lerx_length), 0.0)


func _build_tail() -> void:
	var tail_root_x := fuselage_radius * 0.5
	var tail_half := tail_span * 0.5 - tail_root_x
	var plane_chord := clampf(tail_half * 0.6, 2.0, 4.0)
	var plane := _surface_mesh(tail_half, plane_chord, plane_chord * 0.45, 36.0, 0.06, 0.1)
	for side: float in [-1.0, 1.0]:
		_place_surface("Tailplane", plane, side, Vector3(side * tail_root_x, tail_y, tail_z - plane_chord * 0.43), side * -3.0)
	if twin_fins:
		var fin := _surface_mesh(fin_height, 3.0, 1.2, 38.0, 0.06, 0.2)
		var base_y := engine_y + engine_radius * 0.5
		for side: float in [-1.0, 1.0]:
			_place_surface("Fin", fin, side, Vector3(side * fin_offset_x, base_y, fin_z - 1.4), side * (90.0 - 11.0))
	else:
		var single := _surface_mesh(fin_height, 3.4, 1.4, 40.0, 0.07, 0.2)
		_place_surface("Fin", single, 1.0, Vector3(0.0, fuselage_radius * 0.55, fin_z - 1.5), 90.0)


## Правая половина поверхности в каноническом виде: корень в начале координат, размах по +X,
## хорда по +Z, толщина по Y. Левая получается зеркалом по X у экземпляра.
func _place_surface(node_name: String, mesh: ArrayMesh, side: float, at: Vector3, tilt_deg: float) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name + ("Left" if side < 0.0 else "Right")
	instance.mesh = mesh
	instance.material_override = _hull_material
	instance.transform = Transform3D(
		Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(tilt_deg)) * Basis.from_scale(Vector3(side, 1.0, 1.0)), at)
	add_child(instance)


## Поверхность с профилем-линзой, стреловидностью по передней кромке и сужением. Цвет:
## сверху окраска, снизу светлее, у законцовки цветная полоса (доля tip_share размаха).
func _surface_mesh(span: float, root_chord: float, tip_chord: float, sweep_deg: float, thickness: float,
		tip_share: float) -> ArrayMesh:
	var belly := hull_color.lightened(BELLY_LIGHTEN)
	var sections: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	# Сечения: корень, середина и резкая граница цветной полосы у законцовки.
	var stations: Array[float] = [0.0, 0.5, 1.0]
	if tip_share > 0.0:
		stations = [0.0, 0.5 * (1.0 - tip_share), 1.0 - tip_share - 0.01, 1.0 - tip_share, 1.0]
	for u in stations:
		var chord := lerpf(root_chord, tip_chord, u)
		var front := tan(deg_to_rad(sweep_deg)) * span * u
		var ring := PackedVector3Array()
		var paint := PackedColorArray()
		# Верхняя кромка по хорде вперёд-назад, затем нижняя обратно: замкнутый контур.
		var top: Array[Vector2] = []
		for sample in AIRFOIL_SAMPLES:
			var s := float(sample) / (AIRFOIL_SAMPLES - 1)
			top.append(Vector2(s, _airfoil(s) * thickness))
		var stripe := tip_share > 0.0 and u >= 1.0 - tip_share - 0.001
		for sample in top.size():
			ring.append(Vector3(span * u, top[sample].y * chord, front + top[sample].x * chord))
			paint.append(accent_color.darkened(0.15) if stripe else hull_color)
		for sample in range(top.size() - 2, 0, -1):
			ring.append(Vector3(span * u, -top[sample].y * chord * 0.9, front + top[sample].x * chord))
			paint.append(accent_color.darkened(0.15) if stripe else belly)
		sections.append(ring)
		colors.append(paint)
	return _skin(sections, colors, true, Color(0, 0, 0, 0), hull_color.darkened(0.2))


## Полутолщина профиля (доля хорды) на относительной хорде s: закруглённая передняя кромка,
## максимум около трети хорды, острая задняя.
func _airfoil(s: float) -> float:
	return sin(PI * pow(s, 0.65)) * 0.5


func _build_wing_lights() -> void:
	var half := wing_span * 0.5
	var root_x := fuselage_radius * 0.5
	var span := half - root_x
	var tip_front := wing_z - wing_root_chord * 0.5 + tan(deg_to_rad(wing_sweep_deg)) * span
	var tip_y := wing_y + sin(deg_to_rad(wing_dihedral_deg)) * span
	for side: float in [-1.0, 1.0]:
		var color: Color = Palette.DANGER if side < 0.0 else Palette.OK
		var light := BoxMesh.new()
		light.size = Vector3(0.22, 0.2, 0.5)
		_add_mesh("TipLeft" if side < 0.0 else "TipRight", light, _material(color, 0.3, true),
				Vector3(side * (half + 0.02), tip_y, tip_front + wing_tip_chord * 0.5))


# --- геометрические помощники --------------------------------------------------------------

## Точка скруглённого прямоугольника (супер-эллипса) под углом angle.
func _superellipse(angle: float, radius_x: float, radius_y: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	var power := 2.0 / SUPER_EXPONENT
	return Vector2(signf(c) * pow(absf(c), power) * radius_x, signf(s) * pow(absf(s), power) * radius_y)


## Обшивка по замкнутым контурам одного размера: соседние контуры соединяются полосой
## четырёхугольников. Крышки на концах — веером с отдельной группой сглаживания, чтобы
## нормали боковой поверхности не смешивались с торцом. Цвет торца 0-альфа — без крышки.
func _skin(sections: Array[PackedVector3Array], colors: Array[PackedColorArray], flip: bool,
		start_cap: Color, end_cap: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := sections[0].size()
	tool.set_smooth_group(0)
	for section in sections.size():
		for point in points:
			tool.set_color(colors[section][point])
			tool.add_vertex(sections[section][point])
	for section in sections.size() - 1:
		for point in points:
			var next := (point + 1) % points
			var a := section * points + point
			var b := section * points + next
			var c := (section + 1) * points + point
			var d := (section + 1) * points + next
			if flip:
				_add_triangle(tool, a, c, b)
				_add_triangle(tool, b, c, d)
			else:
				_add_triangle(tool, a, b, c)
				_add_triangle(tool, b, d, c)
	var base := sections.size() * points
	if start_cap.a > 0.0:
		base = _add_cap(tool, sections[0], start_cap, base, not flip)
	if end_cap.a > 0.0:
		base = _add_cap(tool, sections[sections.size() - 1], end_cap, base, flip)
	tool.generate_normals()
	return tool.commit()


func _add_triangle(tool: SurfaceTool, a: int, b: int, c: int) -> void:
	tool.add_index(a)
	tool.add_index(b)
	tool.add_index(c)


## Крышка-веер; возвращает следующий свободный индекс вершины.
func _add_cap(tool: SurfaceTool, ring: PackedVector3Array, color: Color, base: int, reverse: bool) -> int:
	tool.set_smooth_group(base + 1)
	var centre := Vector3.ZERO
	for point in ring:
		centre += point
	centre /= ring.size()
	for point in ring:
		tool.set_color(color)
		tool.add_vertex(point)
	tool.set_color(color)
	tool.add_vertex(centre)
	var centre_index := base + ring.size()
	for point in ring.size():
		var next := (point + 1) % ring.size()
		if reverse:
			_add_triangle(tool, base + point, centre_index, base + next)
		else:
			_add_triangle(tool, base + point, base + next, centre_index)
	return base + ring.size() + 1


func _vertex_material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.roughness = roughness
	material.metallic = 0.25
	return material


func _material(color: Color, roughness: float, glow: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.35
	if glow:
		material.emission_enabled = true
		material.emission = color
	return material


func _add_mesh(node_name: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	add_child(instance)
	return instance
