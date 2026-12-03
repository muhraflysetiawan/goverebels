shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_disabled;

// Shader Daun Berayun Selaras dengan Batang + Goyangan Daun Mikro
// Daun mengikuti ayunan batang persis di titik ketinggiannya, ditambah getaran daun

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.42;

// Pengaturan Efek Angin Daun (Micro Leaf Flutter)
uniform float wind_speed : hint_range(0.1, 5.0) = 1.6;
uniform float wind_strength : hint_range(0.01, 0.4) = 0.075;
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.4);

// Parameter per-instance pohon (sinkron dengan shader batang)
instance uniform float sway_speed : hint_range(0.1, 5.0) = 1.0;
instance uniform float sway_amplitude : hint_range(0.01, 2.0) = 0.35;
instance uniform float tree_height : hint_range(1.0, 30.0) = 10.0;
instance uniform float wilt_factor : hint_range(0.0, 1.0) = 0.0; // 0.0 = segar, 1.0 = layu melengkung ke bawah

void vertex() {
	// 1. Ayunan Batang Utama (Batang tetap normal kokoh, tidak melengkung)
	vec3 base_world_pos = MODEL_MATRIX[3].xyz;
	float h = max(VERTEX.y, 0.0);
	float h_norm = clamp(h / max(tree_height, 1.0), 0.0, 1.3);
	float bend = pow(h_norm, 1.55);
	
	float spatial_phase = base_world_pos.x * 0.12 + base_world_pos.z * 0.14;
	float time_val = TIME * sway_speed + spatial_phase;
	
	float gust1 = sin(time_val);
	float gust2 = cos(time_val * 0.78 + 0.8) * 0.32;
	
	vec3 wind_norm = normalize(vec3(wind_direction.x, 0.0, wind_direction.z));
	vec3 cross_norm = vec3(-wind_norm.z, 0.0, wind_norm.x);
	
	vec3 world_trunk_sway = (wind_norm * gust1 + cross_norm * gust2) * (sway_amplitude * bend);
	world_trunk_sway.y -= (world_trunk_sway.x * world_trunk_sway.x + world_trunk_sway.z * world_trunk_sway.z) * 0.05 / max(tree_height, 1.0);
	
	mat3 rot_basis = mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	);
	vec3 local_trunk_sway = world_trunk_sway * rot_basis;
	
	// 2. Getaran Daun Mikro (Flutter / Rustle pada ranting & daun)
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float leaf_wave1 = sin(TIME * wind_speed + world_pos.x * 0.8 + world_pos.z * 0.7 + world_pos.y * 0.4);
	float leaf_wave2 = cos(TIME * (wind_speed * 1.5) + world_pos.x * 1.4 + world_pos.y * 1.0) * 0.4;
	float leaf_height_factor = clamp(h_norm * 1.15, 0.25, 1.35);
	
	vec3 leaf_flutter = (wind_norm * (leaf_wave1 + leaf_wave2) * wind_strength * leaf_height_factor * (1.0 - wilt_factor * 0.95)) * rot_basis;
	leaf_flutter.y += sin(TIME * (wind_speed * 1.7) + world_pos.z * 0.85) * (wind_strength * 0.35 * leaf_height_factor * (1.0 - wilt_factor * 0.95));
	
	// Animasi Daun Gugur: Daun terlepas dan meluncur jatuh ke bawah saat layu
	float fall_dist = tree_height * 0.45;
	vec3 leaf_drop = vec3(
		sin(world_pos.x * 2.2 + world_pos.z * 1.6) * 0.25 * wilt_factor,
		-wilt_factor * fall_dist,
		cos(world_pos.z * 2.2 + world_pos.x * 1.6) * 0.25 * wilt_factor
	);
	
	// Gabungkan pergeseran ayunan batang, getaran daun, dan animasi gugur
	VERTEX += local_trunk_sway + leaf_flutter + (leaf_drop * rot_basis);
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
	
	// Animasi daun gugur: memudar dan menghilang total saat layu sehingga pohon menjadi botak
	float leaf_alpha = albedo_tex.a * clamp(1.0 - wilt_factor * 1.25, 0.0, 1.0);
	if (wilt_factor >= 0.85 || leaf_alpha < alpha_scissor_threshold) {
		discard;
	}
	
	ALBEDO = albedo_tex.rgb;
	ALPHA = leaf_alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	ROUGHNESS = 0.82;
	METALLIC = 0.0;
}
