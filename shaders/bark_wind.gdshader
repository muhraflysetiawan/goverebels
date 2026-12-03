shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_disabled;

// Shader Batang Pohon Berayun Tertiup Angin (Trunk Wind Sway)
// Pangkal pohon di tanah tetap diam kokoh, batang melentur semakin tinggi ke atas
// Semakin besar pohon, semakin lambat ayunannya (sway_speed lebih kecil)

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.8;
uniform float roughness : hint_range(0.0, 1.0) = 0.92;
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.4);

// Parameter per-instance untuk variasi ukuran pohon
instance uniform float sway_speed : hint_range(0.1, 5.0) = 1.0;
instance uniform float sway_amplitude : hint_range(0.01, 2.0) = 0.35;
instance uniform float tree_height : hint_range(1.0, 30.0) = 10.0;

void vertex() {
	// Pangkal pohon di dunia (akar pohon di tanah)
	vec3 base_world_pos = MODEL_MATRIX[3].xyz;
	
	// Ketinggian relatif dari pangkal batang (y >= 0)
	// Base di tanah y = 0 tidak bergerak sama sekali (tetap tertancap kokoh)
	float h = max(VERTEX.y, 0.0);
	float h_norm = clamp(h / max(tree_height, 1.0), 0.0, 1.3);
	
	// Lenturan kurva batang (cantilever beam bending: pow 1.55)
	float bend = pow(h_norm, 1.55);
	
	// Fase spasial berdasarkan posisi dunia agar setiap pohon mengayun dengan ritme alami yang berbeda
	float spatial_phase = base_world_pos.x * 0.12 + base_world_pos.z * 0.14;
	float time_val = TIME * sway_speed + spatial_phase;
	
	// Ayunan utama searah angin + hembusan sekunder melintang (gerakan elips dinamis)
	float gust1 = sin(time_val);
	float gust2 = cos(time_val * 0.78 + 0.8) * 0.32;
	
	vec3 wind_norm = normalize(vec3(wind_direction.x, 0.0, wind_direction.z));
	vec3 cross_norm = vec3(-wind_norm.z, 0.0, wind_norm.x);
	
	vec3 world_sway = (wind_norm * gust1 + cross_norm * gust2) * (sway_amplitude * bend);
	
	// Penurunan vertikal mikro saat melengkung (konservasi panjang batang)
	world_sway.y -= (world_sway.x * world_sway.x + world_sway.z * world_sway.z) * 0.05 / max(tree_height, 1.0);
	
	// Batang tetap kokoh normal (tidak melengkung layu)
	mat3 rot_basis = mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	);
	vec3 local_sway = world_sway * rot_basis;
	
	VERTEX += local_sway;
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
	
	// Batang mempertahankan warna alami (tidak memucat saat layu)
	ALBEDO = albedo_tex.rgb;
	
	vec4 normal_tex = texture(texture_normal, UV);
	NORMAL_MAP = normal_tex.rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	
	ROUGHNESS = roughness;
	SPECULAR = 0.0;
}
