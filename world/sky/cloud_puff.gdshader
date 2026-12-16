shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Клуб облака: квадрат, всегда повёрнутый к камере, с мягким краем из шума. Освещение условное:
// верх светлее, низ в тени (shade). Вблизи клуб тает, чтобы пролёт сквозь облако
// не упирался в плоскую стену.

#include "res://world/terrain/world_noise.gdshaderinc"

uniform vec3 light_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.68, 0.72, 0.8);
uniform float near_fade = 350.0;
uniform float opacity = 0.8;

varying float camera_distance;
varying vec2 seed;
// Оттенок клуба (0 — светлый, 1 — серый) приходит из пользовательских данных экземпляра MultiMesh.
varying float shade;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = center + (right * VERTEX.x + up * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	camera_distance = length(CAMERA_POSITION_WORLD - center);
	seed = center.xz / 97.0;
	shade = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float radius = length(uv);
	float edge = fbm(uv * 2.6 + seed, 4);
	float alpha = 1.0 - smoothstep(0.2 + edge * 0.45, 1.0, radius);
	alpha *= smoothstep(0.25, 0.55, edge + (1.0 - radius) * 0.5);
	float light = clamp(0.55 - uv.y * 0.45 + (edge - 0.5) * 0.4, 0.0, 1.0);
	vec3 color = mix(shadow_color, light_color, mix(light, light * 0.55, shade));
	alpha *= opacity * smoothstep(near_fade * 0.3, near_fade, camera_distance);
	ALBEDO = color;
	ALPHA = alpha;
}
