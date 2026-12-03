shader_type spatial;
render_mode blend_mix, depth_test_disabled, cull_disabled, unshaded;

// Shader Loading Bulat Berwarna Hijau (Circular Loading Progress)
// Berfungsi sebagai indikator visual cooldown pertumbuhan pohon dengan animasi putaran radial

uniform vec4 fill_color : source_color = vec4(0.25, 0.95, 0.35, 1.0);  // Hijau zamrud cerah
uniform vec4 bg_color : source_color = vec4(0.06, 0.18, 0.08, 0.65);    // Jalur lingkaran gelap transparan
uniform vec4 border_color : source_color = vec4(0.12, 0.45, 0.18, 0.7);  // Border halus jalur
uniform vec4 glow_color : source_color = vec4(0.55, 1.0, 0.65, 1.0);    // Pendaran ujung jarum loading
uniform float progress : hint_range(0.0, 1.0) = 0.0;                    // 0.0 (kosong) sampai 1.0 (penuh)
uniform float ring_radius : hint_range(0.1, 0.5) = 0.44;                // Radius terluar cincin
uniform float ring_thickness : hint_range(0.01, 0.3) = 0.075;           // Ketebalan cincin
uniform float pulse_speed : hint_range(0.0, 10.0) = 3.0;                // Kecepatan denyut halus

void vertex() {
	// Spherical billboard agar selalu menghadap langsung ke arah kamera player
	vec3 node_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * node_scale.x, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * node_scale.y, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * node_scale.z, 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv);

	float outer_r = ring_radius;
	float inner_r = ring_radius - ring_thickness;
	float half_thick = ring_thickness * 0.5;
	float mid_r = inner_r + half_thick;

	// Abaikan area di luar lingkaran
	if (dist > outer_r + 0.02) {
		discard;
	}

	// Hitung sudut putaran searah jarum jam (clockwise) mulai dari jam 12 (atas)
	// uv.x ke kanan (+), uv.y ke bawah (+)
	float angle = atan(uv.x, -uv.y);
	if (angle < 0.0) {
		angle += 6.28318530718; // TAU
	}
	float angle_norm = angle / 6.28318530718; // Normalisasi 0.0 -> 1.0

	// Masking cincin dengan anti-aliasing halus
	float dist_from_mid = abs(dist - mid_r);
	float ring_mask = smoothstep(half_thick + 0.008, half_thick - 0.008, dist_from_mid);

	// Border garis tepi cincin
	float edge_outer = smoothstep(outer_r - 0.01, outer_r, dist);
	float edge_inner = smoothstep(inner_r + 0.01, inner_r, dist);
	float is_border = max(edge_outer, edge_inner);

	// Latar belakang jalur cincin
	vec4 col = mix(bg_color, border_color, is_border) * ring_mask;

	// Piringan lingkaran dalam semi-transparan (kontras teks waktu di dalamnya)
	if (dist < inner_r + 0.005) {
		float inner_fade = smoothstep(inner_r + 0.005, inner_r - 0.015, dist);
		vec4 center_disc = vec4(0.02, 0.07, 0.03, 0.52);
		col = mix(col, center_disc, inner_fade);
	}

	// Busur loading aktif (hijau menyala mengisi melingkar)
	if (progress > 0.001) {
		if (angle_norm <= progress) {
			float tip_smooth = clamp((progress - angle_norm) / 0.006, 0.0, 1.0);
			float pulse = sin(TIME * pulse_speed) * 0.06 + 0.94;
			vec4 active_color = fill_color * pulse;

			// Efek pendaran terang pada ujung busur loading
			float head_dist = abs(angle_norm - progress);
			if (head_dist < 0.04) {
				float glow_factor = 1.0 - (head_dist / 0.04);
				active_color = mix(active_color, glow_color * 1.25, glow_factor * 0.75);
			}

			col = mix(col, active_color, tip_smooth * ring_mask);
		}
	}

	if (col.a <= 0.01) {
		discard;
	}

	ALBEDO = col.rgb;
	ALPHA = col.a;
}
