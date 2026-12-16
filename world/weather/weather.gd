class_name Weather
extends Node3D
## Погода в полётной сцене: применяет WeatherPreset к небу, солнцу, туману, свечению и теням.
## Кучевые облака (CloudField) берут числа из того же набора при постройке мира.

const MAX_SLANT := 6.0  ## тень не уезжает дальше шести метров на метр высоты (солнце ниже десяти градусов)

var preset: WeatherPreset = WeatherPreset.get_preset(WeatherPreset.CLEAR)
var environment: Environment
var sky_material: ShaderMaterial
var sun: DirectionalLight3D
## Местность: получает тени облаков и самолётов (шейдер terrain_grid).
var terrain: TestTerrain


func _ready() -> void:
	apply()


## Выставляет небо, солнце, туман, свечение и тени по набору.
func apply() -> void:
	if sky_material != null:
		sky_material.set_shader_parameter(&"zenith_color", preset.zenith)
		sky_material.set_shader_parameter(&"horizon_color", preset.horizon)
		sky_material.set_shader_parameter(&"ground_color", preset.ground)
		sky_material.set_shader_parameter(&"sun_color", preset.sun_color)
		sky_material.set_shader_parameter(&"cloud_coverage", preset.high_coverage)
		sky_material.set_shader_parameter(&"cloud_color", preset.high_light)
		sky_material.set_shader_parameter(&"cloud_shadow_color", preset.high_shadow)
	if environment != null:
		environment.fog_light_color = preset.fog_color
		environment.fog_density = preset.fog_density
		environment.fog_aerial_perspective = preset.fog_aerial
		environment.fog_sky_affect = preset.fog_sky_affect
		environment.ambient_light_energy = preset.ambient_energy
		environment.background_energy_multiplier = 1.0
		environment.glow_enabled = preset.glow > 0.0 and GraphicsQuality.value("glow")
		environment.glow_intensity = preset.glow
	if sun != null:
		sun.rotation_degrees = Vector3(preset.sun_pitch_deg, preset.sun_yaw_deg, 0.0)
		sun.light_color = preset.sun_color
		sun.light_energy = preset.sun_energy
		sun.shadow_opacity = preset.shadow_opacity
	AircraftLights.intensity = preset.nav_light
	if terrain != null:
		terrain.set_shader_value(&"sun_slant", sun_slant())
		terrain.set_shader_value(&"cloud_shadow_strength", preset.cloud_shadow)
		terrain.set_shader_value(&"aircraft_shadow_strength", preset.shadow_opacity)


## Сдвиг по земле на каждый метр высоты в сторону солнца: так тень облака или самолёта
## ложится не точно под ним, а дальше от солнца. Не больше MAX_SLANT (при очень низком солнце).
func sun_slant() -> Vector2:
	var to_sun := -Vector3(0.0, 0.0, -1.0).rotated(Vector3.RIGHT, deg_to_rad(preset.sun_pitch_deg)) \
			.rotated(Vector3.UP, deg_to_rad(preset.sun_yaw_deg))
	if to_sun.y <= 0.05:
		return Vector2.ZERO
	var slant := Vector2(to_sun.x, to_sun.z) / to_sun.y
	return slant.limit_length(MAX_SLANT)


## Подключает карту теней облаков к местности.
func bind_clouds(clouds: CloudField) -> void:
	if terrain == null or clouds == null or clouds.shadow_map == null:
		return
	terrain.set_shader_value(&"cloud_map", clouds.shadow_map)
	terrain.set_shader_value(&"cloud_map_half_extent", CloudField.SHADOW_MAP_HALF_SIZE)
	terrain.set_shader_value(&"cloud_height", CloudField.SHADOW_HEIGHT)
