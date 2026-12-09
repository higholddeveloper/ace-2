shader_type spatial;
// Рельеф с цветом по высоте (из вершин) и тонкой сеткой через каждый километр:
// без неё над ровной местностью не видно скорости.

uniform vec3 grid_color : source_color = vec3(0.17, 0.77, 0.71);
uniform float grid_step = 1000.0;
uniform float grid_strength = 0.12;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = world_position.xz / grid_step;
	vec2 distance_to_line = abs(fract(cell - 0.5) - 0.5) / max(fwidth(cell), vec2(0.00001));
	float line = 1.0 - clamp(min(distance_to_line.x, distance_to_line.y), 0.0, 1.0);
	// Цвета вершин заданы в sRGB, а шейдер работает в линейном пространстве.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(base, grid_color, line * grid_strength);
	ROUGHNESS = 1.0;
}
