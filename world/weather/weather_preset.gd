class_name WeatherPreset
extends RefCounted
## Погода и время суток одним набором чисел: цвета неба, солнце, туман, облака, дождь и молнии.
## Наборы собираются в коде (all()), по id их выбирает задание (MissionDefinition.weather).
## «Ясно» — прежнее небо игры, остальные отличаются от него.

const CLEAR := &"clear"

var id: StringName = CLEAR
var title: String = "Ясно"

# Солнце: наклон (градусы ниже горизонта — минус), поворот, цвет и яркость.
var sun_pitch_deg: float = -42.0
var sun_yaw_deg: float = -35.0
var sun_color := Color("#fff3df")
var sun_energy: float = 1.25

# Небо.
var zenith := Color(0.17, 0.37, 0.62)
var horizon := Color(0.68, 0.8, 0.88)
var ground := Color(0.36, 0.42, 0.4)
## Высокий слой облаков в шейдере неба: доля неба под облаками и цвета.
var high_coverage: float = 0.42
var high_light := Color(0.97, 0.98, 1.0)
var high_shadow := Color(0.7, 0.75, 0.82)

# Кучевые облака: во сколько раз больше или меньше скоплений, цвета и плотность.
var cumulus: float = 1.0
var puff_light := Color(1.0, 1.0, 1.0)
var puff_shadow := Color(0.68, 0.72, 0.8)
var puff_opacity: float = 0.8

# Туман: чем гуще, тем ближе горизонт видимости. Плотность — показатель экспоненты, 1/м.
var fog_color := Color("#b3cbd8")
var fog_density: float = 0.000022
var fog_aerial: float = 0.5
var fog_sky_affect: float = 0.25

var ambient_energy: float = 1.0

# Свет и тени.
## Плотность теней от солнца (1 — чёрные, 0 — нет): при сплошной облачности тени мягкие и бледные.
var shadow_opacity: float = 1.0
## Насколько темнеет земля под кучевыми облаками (0 — не темнеет).
var cloud_shadow: float = 0.5
## Свечение ярких мест (солнце, пламя, огни) в окружении: 0 — выключено.
var glow: float = 0.18
## Яркость ходовых огней и маячков самолётов: на закате и в пасмурную погоду ярче, днём едва заметны.
var nav_light: float = 1.0


## Дальность, на которой от дали остаётся треть цвета (грубая «видимость»), м.
func visibility() -> float:
	return 1.1 / fog_density if fog_density > 0.0 else INF


static var _cache: Dictionary[StringName, WeatherPreset] = {}


static func all() -> Dictionary[StringName, WeatherPreset]:
	if _cache.is_empty():
		for preset: WeatherPreset in [_clear(), _haze(), _overcast(), _dusk()]:
			_cache[preset.id] = preset
	return _cache


static func ids() -> Array[StringName]:
	return all().keys()


static func has(preset_id: StringName) -> bool:
	return all().has(preset_id)


## Набор по id; неизвестный id — ясная погода.
static func get_preset(preset_id: StringName) -> WeatherPreset:
	return all().get(preset_id, all()[CLEAR])


static func _clear() -> WeatherPreset:
	return WeatherPreset.new()


## Жаркая дымка: даль серая, горизонт сливается с небом, видимость около 9 км.
static func _haze() -> WeatherPreset:
	var p := WeatherPreset.new()
	p.id = &"haze"
	p.title = "Дымка"
	p.sun_pitch_deg = -50.0
	p.sun_color = Color("#fff0d0")
	p.sun_energy = 1.1
	p.zenith = Color(0.3, 0.45, 0.62)
	p.horizon = Color(0.8, 0.8, 0.76)
	p.ground = Color(0.45, 0.47, 0.44)
	p.high_coverage = 0.3
	p.cumulus = 0.6
	p.fog_color = Color("#c9cbc2")
	p.fog_density = 0.00012
	p.fog_aerial = 0.7
	p.fog_sky_affect = 0.7
	p.shadow_opacity = 0.8
	p.cloud_shadow = 0.3
	p.glow = 0.3
	p.nav_light = 1.3
	return p


## Сплошная облачность: мало солнца, мягкие тени, серое небо.
static func _overcast() -> WeatherPreset:
	var p := WeatherPreset.new()
	p.id = &"overcast"
	p.title = "Облачно"
	p.sun_color = Color("#e8ecf0")
	p.sun_energy = 0.55
	p.zenith = Color(0.38, 0.43, 0.5)
	p.horizon = Color(0.62, 0.66, 0.7)
	p.ground = Color(0.3, 0.33, 0.34)
	p.high_coverage = 0.95
	p.high_light = Color(0.8, 0.82, 0.85)
	p.high_shadow = Color(0.5, 0.53, 0.58)
	p.cumulus = 1.5
	p.puff_light = Color(0.8, 0.82, 0.85)
	p.puff_shadow = Color(0.5, 0.53, 0.6)
	p.puff_opacity = 0.88
	p.fog_color = Color("#a5aeb5")
	p.fog_density = 0.00008
	p.fog_aerial = 0.6
	p.fog_sky_affect = 0.5
	p.shadow_opacity = 0.35
	p.cloud_shadow = 0.15
	p.glow = 0.12
	p.nav_light = 1.8
	return p


## Закат: низкое оранжевое солнце, длинные тени, тёплый туман.
static func _dusk() -> WeatherPreset:
	var p := WeatherPreset.new()
	p.id = &"dusk"
	p.title = "Закат"
	p.sun_pitch_deg = -7.0
	p.sun_yaw_deg = -35.0
	p.sun_color = Color("#ffb070")
	p.sun_energy = 1.0
	p.zenith = Color(0.1, 0.18, 0.38)
	p.horizon = Color(0.95, 0.55, 0.35)
	p.ground = Color(0.22, 0.18, 0.2)
	p.high_coverage = 0.5
	p.high_light = Color(1.0, 0.72, 0.55)
	p.high_shadow = Color(0.45, 0.35, 0.45)
	p.cumulus = 0.8
	p.puff_light = Color(1.0, 0.78, 0.62)
	p.puff_shadow = Color(0.5, 0.38, 0.5)
	p.fog_color = Color("#d89a78")
	p.fog_density = 0.00005
	p.fog_aerial = 0.6
	p.fog_sky_affect = 0.4
	p.ambient_energy = 0.85
	p.shadow_opacity = 1.0
	p.cloud_shadow = 0.6
	p.glow = 0.4
	p.nav_light = 2.2
	return p
