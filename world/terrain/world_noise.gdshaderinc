// Шум раскраски местности. Копия WorldNoise (world_noise.gd): числа и порядок вычислений
// должны совпадать, иначе деревья разойдутся с нарисованным лесом.

const float FOREST_SCALE = 2600.0;
const float FOREST_THRESHOLD = 0.56;
const float FOREST_MAX_HEIGHT = 750.0;
const float FOREST_MIN_NORMAL_Y = 0.8;
const float LAKE_SCALE = 5000.0;
const float LAKE_THRESHOLD = 0.6;
const float RIVER_SCALE = 9000.0;
const float RIVER_WIDTH = 0.006;
const float WATER_MAX_HEIGHT = 1.0;

float hash_cell(int ix, int iy) {
	uint h = uint(ix + 65536) * 374761393u + uint(iy + 65536) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 16777215u) / 16777216.0;
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	int ix = int(i.x);
	int iy = int(i.y);
	float a = hash_cell(ix, iy);
	float b = hash_cell(ix + 1, iy);
	float c = hash_cell(ix, iy + 1);
	float d = hash_cell(ix + 1, iy + 1);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float total = 0.0;
	float amplitude = 0.5;
	float norm = 0.0;
	vec2 q = p;
	for (int i = 0; i < octaves; i++) {
		total += value_noise(q) * amplitude;
		norm += amplitude;
		amplitude *= 0.5;
		q = q * 2.0 + vec2(31.7, 11.3);
	}
	return total / norm;
}

float forest_value(vec2 p) {
	return fbm(p / FOREST_SCALE, 4);
}

float lake_value(vec2 p) {
	return fbm(p / LAKE_SCALE + vec2(50.0, 50.0), 3);
}

float river_value(vec2 p) {
	return fbm(p / RIVER_SCALE + vec2(120.0, 120.0), 3);
}
