shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Пламя сопла: конус, который гаснет от основания к острию и мягко тает к краям, чтобы не
// читался как твёрдая фигура. Длину и положение задаёт узел-родитель (EffectKit.flame_cone).

uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float intensity = 1.0;

varying float along;

void vertex() {
	// Высота конуса 1: от основания (−0.5) к острию (+0.5).
	along = clamp(VERTEX.y + 0.5, 0.0, 1.0);
}

void fragment() {
	float fade = pow(1.0 - along, 1.1);
	// Сбоку нормали почти перпендикулярны взгляду, поэтому край только слегка гасим.
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = 0.45 + 0.55 * sqrt(facing);
	ALBEDO = tint.rgb * intensity;
	ALPHA = clamp(fade * rim * tint.a, 0.0, 1.0);
}
