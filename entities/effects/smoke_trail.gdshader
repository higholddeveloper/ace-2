shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Лента дымового шлейфа: цвет и прозрачность по длине приходят из цвета вершин, поперёк
// ленты края мягко тают, чтобы шлейф не выглядел плоской полосой.

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * smoothstep(0.0, 0.75, across);
}
