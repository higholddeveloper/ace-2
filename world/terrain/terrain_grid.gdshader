shader_type spatial;
// Раскраска местности целиком в шейдере, без текстур: поля, луга, лес, скалы, снег, озёра и реки,
// бетонные площадки и полоса аэродрома. Где лес и вода — считает тот же шум, что и WorldNoise,
// поэтому деревья (Forest) стоят на нарисованном лесу. Полоса и площадки нарисованы прямо на
// рельефе: отдельная плоскость над землёй мерцала бы издалека.

#include "res://world/terrain/world_noise.gdshaderinc"

const int MAX_PADS = 8;
const int MAX_CLEARINGS = 16;

// Полоса: центр (x, z), половина ширины, половина длины; идёт вдоль оси Z.
uniform vec4 runway = vec4(0.0, 0.0, 30.0, 1600.0);
uniform bool runway_enabled = false;
// Бетонные площадки: центр (x, z), половины размеров по X и Z.
uniform vec4 pads[MAX_PADS];
uniform int pad_count = 0;
// Поляны без леса и воды: центр (x, z), радиус. Край неровный, чтобы не было видно круга.
uniform vec4 clearings[MAX_CLEARINGS];
uniform int clearing_count = 0;
// Трава вокруг аэродрома, без полей: центр (x, z), половины размеров по X и Z.
uniform vec4 grass_area = vec4(0.0);
uniform bool grass_enabled = false;
// Километровая сетка прежнего рельефа; по умолчанию выключена, поля и лес сами показывают скорость.
uniform vec3 grid_color : source_color = vec3(0.17, 0.77, 0.71);
uniform float grid_step = 1000.0;
uniform float grid_strength = 0.0;

// Тени облаков и самолётов на земле. Солнечные тени Godot считает только рядом с камерой, а с
// высоты земля иначе выглядела бы вечно залитой светом. Карта облаков (R8, 1 — плотное облако)
// покрывает квадрат ±cloud_map_half_extent; sun_slant — сдвиг по земле на метр высоты в
// сторону солнца: тень ложится дальше от солнца, чем облако.
uniform sampler2D cloud_map : filter_linear, repeat_disable, hint_default_black;
uniform float cloud_map_half_extent = 65000.0;
uniform float cloud_height = 3100.0;
uniform float cloud_shadow_strength = 0.0;
uniform vec2 sun_slant = vec2(0.0);
// Самолёты: x, y, z центра и радиус тени (половина размаха); пустой — радиус 0. Четыре ближайших.
uniform vec4 shadow_caster_0 = vec4(0.0);
uniform vec4 shadow_caster_1 = vec4(0.0);
uniform vec4 shadow_caster_2 = vec4(0.0);
uniform vec4 shadow_caster_3 = vec4(0.0);
uniform float aircraft_shadow_strength = 1.0;

varying vec3 world_position;
varying vec3 world_normal;

// Цвета записаны в sRGB, шейдер работает в линейном пространстве.
vec3 srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float clearing_factor(vec2 p) {
	float result = 0.0;
	for (int i = 0; i < MAX_CLEARINGS; i++) {
		if (i >= clearing_count) {
			break;
		}
		vec4 c = clearings[i];
		float wobble = (value_noise(p / (c.z * 0.35) + vec2(float(i) * 7.0, 3.0)) - 0.5) * 0.5 * c.z;
		result = max(result, 1.0 - smoothstep(c.z * 0.85, c.z, length(p - c.xy) + wobble));
	}
	return result;
}

vec3 field_color(vec2 p, float aa) {
	// Поля — повёрнутая сетка участков с изогнутыми межами.
	float angle = 0.4;
	vec2 fp = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	vec2 warp = vec2(value_noise(p / 1800.0), value_noise(p / 1800.0 + vec2(7.0, 3.0))) - 0.5;
	fp += warp * 260.0;
	vec2 size = vec2(620.0, 380.0);
	vec2 q = fp / size;
	vec2 cell = floor(q);
	vec2 f = q - cell;
	float pick = hash_cell(int(cell.x) + 1000, int(cell.y) + 1000);
	vec3 crop;
	if (pick < 0.18) {
		crop = vec3(0.478, 0.549, 0.271);
	} else if (pick < 0.34) {
		crop = vec3(0.647, 0.604, 0.345);
	} else if (pick < 0.48) {
		crop = vec3(0.549, 0.478, 0.31);
	} else if (pick < 0.62) {
		crop = vec3(0.369, 0.431, 0.227);
	} else if (pick < 0.76) {
		crop = vec3(0.427, 0.361, 0.267);
	} else if (pick < 0.9) {
		crop = vec3(0.576, 0.639, 0.353);
	} else {
		crop = vec3(0.4, 0.5, 0.26);
	}
	crop = srgb(crop);
	// Борозды видны только вблизи.
	float rows = 0.5 + 0.5 * sin(fp.y / 6.0 * 6.2832 + pick * 40.0);
	crop *= 1.0 - 0.09 * rows * clamp(1.0 - aa / 2.0, 0.0, 1.0);
	// Межи: тёмная полоса вдоль краёв участка.
	vec2 edge = min(f, 1.0 - f) * size;
	float distance_to_edge = min(edge.x, edge.y);
	float hedge = (1.0 - smoothstep(3.0, 3.0 + aa * 1.5, distance_to_edge)) * clamp(10.0 / max(aa, 0.001), 0.0, 1.0);
	return mix(crop, srgb(vec3(0.2, 0.29, 0.16)), hedge * 0.8);
}

vec3 runway_color(vec2 l, float aa) {
	float hw = runway.z;
	float hl = runway.w;
	vec3 asphalt = srgb(vec3(0.23, 0.24, 0.25)) * (0.9 + 0.2 * value_noise(l / 7.0));
	// Тёмные следы колёс в зоне касания.
	float touch = smoothstep(hl - 200.0, hl - 500.0, abs(l.y)) * smoothstep(hl - 900.0, hl - 600.0, abs(l.y));
	asphalt *= 1.0 - 0.25 * touch * (1.0 - smoothstep(4.0, 12.0, abs(l.x)));
	float marking = 0.0;
	marking = max(marking, step(hw - 1.5, abs(l.x)) * step(abs(l.x), hw - 0.5));
	marking = max(marking, step(abs(l.x), 0.6) * step(fract(l.y / 50.0), 0.6) * step(abs(l.y), hl - 60.0));
	float threshold = step(hl - 45.0, abs(l.y)) * step(abs(l.y), hl - 8.0) * step(abs(l.x), hw - 4.0);
	marking = max(marking, threshold * step(fract((l.x + hw) / 3.6), 0.55));
	float zone = step(hl - 430.0, abs(l.y)) * step(abs(l.y), hl - 370.0);
	marking = max(marking, zone * step(5.0, abs(l.x)) * step(abs(l.x), 14.0));
	marking *= clamp(1.6 - aa / 1.5, 0.0, 1.0);
	return mix(asphalt, srgb(vec3(0.86, 0.86, 0.82)), marking);
}

// Тень одного самолёта на земле в точке p высоты h: чем выше самолёт, тем она шире и бледнее.
// Размытие взято вдвое меньше настоящего (диск солнца 0,0093 рад): с километровой высоты
// настоящая тень истребителя почти не видна, а ориентир высоты нужен. Обычная тень солнца достаёт на 1500 м от камеры, то есть до высоты
// самолёта около километра: ниже её рисует она, а эта тень проявляется выше 650 м.
float caster_shadow(vec4 caster, vec2 p, float h) {
	float height_above = caster.y - h;
	if (caster.w <= 0.0 || height_above <= 650.0) {
		return 0.0;
	}
	vec2 at_altitude = p + sun_slant * height_above;
	float blur = height_above * 0.004 + 1.0;
	float inside = 1.0 - smoothstep(caster.w - blur, caster.w + blur, length(at_altitude - caster.xz));
	return inside * caster.w / (caster.w + 0.5 * blur) * smoothstep(650.0, 1000.0, height_above);
}

void fragment() {
	vec2 p = world_position.xz;
	float h = world_position.y;
	vec3 n = normalize(world_normal);
	float aa = max(length(fwidth(p)), 0.001);  // метров на пиксель
	float clear = clearing_factor(p);

	// Луга с пятнами двух оттенков.
	float meadow_noise = value_noise(p / 700.0) * 0.6 + value_noise(p / 90.0) * 0.4;
	vec3 color = mix(srgb(vec3(0.33, 0.43, 0.22)), srgb(vec3(0.42, 0.5, 0.25)), meadow_noise);

	// Поля на пологой равнине.
	float field_weight = (1.0 - smoothstep(200.0, 320.0, h)) * smoothstep(0.9, 0.96, n.y);
	field_weight *= step(0.35, value_noise(p / 9000.0 + vec2(3.0, 9.0)));
	if (grass_enabled) {
		vec2 g = abs(p - grass_area.xy) - grass_area.zw;
		field_weight *= smoothstep(0.0, 60.0, max(g.x, g.y));
	}
	if (field_weight > 0.0) {
		color = mix(color, field_color(p, aa), field_weight);
	}

	// Скалы на склонах и выше 450 м, снег на вершинах.
	float rock = max(1.0 - smoothstep(0.72, 0.9, n.y), smoothstep(450.0, 900.0, h) * 0.75);
	vec3 rock_color = mix(srgb(vec3(0.42, 0.42, 0.39)), srgb(vec3(0.5, 0.49, 0.45)), value_noise(p / 120.0));
	color = mix(color, rock_color, rock);
	float snow_line = h + (value_noise(p / 400.0) - 0.5) * 220.0;
	float snow = smoothstep(900.0, 1040.0, snow_line) * smoothstep(0.55, 0.75, n.y);
	color = mix(color, srgb(vec3(0.9, 0.92, 0.94)), snow);

	// Лес: тот же порог, что у WorldNoise.is_forest.
	float forest_v = forest_value(p);
	float forest_edge = max(fwidth(forest_v), 0.002);
	float forest = smoothstep(FOREST_THRESHOLD - forest_edge, FOREST_THRESHOLD + forest_edge, forest_v);
	forest *= step(h, FOREST_MAX_HEIGHT) * step(FOREST_MIN_NORMAL_Y, n.y) * (1.0 - clear);
	vec3 forest_color = mix(srgb(vec3(0.17, 0.27, 0.14)), srgb(vec3(0.24, 0.34, 0.17)), value_noise(p / 45.0));

	// Вода: озёра и реки на равнине.
	float water = 0.0;
	float shore = 0.0;
	if (h < WATER_MAX_HEIGHT && clear < 0.5) {
		float lake = lake_value(p);
		float lake_edge = max(fwidth(lake), 0.0005);
		float river = abs(river_value(p) - 0.5);
		float river_edge = max(fwidth(river), 0.0002);
		water = max(smoothstep(LAKE_THRESHOLD - lake_edge, LAKE_THRESHOLD + lake_edge, lake),
				1.0 - smoothstep(RIVER_WIDTH - river_edge, RIVER_WIDTH + river_edge, river));
		shore = smoothstep(LAKE_THRESHOLD - 0.012, LAKE_THRESHOLD - 0.003, lake) * (1.0 - water);
	}
	forest *= 1.0 - water;
	color = mix(color, srgb(vec3(0.69, 0.63, 0.46)), shore);
	color = mix(color, forest_color, forest);

	// Бетонные площадки и полоса.
	float concrete = 0.0;
	for (int i = 0; i < MAX_PADS; i++) {
		if (i >= pad_count) {
			break;
		}
		vec2 d = abs(p - pads[i].xy) - pads[i].zw;
		concrete = max(concrete, 1.0 - smoothstep(-aa, aa, max(d.x, d.y)));
	}
	vec2 joints = abs(fract(p / 25.0) - 0.5) * 25.0;
	float joint = (1.0 - smoothstep(0.2, 0.2 + aa, min(joints.x, joints.y))) * clamp(1.0 - aa / 2.0, 0.0, 1.0);
	vec3 concrete_color = srgb(vec3(0.5, 0.51, 0.5)) * (0.92 + 0.12 * value_noise(p / 11.0)) * (1.0 - 0.25 * joint);
	color = mix(color, concrete_color, concrete);
	if (runway_enabled) {
		vec2 l = p - runway.xy;
		vec2 d = abs(l) - runway.zw;
		float on_runway = 1.0 - smoothstep(-aa, aa, max(d.x, d.y));
		if (on_runway > 0.0) {
			color = mix(color, runway_color(l, aa), on_runway);
		}
	}

	float cell_lines = 0.0;
	if (grid_strength > 0.0) {
		vec2 cell = p / grid_step;
		vec2 distance_to_line = abs(fract(cell - 0.5) - 0.5) / max(fwidth(cell), vec2(0.00001));
		cell_lines = 1.0 - clamp(min(distance_to_line.x, distance_to_line.y), 0.0, 1.0);
	}

	// Вода блестит: низкая шероховатость и мелкая рябь в нормали.
	vec3 water_color = mix(srgb(vec3(0.12, 0.25, 0.3)), srgb(vec3(0.17, 0.33, 0.36)), value_noise(p / 300.0));
	color = mix(color, water_color, water);
	color = mix(color, grid_color, cell_lines * grid_strength);

	// Тень облаков: карта берётся в точке, где луч к солнцу пересекает высоту облаков.
	if (cloud_shadow_strength > 0.0) {
		vec2 cloud_at = p + sun_slant * max(cloud_height - h, 0.0);
		float cover = texture(cloud_map, cloud_at / (2.0 * cloud_map_half_extent) + 0.5).r;
		color *= 1.0 - cloud_shadow_strength * smoothstep(0.1, 0.6, cover);
	}
	float aircraft_shadow = max(max(caster_shadow(shadow_caster_0, p, h), caster_shadow(shadow_caster_1, p, h)),
			max(caster_shadow(shadow_caster_2, p, h), caster_shadow(shadow_caster_3, p, h)));
	color *= 1.0 - 0.55 * aircraft_shadow * aircraft_shadow_strength;
	ALBEDO = color;
	ROUGHNESS = mix(0.95, 0.08, water);
	SPECULAR = mix(0.25, 0.6, water);
	if (water > 0.0) {
		float ripple = clamp(1.0 - aa / 6.0, 0.0, 1.0);
		float wx = sin(p.x / 13.0 + TIME * 0.9 + 2.0 * sin(p.y / 31.0)) + 0.6 * sin(p.y / 7.0 - TIME * 1.3);
		float wz = sin(p.y / 11.0 + TIME * 0.7 + 2.0 * sin(p.x / 27.0)) + 0.6 * sin(p.x / 9.0 + TIME * 1.1);
		vec3 wave_normal = normalize(vec3(wx * 0.035 * ripple, 1.0, wz * 0.035 * ripple));
		vec3 surface_normal = normalize(mix(n, wave_normal, water));
		NORMAL = normalize((VIEW_MATRIX * vec4(surface_normal, 0.0)).xyz);
	}
}
