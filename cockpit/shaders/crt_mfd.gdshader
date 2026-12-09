shader_type spatial;
render_mode unshaded, shadows_disabled;
// Экран кабины в стиле ЭЛТ: лёгкая выпуклость, строки развёртки, свечение люминофора,
// виньетка и едва заметное мерцание. Источник — ViewportTexture страницы дисплея.

uniform sampler2D screen_texture : source_color, filter_linear;
uniform float texture_size = 512.0;
uniform float scanline_count = 200.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.28;
uniform float curvature : hint_range(0.0, 0.3) = 0.06;
uniform float glow : hint_range(0.0, 2.0) = 0.9;
uniform float brightness = 1.5;
uniform float flicker : hint_range(0.0, 0.2) = 0.02;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	centered *= 1.0 + curvature * dot(centered, centered);
	vec2 uv = centered * 0.5 + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		ALBEDO = vec3(0.0);
	} else {
		vec3 color = texture(screen_texture, uv).rgb;
		// Свечение: усреднение соседних точек вокруг пикселя.
		vec2 step_uv = vec2(1.5 / texture_size);
		vec3 halo = texture(screen_texture, uv + vec2(step_uv.x, 0.0)).rgb
				+ texture(screen_texture, uv - vec2(step_uv.x, 0.0)).rgb
				+ texture(screen_texture, uv + vec2(0.0, step_uv.y)).rgb
				+ texture(screen_texture, uv - vec2(0.0, step_uv.y)).rgb;
		color += halo * 0.25 * glow;
		float scan = 0.5 + 0.5 * sin(uv.y * scanline_count * 6.2831853);
		color *= 1.0 - scanline_strength * scan;
		float vignette = 1.0 - 0.55 * dot(centered, centered) * 0.5;
		float pulse = 1.0 + flicker * sin(TIME * 90.0);
		ALBEDO = color * brightness * vignette * pulse;
	}
}
