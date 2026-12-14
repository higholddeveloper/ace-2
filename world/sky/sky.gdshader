shader_type sky;
// Небо: градиент от горизонта к зениту, солнце с ореолом и высокий слой облаков на высоте
// cloud_height. Облака считаются от положения камеры (POSITION), поэтому в полёте плывут
// назад, как настоящие. В карту отражений (AT_CUBEMAP_PASS) облака не попадают: она тогда
// не пересчитывается каждый кадр.

#include "res://world/terrain/world_noise.gdshaderinc"

uniform vec3 zenith_color : source_color = vec3(0.17, 0.37, 0.62);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.8, 0.88);
uniform vec3 ground_color : source_color = vec3(0.36, 0.42, 0.4);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 cloud_color : source_color = vec3(0.97, 0.98, 1.0);
uniform vec3 cloud_shadow_color : source_color = vec3(0.7, 0.75, 0.82);
uniform float cloud_height = 7500.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_scale = 9000.0;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;
	vec3 color;
	if (up >= 0.0) {
		color = mix(horizon_color, zenith_color, pow(clamp(up, 0.0, 1.0), 0.5));
	} else {
		color = mix(horizon_color, ground_color, clamp(-up * 5.0, 0.0, 1.0));
	}

	if (LIGHT0_ENABLED) {
		float sun = dot(dir, LIGHT0_DIRECTION);
		float disc = smoothstep(0.99985, 0.9999, sun);
		float glow = pow(max(sun, 0.0), 300.0) * 0.6 + pow(max(sun, 0.0), 12.0) * 0.12;
		color += sun_color * (disc * 6.0 + glow) * LIGHT0_ENERGY;
	}

	if (!AT_CUBEMAP_PASS && up > 0.01) {
		float distance_to_layer = max(cloud_height - POSITION.y, 600.0) / up;
		vec2 at = POSITION.xz + dir.xz * distance_to_layer;
		float shape = fbm(at / cloud_scale + vec2(3.0, 5.0), 5);
		float density = smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + 0.18, shape);
		float thickness = smoothstep(1.0 - cloud_coverage + 0.05, 1.0 - cloud_coverage + 0.3, shape);
		vec3 cloud = mix(cloud_color, cloud_shadow_color, thickness * 0.6);
		// У горизонта облака сливаются с дымкой.
		float fade = smoothstep(0.01, 0.12, up);
		// Выше слоя облаков над головой их нет.
		fade *= 1.0 - smoothstep(cloud_height - 1500.0, cloud_height - 200.0, POSITION.y);
		color = mix(color, cloud, density * fade * 0.9);
	}
	COLOR = color;
}
