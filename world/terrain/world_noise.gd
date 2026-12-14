class_name WorldNoise
extends RefCounted
## Шум для раскраски местности: где лес, где озёра и реки. Тот же расчёт повторён в шейдере
## (`world_noise.gdshaderinc`), поэтому деревья стоят ровно там, где шейдер рисует лес.
## Хеш целочисленный: синус на видеокарте и в процессоре считается по-разному, а целые — одинаково.

const MASK_32 := 0xFFFFFFFF
## Сдвиг клеток в положительные числа: так шейдеру не нужно переводить отрицательные int в uint.
const CELL_OFFSET := 65536

const FOREST_SCALE := 2600.0  ## м на клетку шума леса
const FOREST_THRESHOLD := 0.56
const FOREST_MAX_HEIGHT := 750.0
const FOREST_MIN_NORMAL_Y := 0.8
const LAKE_SCALE := 5000.0
const LAKE_THRESHOLD := 0.6
const RIVER_SCALE := 9000.0
const RIVER_WIDTH := 0.006
## Вода только на равнине: там рельеф ровно на нуле.
const WATER_MAX_HEIGHT := 1.0


## Псевдослучайное число 0..1 для клетки (ix, iy).
static func hash_cell(ix: int, iy: int) -> float:
	var h := ((ix + CELL_OFFSET) * 374761393 + (iy + CELL_OFFSET) * 668265263) & MASK_32
	h = ((h ^ (h >> 13)) * 1274126177) & MASK_32
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Плавный шум значений 0..1.
static func value_noise(p: Vector2) -> float:
	var ix := floori(p.x)
	var iy := floori(p.y)
	var fx := p.x - ix
	var fy := p.y - iy
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var a := hash_cell(ix, iy)
	var b := hash_cell(ix + 1, iy)
	var c := hash_cell(ix, iy + 1)
	var d := hash_cell(ix + 1, iy + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


## Сумма октав, 0..1.
static func fbm(p: Vector2, octaves: int) -> float:
	var total := 0.0
	var amplitude := 0.5
	var norm := 0.0
	var q := p
	for _i in octaves:
		total += value_noise(q) * amplitude
		norm += amplitude
		amplitude *= 0.5
		q = q * 2.0 + Vector2(31.7, 11.3)
	return total / norm


static func forest_value(x: float, z: float) -> float:
	return fbm(Vector2(x, z) / FOREST_SCALE, 4)


static func lake_value(x: float, z: float) -> float:
	return fbm(Vector2(x, z) / LAKE_SCALE + Vector2(50.0, 50.0), 3)


static func river_value(x: float, z: float) -> float:
	return fbm(Vector2(x, z) / RIVER_SCALE + Vector2(120.0, 120.0), 3)


## Вода в точке: озеро или река на равнине.
static func is_water(x: float, z: float, height: float) -> bool:
	if height > WATER_MAX_HEIGHT:
		return false
	return lake_value(x, z) > LAKE_THRESHOLD or absf(river_value(x, z) - 0.5) < RIVER_WIDTH


## Лес в точке: высота, крутизна (y нормали) и не вода.
static func is_forest(x: float, z: float, height: float, normal_y: float) -> bool:
	if height > FOREST_MAX_HEIGHT or normal_y < FOREST_MIN_NORMAL_Y:
		return false
	if forest_value(x, z) <= FOREST_THRESHOLD:
		return false
	return not is_water(x, z, height)
