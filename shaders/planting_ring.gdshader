shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 ring_color : source_color = vec4(0.25, 0.95, 0.35, 1.0);
uniform float inner_fill_alpha : hint_range(0.0, 1.0) = 0.14;
uniform float border_thickness : hint_range(0.005, 0.1) = 0.024;
uniform float pulse_speed : hint_range(0.0, 10.0) = 2.5;

void fragment() {
	vec2 center_uv = UV - vec2(0.5);
	float dist = length(center_uv);
	
	// Di luar lingkaran (radius > 0.5) tidak dirender
	if (dist > 0.5) {
		discard;
	}
	
	// Denyutan halus pada garis tepi
	float pulse = sin(TIME * pulse_speed) * 0.12 + 0.88;
	
	float border_inner = 0.5 - border_thickness;
	float alpha = 0.0;
	
	if (dist >= border_inner) {
		// Garis batas luar lingkaran yang tegas dan berpendar
		float edge_factor = (dist - border_inner) / border_thickness;
		alpha = smoothstep(0.0, 0.2, edge_factor) * ring_color.a * pulse;
	} else {
		// Isian transparan lembut di bagian dalam radius
		float inner_grad = dist / border_inner;
		alpha = mix(inner_fill_alpha * 0.45, inner_fill_alpha, inner_grad) * ring_color.a;
	}
	
	ALBEDO = ring_color.rgb;
	ALPHA = alpha;
}
