class_name ProceduralTree
extends StaticBody3D

## Generator Pohon Hutan Rimbun Prosedural dengan Sistem Perawatan & Pertumbuhan Bertahap
## 1. SAPLING (Pohon Muda): Butuh 3x pupuk. Batas pupuk 50s, batas siram 30s, cooldown 3 menit (180s).
## 2. MEDIUM (Pohon Sedang): Butuh 5x pupuk. Batas pupuk 40s, batas siram 30s, cooldown 4 menit (240s).
## 3. MATURE (Pohon Besar): Permanen, tidak butuh pupuk/air lagi.
## 4. WILTED (Layu): Jika melebihi batas waktu tanpa pupuk/siram, pohon melengkung ke bawah & layu. Harus ditebang dengan kapak.

enum GrowthStage {
	SAPLING, # Pohon Muda (setinggi player)
	MEDIUM,  # Pohon Sedang (lebih tinggi, batang seukuran ranting besar)
	MATURE   # Pohon Besar (pohon dewasa penuh)
}

enum CareState {
	NEEDS_FERTILIZER, # Menunggu pupuk (ada batas waktu)
	NEEDS_WATER,      # Sudah dipupuk, wajib disiram dalam 30 detik
	COOLDOWN,         # Masa jeda tumbuh sebelum pemupukan berikutnya (loading bulat hijau)
	MATURE_HEALTHY,   # Pohon dewasa penuh, tidak butuh perawatan lagi
	WILTED            # Pohon mati/layu melengkung ke bawah, harus ditebang dengan kapak
}

const TEX_BARK_NORMAL = preload("res://assets/Textures/Bark_NormalTree.png")
const TEX_BARK_NORMAL_N = preload("res://assets/Textures/Bark_NormalTree_Normal.png")
const TEX_LEAVES_NORMAL = preload("res://assets/Textures/Leaves_NormalTree_C.png")
const SHADER_BARK_WIND = preload("res://shaders/bark_wind.gdshader")
const SHADER_LEAVES_WIND = preload("res://shaders/leaves_wind.gdshader")
const SHADER_CIRCULAR_PROGRESS = preload("res://shaders/circular_progress.gdshader")

# Pengali kecepatan waktu untuk keperluan debug (toggle via tombol F1 di Player)
static var time_multiplier: float = 1.0

# Cache Material Bersama (Static Shared Materials)
static var _shared_bark_material: ShaderMaterial = null
static var _shared_leaves_material: ShaderMaterial = null

@export_group("Growth Configuration")
@export var current_stage: GrowthStage = GrowthStage.SAPLING
@export var auto_advance_stages: bool = false
@export var tree_seed: int = 0
@export_range(0.6, 2.0, 0.05) var overall_scale: float = 1.0

@export_group("Height Limits (Batas Ketinggian)")
@export_range(1.0, 4.0, 0.1) var sapling_height_min: float = 1.6
@export_range(1.0, 4.0, 0.1) var sapling_height_max: float = 2.6

@export_range(3.0, 9.0, 0.1) var medium_height_min: float = 4.2
@export_range(3.0, 9.0, 0.1) var medium_height_max: float = 6.8

@export_range(6.0, 20.0, 0.2) var mature_height_min: float = 8.5
@export_range(6.0, 20.0, 0.2) var mature_height_max: float = 14.0

@export_group("Falling Leaves Effect")
@export var enable_falling_leaves: bool = true

var rng: RandomNumberGenerator

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
var lod_mesh_instance: MeshInstance3D
var stage_label: Label3D
var falling_leaves_particles: CPUParticles3D

# Komponen Indikator Progress Bulat Hijau (Loading Bulat di Batang Bawah)
var progress_indicator: Node3D
var progress_mesh: MeshInstance3D
var progress_material: ShaderMaterial
var progress_time_label: Label3D

var _current_height: float = 10.0
var _current_base_radius: float = 0.5

# State Perawatan & Timer
var care_state: CareState = CareState.NEEDS_FERTILIZER
var state_before_wilt: CareState = CareState.NEEDS_FERTILIZER
var fertilizer_count: int = 0
var fertilizer_needed: int = 3 # 3x untuk Sapling, 5x untuk Medium
var state_timer: float = 0.0
var state_duration: float = 50.0
var wilt_factor: float = 0.0
var is_chopped: bool = false

# Warna Indikator Status
const COLOR_COOLDOWN = Color(0.25, 0.95, 0.35, 1.0) # Hijau zamrud
const COLOR_FERTILIZER = Color(0.96, 0.72, 0.15, 1.0) # Emas/Kuning
const COLOR_WATER = Color(0.2, 0.78, 1.0, 1.0) # Biru air
const COLOR_WILTED = Color(0.88, 0.22, 0.22, 1.0) # Merah layu


static func get_bark_material() -> ShaderMaterial:
	if _shared_bark_material == null:
		_shared_bark_material = ShaderMaterial.new()
		_shared_bark_material.shader = SHADER_BARK_WIND
		_shared_bark_material.set_shader_parameter("texture_albedo", TEX_BARK_NORMAL)
		_shared_bark_material.set_shader_parameter("texture_normal", TEX_BARK_NORMAL_N)
		_shared_bark_material.set_shader_parameter("normal_scale", 0.8)
		_shared_bark_material.set_shader_parameter("roughness", 0.92)
		_shared_bark_material.set_shader_parameter("wind_direction", Vector3(1.0, 0.0, 0.4))
	return _shared_bark_material


static func get_leaves_material() -> ShaderMaterial:
	if _shared_leaves_material == null:
		_shared_leaves_material = ShaderMaterial.new()
		_shared_leaves_material.shader = SHADER_LEAVES_WIND
		_shared_leaves_material.set_shader_parameter("texture_albedo", TEX_LEAVES_NORMAL)
		_shared_leaves_material.set_shader_parameter("alpha_scissor_threshold", 0.42)
		_shared_leaves_material.set_shader_parameter("wind_speed", 1.6)
		_shared_leaves_material.set_shader_parameter("wind_strength", 0.075)
		_shared_leaves_material.set_shader_parameter("wind_direction", Vector3(1.0, 0.0, 0.4))
	return _shared_leaves_material


func _ready() -> void:
	add_to_group("trees")
	_ensure_child_nodes()
	generate_tree()
	_setup_circular_progress_indicator()
	
	if current_stage == GrowthStage.MATURE:
		care_state = CareState.MATURE_HEALTHY
		if progress_indicator:
			progress_indicator.visible = false
	else:
		_init_stage_care()


func _ensure_child_nodes() -> void:
	if mesh_instance == null:
		mesh_instance = get_node_or_null("MeshInstance3D") as MeshInstance3D
		if mesh_instance == null:
			mesh_instance = MeshInstance3D.new()
			mesh_instance.name = "MeshInstance3D"
			add_child(mesh_instance)
	
	# LOD 0: High Detail (Jarak Dekat 0 - 28 meter)
	mesh_instance.visibility_range_begin = 0.0
	mesh_instance.visibility_range_end = 28.0
	mesh_instance.visibility_range_end_margin = 6.0
	mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	
	# LOD 1: Far LOD (Jarak Jauh 24 - 75 meter, sangat ringan untuk mengurangi lag)
	if lod_mesh_instance == null:
		lod_mesh_instance = get_node_or_null("LodMeshInstance3D") as MeshInstance3D
		if lod_mesh_instance == null:
			lod_mesh_instance = MeshInstance3D.new()
			lod_mesh_instance.name = "LodMeshInstance3D"
			add_child(lod_mesh_instance)
	
	lod_mesh_instance.visibility_range_begin = 24.0
	lod_mesh_instance.visibility_range_begin_margin = 6.0
	lod_mesh_instance.visibility_range_end = 75.0
	lod_mesh_instance.visibility_range_end_margin = 10.0
	lod_mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	
	if collision_shape == null:
		collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collision_shape == null:
			collision_shape = CollisionShape3D.new()
			collision_shape.name = "CollisionShape3D"
			add_child(collision_shape)


## Inisialisasi parameter perawatan pohon saat memasuki tahap baru
func _init_stage_care() -> void:
	fertilizer_count = 0
	match current_stage:
		GrowthStage.SAPLING:
			fertilizer_needed = 3
			state_duration = 50.0 # Batas pupuk 50 detik
			state_timer = state_duration
			care_state = CareState.NEEDS_FERTILIZER
			_update_ui_state()
		GrowthStage.MEDIUM:
			fertilizer_needed = 5
			state_duration = 40.0 # Batas pupuk 40 detik
			state_timer = state_duration
			care_state = CareState.NEEDS_FERTILIZER
			_update_ui_state()
		GrowthStage.MATURE:
			care_state = CareState.MATURE_HEALTHY
			if progress_indicator:
				progress_indicator.visible = false


func _process(delta: float) -> void:
	if is_chopped or care_state == CareState.MATURE_HEALTHY:
		return
	
	if care_state == CareState.WILTED:
		return
	
	var effective_delta = delta * time_multiplier
	state_timer -= effective_delta
	
	match care_state:
		CareState.NEEDS_FERTILIZER:
			# Hitung mundur batas waktu pemberian pupuk
			if state_timer <= 0.0:
				state_before_wilt = CareState.NEEDS_FERTILIZER
				_set_wilted("🥀 Mati: Terlambat diberi pupuk!")
			else:
				_update_countdown_display(COLOR_FERTILIZER)
				
		CareState.NEEDS_WATER:
			# Hitung mundur batas waktu penyiraman (30 detik setelah pupuk)
			if state_timer <= 0.0:
				state_before_wilt = CareState.NEEDS_WATER
				_set_wilted("🥀 Mati: Terlambat disiram air!")
			else:
				_update_countdown_display(COLOR_WATER)
				
		CareState.COOLDOWN:
			# Masa jeda tumbuh (loading bulat hijau)
			if state_timer <= 0.0:
				_finish_cooldown()
			else:
				var progress = clampf(1.0 - (state_timer / maxf(state_duration, 0.001)), 0.0, 1.0)
				if progress_material:
					progress_material.set_shader_parameter("progress", progress)
					progress_material.set_shader_parameter("fill_color", COLOR_COOLDOWN)
				if progress_time_label:
					progress_time_label.text = _format_time(state_timer)


func _update_countdown_display(ring_color: Color) -> void:
	var progress = clampf(state_timer / maxf(state_duration, 0.001), 0.0, 1.0)
	if progress_material:
		progress_material.set_shader_parameter("progress", progress)
		progress_material.set_shader_parameter("fill_color", ring_color)
	if progress_time_label:
		progress_time_label.text = "%.1fs" % maxf(state_timer, 0.0)


func _format_time(seconds: float) -> String:
	var s: int = int(ceil(maxf(seconds, 0.0)))
	var mins: int = s / 60
	var secs: int = s % 60
	if mins > 0:
		return "%d:%02d" % [mins, secs]
	return "%ds" % secs


## Aksi Pemain: Memberikan Pupuk
func fertilize() -> bool:
	if care_state != CareState.NEEDS_FERTILIZER:
		return false
	
	# Transisi ke butuh siram (batas 30 detik)
	care_state = CareState.NEEDS_WATER
	state_duration = 30.0
	state_timer = state_duration
	_update_ui_state()
	return true


## Aksi Pemain: Menyiram Tanaman
func water() -> bool:
	if care_state != CareState.NEEDS_WATER:
		return false
	
	fertilizer_count += 1
	
	# Masuk masa cooldown pertumbuhan (termasuk pada pemupukan tahap terakhir)
	# Pohon menyelesaikan cooldown terlebih dahulu, tidak langsung membesar seketika
	care_state = CareState.COOLDOWN
	match current_stage:
		GrowthStage.SAPLING:
			state_duration = 180.0 # 3 menit cooldown
		GrowthStage.MEDIUM:
			state_duration = 240.0 # 4 menit cooldown
		_:
			state_duration = 60.0
	
	state_timer = state_duration
	_update_ui_state()
	return true


## Selesai Cooldown: Jika sudah tahap pemupukan terakhir, barulah tumbuh ke fase berikutnya!
func _finish_cooldown() -> void:
	# Jika kuota pemupukan pada fase saat ini sudah selesai, tumbuh ke tahap berikutnya
	if fertilizer_count >= fertilizer_needed:
		_advance_to_next_growth_stage()
		return
	
	# Jika belum memenuhi kuota, lanjut ke pemupukan berikutnya
	care_state = CareState.NEEDS_FERTILIZER
	match current_stage:
		GrowthStage.SAPLING:
			state_duration = 50.0 # Batas pupuk 50s
		GrowthStage.MEDIUM:
			state_duration = 40.0 # Batas pupuk 40s
		_:
			state_duration = 60.0
	state_timer = state_duration
	_update_ui_state()


## Naik ke Tahap Pertumbuhan Berikutnya
func _advance_to_next_growth_stage() -> void:
	match current_stage:
		GrowthStage.SAPLING:
			current_stage = GrowthStage.MEDIUM
			generate_tree()
			play_growth_animation()
			_init_stage_care()
		GrowthStage.MEDIUM:
			current_stage = GrowthStage.MATURE
			generate_tree()
			play_growth_animation()
			care_state = CareState.MATURE_HEALTHY
			if progress_indicator:
				progress_indicator.visible = false


## Pohon Layu: Hanya menggugurkan daunnya (tanpa partikel, murni animasi daun rontok)
var _wilt_tween: Tween = null

func _set_wilted(reason: String) -> void:
	care_state = CareState.WILTED
	_animate_wilt_shed()
	
	if progress_indicator:
		progress_indicator.visible = true
	if stage_label:
		stage_label.text = reason
	if progress_time_label:
		progress_time_label.text = "LAYU"
	if progress_material:
		progress_material.set_shader_parameter("progress", 1.0)
		progress_material.set_shader_parameter("fill_color", COLOR_WILTED)


## Animasi Daun Gugur Saat Pohon Layu
func _animate_wilt_shed() -> void:
	if _wilt_tween and _wilt_tween.is_valid():
		_wilt_tween.kill()
	_wilt_tween = create_tween()
	_wilt_tween.tween_method(_set_wilt_factor_uniform, wilt_factor, 1.0, 0.9)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_IN)


## Animasi Daun Bertunas Kembali Saat Dipulihkan dengan Bonemeal
func _animate_wilt_regrow() -> void:
	if _wilt_tween and _wilt_tween.is_valid():
		_wilt_tween.kill()
	_wilt_tween = create_tween().set_parallel(true)
	_wilt_tween.tween_method(_set_wilt_factor_uniform, wilt_factor, 0.0, 0.85)\
		.set_trans(Tween.TRANS_CUBIC)\
		.set_ease(Tween.EASE_OUT)
	
	# Efek denyut membal segar saat dedaunan bertunas kembali
	_wilt_tween.tween_property(self, "scale", Vector3(1.05, 1.08, 1.05), 0.22)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)
	_wilt_tween.chain().tween_property(self, "scale", Vector3.ONE, 0.22)\
		.set_trans(Tween.TRANS_SINE)


func _set_wilt_factor_uniform(factor: float) -> void:
	wilt_factor = factor
	if mesh_instance:
		mesh_instance.set_instance_shader_parameter("wilt_factor", factor)
	if lod_mesh_instance:
		lod_mesh_instance.set_instance_shader_parameter("wilt_factor", factor)


## Tebang Pohon Layu menggunakan Kapak
func chop() -> void:
	if is_chopped:
		return
	is_chopped = true
	
	if collision_shape:
		collision_shape.disabled = true
	
	if progress_indicator:
		progress_indicator.visible = false
	
	# Animasi tebang & roboh/mengecil sebelum dihapus dari dunia
	var tween = create_tween().set_parallel(true)
	var fall_rot = Vector3(randf_range(0.3, 0.7), 0, randf_range(0.3, 0.7))
	tween.tween_property(self, "rotation", rotation + fall_rot, 0.45)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.55)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)


## Segarkan Pohon Layu Menggunakan Bonemeal
## Memulihkan kondisi pohon dan melanjutkan fase yang sempat gagal tanpa kehilangan progress
func apply_bonemeal() -> bool:
	if care_state != CareState.WILTED or is_chopped:
		return false
	
	# Kembalikan ke state yang gagal sebelum layu
	care_state = state_before_wilt
	_animate_wilt_regrow()
	
	if care_state == CareState.NEEDS_FERTILIZER:
		match current_stage:
			GrowthStage.SAPLING:
				state_duration = 50.0
			GrowthStage.MEDIUM:
				state_duration = 40.0
			_:
				state_duration = 60.0
		state_timer = state_duration
	elif care_state == CareState.NEEDS_WATER:
		state_duration = 30.0
		state_timer = state_duration
	
	_update_ui_state()
	return true


## Informasi interaksi untuk player HUD
func get_interaction_info() -> Dictionary:
	match care_state:
		CareState.NEEDS_FERTILIZER:
			return {
				"can_act": true,
				"action": "fertilize",
				"required_tool": "FERTILIZER",
				"prompt": "🌾 [E] / Klik Kiri: Beri Pupuk (%d/%d) - Sisa: %.0fs" % [fertilizer_count, fertilizer_needed, state_timer]
			}
		CareState.NEEDS_WATER:
			return {
				"can_act": true,
				"action": "water",
				"required_tool": "WATERING_CAN",
				"prompt": "💧 [E] / Klik Kiri: Siram Air Segera! - Sisa: %.0fs" % state_timer
			}
		CareState.COOLDOWN:
			var stage_name = "Pohon Muda" if current_stage == GrowthStage.SAPLING else "Pohon Sedang"
			if fertilizer_count >= fertilizer_needed:
				return {
					"can_act": false,
					"action": "none",
					"required_tool": "",
					"prompt": "⏳ %s Menuju Tahap Berikutnya (%s)" % [stage_name, _format_time(state_timer)]
				}
			else:
				return {
					"can_act": false,
					"action": "none",
					"required_tool": "",
					"prompt": "⏳ Sedang Tumbuh (%s)" % _format_time(state_timer)
				}
		CareState.WILTED:
			return {
				"can_act": true,
				"action": "wilted_choice",
				"required_tool": "AXE_OR_BONEMEAL",
				"prompt": "🥀 Pohon Layu ([4] Tebang / [5] Segarkan dgn Bonemeal)"
			}
		CareState.MATURE_HEALTHY:
			return {
				"can_act": false,
				"action": "none",
				"required_tool": "",
				"prompt": "🌳 Pohon Tumbuh Sempurna"
			}
	return {"can_act": false, "action": "none", "required_tool": "", "prompt": ""}


## Menyiapkan komponen indikator loading bulat di batang pohon paling bawah
func _setup_circular_progress_indicator() -> void:
	if progress_indicator == null:
		progress_indicator = Node3D.new()
		progress_indicator.name = "GrowthProgressIndicator"
		add_child(progress_indicator)
		
		# 1. Mesh Lingkaran Loading Berwarna Hijau (QuadMesh dengan custom radial progress shader)
		progress_mesh = MeshInstance3D.new()
		progress_mesh.name = "CircularProgressMesh"
		var quad = QuadMesh.new()
		quad.size = Vector2(0.65, 0.65)
		progress_mesh.mesh = quad
		
		progress_material = ShaderMaterial.new()
		progress_material.shader = SHADER_CIRCULAR_PROGRESS
		progress_material.set_shader_parameter("fill_color", COLOR_COOLDOWN)
		progress_material.set_shader_parameter("progress", 0.0)
		progress_mesh.material_override = progress_material
		
		progress_mesh.visibility_range_end = 35.0
		progress_mesh.visibility_range_end_margin = 6.0
		progress_mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		progress_indicator.add_child(progress_mesh)
		
		# 2. Label Angka Hitung Mundur di Bagian Tengah Lingkaran
		progress_time_label = Label3D.new()
		progress_time_label.name = "ProgressTimeLabel"
		progress_time_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		progress_time_label.no_depth_test = true
		progress_time_label.font_size = 30
		progress_time_label.outline_size = 8
		progress_time_label.modulate = Color(0.95, 1.0, 0.92)
		progress_time_label.outline_modulate = Color(0.04, 0.08, 0.04, 0.95)
		progress_time_label.position = Vector3(0, -0.01, 0.02)
		progress_time_label.visibility_range_end = 35.0
		progress_time_label.visibility_range_end_margin = 6.0
		progress_time_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		progress_indicator.add_child(progress_time_label)
		
		# 3. Label Nama Tahap Pertumbuhan di Atas Lingkaran
		stage_label = Label3D.new()
		stage_label.name = "GrowthStageLabel"
		stage_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		stage_label.no_depth_test = true
		stage_label.font_size = 22
		stage_label.outline_size = 7
		stage_label.modulate = Color(0.96, 0.94, 0.55)
		stage_label.outline_modulate = Color(0.08, 0.08, 0.08, 0.95)
		stage_label.position = Vector3(0, 0.42, 0.02)
		stage_label.visibility_range_end = 35.0
		stage_label.visibility_range_end_margin = 6.0
		stage_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		progress_indicator.add_child(stage_label)
	
	_update_ui_state()


## Update teks dan posisi indikator di batang paling bawah
func _update_ui_state() -> void:
	if progress_indicator == null:
		return
	
	if care_state == CareState.MATURE_HEALTHY:
		progress_indicator.visible = false
		return
	
	var trunk_bottom_y: float = (0.85 if current_stage == GrowthStage.SAPLING else 1.05) * overall_scale
	progress_indicator.position = Vector3(0, trunk_bottom_y, 0)
	progress_indicator.visible = true
	
	var stage_name = "Pohon Muda" if current_stage == GrowthStage.SAPLING else "Pohon Sedang"
	
	match care_state:
		CareState.NEEDS_FERTILIZER:
			if stage_label:
				stage_label.text = "🌾 %s (%d/%d Pupuk)" % [stage_name, fertilizer_count, fertilizer_needed]
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_FERTILIZER)
				progress_material.set_shader_parameter("progress", 1.0)
		CareState.NEEDS_WATER:
			if stage_label:
				stage_label.text = "💧 Siram Air Segera!"
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_WATER)
				progress_material.set_shader_parameter("progress", 1.0)
		CareState.COOLDOWN:
			if stage_label:
				if fertilizer_count >= fertilizer_needed:
					stage_label.text = "🌿 %s Menuju Tahap Berikutnya..." % stage_name
				else:
					stage_label.text = "🌿 %s Tumbuh (%d/%d)" % [stage_name, fertilizer_count, fertilizer_needed]
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_COOLDOWN)
				progress_material.set_shader_parameter("progress", 0.0)
		CareState.WILTED:
			if stage_label:
				stage_label.text = "🥀 Pohon Layu (Tebang / Bonemeal)"
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_WILTED)
				progress_material.set_shader_parameter("progress", 1.0)


## Membangun geometri pohon prosedural sesuai tahap saat ini
func generate_tree() -> void:
	_ensure_child_nodes()
	
	var current_seed: int = tree_seed
	if current_seed == 0:
		current_seed = randi()
	
	rng = RandomNumberGenerator.new()
	rng.seed = current_seed
	
	var st_bark = SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var st_leaves = SurfaceTool.new()
	st_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var height: float = 10.0
	var base_radius: float = 0.5
	
	match current_stage:
		GrowthStage.SAPLING:
			var info = _build_sapling(st_bark, st_leaves)
			height = info["height"]
			base_radius = info["base_radius"]
		GrowthStage.MEDIUM:
			var info = _build_medium_tree(st_bark, st_leaves)
			height = info["height"]
			base_radius = info["base_radius"]
		GrowthStage.MATURE:
			var info = _build_mature_tree(st_bark, st_leaves)
			height = info["height"]
			base_radius = info["base_radius"]
	
	_current_height = height
	_current_base_radius = base_radius
	
	# Pastikan posisi indikator progress berada tepat di batang paling bawah
	if progress_indicator != null and progress_indicator.visible:
		var trunk_bottom_y: float = (0.85 if current_stage == GrowthStage.SAPLING else 1.05) * overall_scale
		progress_indicator.position = Vector3(0, trunk_bottom_y, 0)
	
	st_bark.generate_tangents()
	
	var final_mesh: ArrayMesh = st_bark.commit()
	final_mesh = st_leaves.commit(final_mesh)
	
	final_mesh.surface_set_material(0, get_bark_material())
	final_mesh.surface_set_material(1, get_leaves_material())
	
	mesh_instance.mesh = final_mesh
	
	# --------------------------------------------------------------------------
	# GENERASI LOD 1 (FAR LOD - VERSI RINGAN UNTUK POHON DI KEJAUHAN)
	# Mengurangi poligon & overdraw hingga ~90% agar rendering pohon jauh super ringan
	# --------------------------------------------------------------------------
	rng.seed = current_seed
	var st_bark_lod = SurfaceTool.new()
	st_bark_lod.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaves_lod = SurfaceTool.new()
	st_leaves_lod.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	match current_stage:
		GrowthStage.SAPLING:
			_build_sapling_lod(st_bark_lod, st_leaves_lod)
		GrowthStage.MEDIUM:
			_build_medium_tree_lod(st_bark_lod, st_leaves_lod)
		GrowthStage.MATURE:
			_build_mature_tree_lod(st_bark_lod, st_leaves_lod)
	
	st_bark_lod.generate_tangents()
	var final_lod_mesh: ArrayMesh = st_bark_lod.commit()
	final_lod_mesh = st_leaves_lod.commit(final_lod_mesh)
	final_lod_mesh.surface_set_material(0, get_bark_material())
	final_lod_mesh.surface_set_material(1, get_leaves_material())
	lod_mesh_instance.mesh = final_lod_mesh
	
	# Update Collision Interaksi & Fisika Pohon
	# Gunakan volume yang cukup lapang agar pohon kecil (Sapling) sangat mudah dibidik oleh raycast pemain
	var cylinder_col = CylinderShape3D.new()
	var col_h: float = maxf(height * 0.95, 2.5 * overall_scale)
	cylinder_col.height = col_h
	var min_radius: float = 0.85 * overall_scale if current_stage == GrowthStage.SAPLING else 1.05 * overall_scale
	cylinder_col.radius = maxf(base_radius * 2.2, min_radius)
	collision_shape.shape = cylinder_col
	collision_shape.position = Vector3(0, col_h * 0.5, 0)
	
	# Efek daun gugur hanya aktif saat sudah menjadi pohon besar
	if current_stage == GrowthStage.MATURE and enable_falling_leaves:
		_setup_falling_leaves(height)
	elif falling_leaves_particles != null and is_instance_valid(falling_leaves_particles):
		falling_leaves_particles.queue_free()
	
	# Terapkan parameter ayunan angin pada batang dan daun
	# Semakin besar pohon, semakin lambat ayunannya
	_apply_wind_sway_parameters(height)


## Menerapkan parameter ayunan angin pada batang dan daun
## Aturan fisika: Semakin besar pohon, semakin lambat mengayun
func _apply_wind_sway_parameters(height: float) -> void:
	var total_h: float = height * overall_scale
	var height_ratio: float = clampf((total_h - sapling_height_min) / maxf(mature_height_max - sapling_height_min, 0.01), 0.0, 1.0)
	
	# Kecepatan mengayun (sway_speed):
	# Pohon Muda (Sapling ~2m): Mengayun lincah dan cepat (~2.4 rad/s)
	# Pohon Sedang (Medium ~5.5m): Mengayun santai sedang (~1.5 rad/s)
	# Pohon Besar (Mature ~11m): Mengayun lambat dan berbobot (~0.72 rad/s)
	var speed: float = lerp(2.4, 0.72, height_ratio)
	
	# Amplitudo pergeseran (pohon tinggi menjangkau ayunan lebih lebar di pucuk)
	var amp: float = lerp(0.12, 0.52, height_ratio) * overall_scale
	
	if mesh_instance != null:
		mesh_instance.set_instance_shader_parameter("sway_speed", speed)
		mesh_instance.set_instance_shader_parameter("sway_amplitude", amp)
		mesh_instance.set_instance_shader_parameter("tree_height", total_h)
		mesh_instance.set_instance_shader_parameter("wilt_factor", wilt_factor)
	
	if lod_mesh_instance != null:
		lod_mesh_instance.set_instance_shader_parameter("sway_speed", speed)
		lod_mesh_instance.set_instance_shader_parameter("sway_amplitude", amp)
		lod_mesh_instance.set_instance_shader_parameter("tree_height", total_h)
		lod_mesh_instance.set_instance_shader_parameter("wilt_factor", wilt_factor)


## Generator kurva ranting/dahan meliuk luwes (S-curve, meander, gravitropism / phototropism)
func _create_twisty_branch_spine(
	origin: Vector3,
	dir: Vector3,
	length: float,
	seg_count: int,
	twist_amp: float,
	bow_factor: float
) -> Array[Vector3]:
	var spine: Array[Vector3] = []
	var fwd: Vector3 = dir.normalized()
	var ref: Vector3 = Vector3.UP if abs(fwd.y) < 0.9 else Vector3.RIGHT
	var side: Vector3 = fwd.cross(ref).normalized()
	var up: Vector3 = side.cross(fwd).normalized()
	
	var twist_phase: float = rng.randf_range(0.0, TAU)
	var twist_freq: float = rng.randf_range(1.15, 1.85)
	var side_sign: float = 1.0 if rng.randf() > 0.5 else -1.0
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var dist: float = t * length
		
		# Liukan ke samping (meander S-curve halus), 0 di pangkal
		var meander: float = sin(t * PI * twist_freq + twist_phase) * twist_amp * side_sign * sin(t * PI * 0.5)
		
		# Liukan vertikal: melengkung santai lalu ujung terangkat ke atas mencari cahaya
		var dip: float = -sin(t * PI * 0.8) * (bow_factor * 0.35)
		var lift: float = pow(t, 1.6) * (bow_factor * 0.72)
		var vertical_offset: Vector3 = up * (dip + lift)
		
		var pt: Vector3 = origin + fwd * dist + side * meander + vertical_offset
		spine.append(pt)
	
	return spine


# ==============================================================================
# 1. TAHAP POHON MUDA (SAPLING)
# Variasi tinggi 1.6-2.6m, batang ramping meliuk, 3-5 ranting kecil meliuk
# ==============================================================================
func _build_sapling(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> Dictionary:
	var height: float = rng.randf_range(sapling_height_min, sapling_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - sapling_height_min) / maxf(sapling_height_max - sapling_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.045, 0.075, height_ratio) * overall_scale # Ramping (lebih kecil dari ranting besar)
	var top_radius: float = 0.022 * overall_scale
	var seg_count: int = 6
	var radial_segs: int = 5
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	
	# Variasi liukan batang muda
	var lean_angle1: float = rng.randf_range(0.0, TAU)
	var lean_angle2: float = lean_angle1 + rng.randf_range(PI * 0.4, PI * 0.8)
	var lean_amount1: float = rng.randf_range(0.12, 0.28) * overall_scale
	var lean_amount2: float = rng.randf_range(0.06, 0.16) * overall_scale
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		var curve1: float = sin(t * PI * 0.9) * lean_amount1
		var curve2: float = sin(t * PI * 1.8) * lean_amount2
		var offset_x: float = cos(lean_angle1) * curve1 + cos(lean_angle2) * curve2
		var offset_z: float = sin(lean_angle1) * curve1 + sin(lean_angle2) * curve2
		
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(lerp(base_radius, top_radius, t))
	
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 1.2, true)
	
	# 3-5 ranting kecil meliuk
	var branch_count: int = rng.randi_range(3, 5)
	var leaf_points: Array[Vector3] = []
	
	for b in range(branch_count):
		var t_b: float = lerp(0.45, 0.85, float(b) / float(branch_count))
		var idx: int = clampi(int(round(t_b * float(seg_count))), 1, seg_count - 1)
		var origin: Vector3 = spine[idx]
		
		var angle: float = float(b) * 2.2 + rng.randf_range(-0.35, 0.35)
		var elev: float = rng.randf_range(deg_to_rad(35.0), deg_to_rad(60.0))
		var dir: Vector3 = Vector3(cos(angle) * cos(elev), sin(elev), sin(angle) * cos(elev)).normalized()
		
		var b_len: float = rng.randf_range(0.65, 1.1) * overall_scale
		var b_spine = _create_twisty_branch_spine(
			origin, dir, b_len, 3,
			rng.randf_range(0.08, 0.18) * overall_scale,
			rng.randf_range(0.06, 0.14) * overall_scale
		)
		var b_r0: float = 0.035 * overall_scale
		var b_radii: Array[float] = [b_r0, b_r0 * 0.7, 0.02 * overall_scale, 0.012 * overall_scale]
		_extrude_rmf_cylinder(st_bark, b_spine, b_radii, 4, 1.0, false)
		
		leaf_points.append(b_spine[2])
		leaf_points.append(b_spine[-1])
	
	# Daun di pucuk utama
	leaf_points.append(spine[-1] + Vector3(0, 0.1, 0))
	
	# Daun di ujung setiap ranting (3-5 kartu daun per titik)
	for pt in leaf_points:
		for _c in range(rng.randi_range(3, 5)):
			var card_pos = pt + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.1, 0.16), rng.randf_range(-0.16, 0.16))
			var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			_add_leaf_card(st_leaves, card_pos, rot, 0.7 * overall_scale, 0.7 * overall_scale)
	
	return { "height": height, "base_radius": base_radius }


# ==============================================================================
# 2. TAHAP POHON SEDANG (MEDIUM TREE)
# Variasi tinggi 4.2-6.8m, batang membengkok dengan potensi cabang batang, dahan meliuk lebat
# ==============================================================================
func _build_medium_tree(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> Dictionary:
	var height: float = rng.randf_range(medium_height_min, medium_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - medium_height_min) / maxf(medium_height_max - medium_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.18, 0.28, height_ratio) * overall_scale # Seukuran ranting pada pohon besar
	var top_radius: float = lerp(0.075, 0.11, height_ratio) * overall_scale
	var seg_count: int = 8
	var radial_segs: int = 6
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	
	# Batang membengkok dengan kurva alami
	var curve_dir1: float = rng.randf_range(0.0, TAU)
	var curve_dir2: float = curve_dir1 + rng.randf_range(PI * 0.4, PI * 0.8)
	var curve_intensity1: float = rng.randf_range(0.35, 0.65) * overall_scale
	var curve_intensity2: float = rng.randf_range(0.15, 0.35) * overall_scale
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		var curve1: float = sin(t * PI * 0.85) * curve_intensity1
		var curve2: float = sin(t * PI * 1.7) * curve_intensity2
		
		var offset_x: float = cos(curve_dir1) * curve1 + cos(curve_dir2) * curve2
		var offset_z: float = sin(curve_dir1) * curve1 + sin(curve_dir2) * curve2
		
		var root_flare: float = 1.0 + (1.0 - clampf(t * 3.5, 0.0, 1.0)) * 0.28
		var r: float = lerp(base_radius, top_radius, t) * root_flare
		
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(r)
	
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 0.85, true)
	
	var leaf_clusters: Array[Vector3] = []
	
	# Cabang batang pada pohon sedang (70% peluang memiliki cabang batang kokoh)
	var has_fork: bool = rng.randf() < 0.70
	if has_fork:
		var fork_t: float = rng.randf_range(0.42, 0.58)
		var fork_idx: int = clampi(int(round(fork_t * float(seg_count))), 2, seg_count - 2)
		var fork_orig: Vector3 = spine[fork_idx]
		
		var fork_angle: float = curve_dir1 + PI * rng.randf_range(0.45, 0.85) * (1.0 if rng.randf() > 0.5 else -1.0)
		var fork_elev: float = rng.randf_range(deg_to_rad(45.0), deg_to_rad(65.0))
		var fork_dir: Vector3 = Vector3(cos(fork_angle) * cos(fork_elev), sin(fork_elev), sin(fork_angle) * cos(fork_elev)).normalized()
		
		var fork_len: float = (height - fork_orig.y) * rng.randf_range(0.65, 0.85)
		var fork_spine = _create_twisty_branch_spine(
			fork_orig, fork_dir, fork_len, 4,
			rng.randf_range(0.25, 0.45) * overall_scale,
			rng.randf_range(0.2, 0.4) * overall_scale
		)
		var fork_r0: float = radii[fork_idx] * 0.72
		var fork_radii: Array[float] = [fork_r0, fork_r0 * 0.7, 0.07 * overall_scale, 0.045 * overall_scale, 0.025 * overall_scale]
		_extrude_rmf_cylinder(st_bark, fork_spine, fork_radii, 5, 0.8, false)
		
		leaf_clusters.append(fork_spine[2])
		leaf_clusters.append(fork_spine[-1])
	
	# 4-6 cabang sedang meliuk
	var branch_count: int = rng.randi_range(4, 6)
	var base_azimuth: float = rng.randf_range(0.0, TAU)
	
	for b in range(branch_count):
		var t_b: float = lerp(0.38, 0.84, float(b) / float(branch_count - 1))
		var idx: int = clampi(int(round(t_b * float(seg_count))), 1, seg_count - 1)
		var origin: Vector3 = spine[idx]
		
		var angle: float = base_azimuth + float(b) * 2.3999632 + rng.randf_range(-0.3, 0.3)
		var elev: float = rng.randf_range(deg_to_rad(30.0), deg_to_rad(54.0))
		var dir: Vector3 = Vector3(cos(angle) * cos(elev), sin(elev), sin(angle) * cos(elev)).normalized()
		
		var b_len: float = rng.randf_range(1.8, 2.9) * overall_scale
		var b_spine = _create_twisty_branch_spine(
			origin, dir, b_len, 4,
			rng.randf_range(0.2, 0.42) * overall_scale,
			rng.randf_range(0.18, 0.35) * overall_scale
		)
		
		var b_r0: float = radii[idx] * 0.50
		var b_radii: Array[float] = [b_r0, b_r0 * 0.75, 0.065 * overall_scale, 0.045 * overall_scale, 0.025 * overall_scale]
		_extrude_rmf_cylinder(st_bark, b_spine, b_radii, 5, 0.8, false)
		
		leaf_clusters.append(b_spine[2])
		leaf_clusters.append(b_spine[-1])
		
		# 1-2 sub-ranting pada cabang sedang
		if rng.randf() < 0.75:
			var sub_orig = b_spine[2]
			var sub_angle = angle + rng.randf_range(0.7, 1.2) * (1.0 if b % 2 == 0 else -1.0)
			var sub_elev = rng.randf_range(deg_to_rad(35.0), deg_to_rad(60.0))
			var sub_dir = Vector3(cos(sub_angle) * cos(sub_elev), sin(sub_elev), sin(sub_angle) * cos(sub_elev)).normalized()
			var sub_len = b_len * rng.randf_range(0.4, 0.6)
			var sub_spine = _create_twisty_branch_spine(sub_orig, sub_dir, sub_len, 3, 0.18 * overall_scale, 0.15 * overall_scale)
			var sub_radii: Array[float] = [0.05 * overall_scale, 0.035 * overall_scale, 0.02 * overall_scale, 0.012 * overall_scale]
			_extrude_rmf_cylinder(st_bark, sub_spine, sub_radii, 4, 0.85, false)
			leaf_clusters.append(sub_spine[-1])
	
	leaf_clusters.append(spine[-2])
	leaf_clusters.append(spine[-1] + Vector3(0, 0.2, 0))
	
	# Daun lumayan lebat di setiap dahan & puncak
	for center in leaf_clusters:
		for _c in range(rng.randi_range(8, 12)):
			var offset = Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.35, 0.4), rng.randf_range(-0.45, 0.45)) * 1.15 * overall_scale
			var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.55, 0.55))
			_add_leaf_card(st_leaves, center + offset, rot, 1.05 * overall_scale, 1.05 * overall_scale)
	
	return { "height": height, "base_radius": base_radius }


# ==============================================================================
# 3. TAHAP POHON BESAR (MATURE TREE)
# Variasi tinggi 8.5-14.0m, batang membengkok megah, CABANG BATANG kokoh,
# dahan & sub-ranting meliuk sangat lebat, kanopi super rimbun
# ==============================================================================
func _build_mature_tree(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> Dictionary:
	var height: float = rng.randf_range(mature_height_min, mature_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - mature_height_min) / maxf(mature_height_max - mature_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.44, 0.65, height_ratio) * overall_scale
	var top_radius: float = lerp(0.15, 0.22, height_ratio) * overall_scale
	var seg_count: int = 10
	var radial_segs: int = 8
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	
	# Variasi batang membengkok (crooked trunk) dengan 2 arah liukan
	var bend_dir1: float = rng.randf_range(0.0, TAU)
	var bend_dir2: float = bend_dir1 + rng.randf_range(PI * 0.45, PI * 0.85)
	var crook_intensity1: float = rng.randf_range(0.45, 0.95) * overall_scale
	var crook_intensity2: float = rng.randf_range(0.25, 0.60) * overall_scale
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		
		# Lengkungan ganda pada batang (S-curve alami dan liukan batang kokoh)
		var curve1: float = sin(t * PI * 0.8) * crook_intensity1
		var curve2: float = sin(t * PI * 1.6) * crook_intensity2
		
		var offset_x: float = cos(bend_dir1) * curve1 + cos(bend_dir2) * curve2
		var offset_z: float = sin(bend_dir1) * curve1 + sin(bend_dir2) * curve2
		
		var root_flare: float = 1.0 + (1.0 - clampf(t * 3.5, 0.0, 1.0)) * 0.38
		var r: float = lerp(base_radius, top_radius, t) * root_flare
		
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(r)
	
	# Ekstrusi batang utama
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 0.72, true)
	
	var canopy_points: Array[Vector3] = []
	
	# =========================================================================
	# FITUR UTAMA: CABANG BATANG (FORKED TRUNK / CO-DOMINANT STEM)
	# Batang bercabang menjadi batang pokok kedua (dan ketiga) yang tebal & meliuk
	# =========================================================================
	var has_fork: bool = rng.randf() < 0.88 # 88% kemungkinan memiliki cabang batang
	var fork_count: int = 1 if has_fork else 0
	if has_fork and rng.randf() < 0.38:
		fork_count = 2 # 38% memiliki 2 cabang batang pokok
	
	for f in range(fork_count):
		var fork_t: float = lerp(0.36, 0.56, float(f) / float(maxi(fork_count, 1)) + rng.randf_range(-0.05, 0.05))
		var fork_idx: int = clampi(int(round(fork_t * float(seg_count))), 2, seg_count - 3)
		var fork_origin: Vector3 = spine[fork_idx]
		
		var fork_azimuth: float = bend_dir1 + PI * rng.randf_range(0.4, 0.85) * (1.0 if f == 0 else -1.0)
		var fork_elevation: float = rng.randf_range(deg_to_rad(50.0), deg_to_rad(70.0))
		var fork_dir: Vector3 = Vector3(
			cos(fork_azimuth) * cos(fork_elevation),
			sin(fork_elevation),
			sin(fork_azimuth) * cos(fork_elevation)
		).normalized()
		
		var remaining_h: float = height - fork_origin.y
		var fork_length: float = remaining_h * rng.randf_range(0.72, 0.92)
		var fork_base_r: float = radii[fork_idx] * rng.randf_range(0.68, 0.82) # Batang tebal seukuran batang utama
		var fork_tip_r: float = 0.12 * overall_scale
		
		# Buat spine cabang batang meliuk (6 segmen)
		var fork_seg_count: int = 6
		var fork_spine = _create_twisty_branch_spine(
			fork_origin,
			fork_dir,
			fork_length,
			fork_seg_count,
			rng.randf_range(0.4, 0.8) * overall_scale,
			rng.randf_range(0.3, 0.6) * overall_scale
		)
		
		var fork_radii: Array[float] = []
		for fi in range(fork_seg_count + 1):
			var ft: float = float(fi) / float(fork_seg_count)
			fork_radii.append(lerp(fork_base_r, fork_tip_r, pow(ft, 0.85)))
		
		_extrude_rmf_cylinder(st_bark, fork_spine, fork_radii, 7, 0.75, false)
		
		# Daun di pucuk cabang batang
		canopy_points.append(fork_spine[-1])
		canopy_points.append(fork_spine[-2])
		
		# Cabang batang juga menumbuhkan ranting-ranting meliuk sendiri!
		var fork_branches_count: int = rng.randi_range(2, 4)
		for fb in range(fork_branches_count):
			var fb_t: float = lerp(0.35, 0.85, float(fb) / float(fork_branches_count))
			var fb_idx: int = clampi(int(round(fb_t * float(fork_seg_count))), 1, fork_seg_count - 1)
			var fb_origin: Vector3 = fork_spine[fb_idx]
			
			var fb_angle: float = fork_azimuth + rng.randf_range(0.8, 1.8) * (1.0 if fb % 2 == 0 else -1.0)
			var fb_elev: float = rng.randf_range(deg_to_rad(30.0), deg_to_rad(55.0))
			var fb_dir: Vector3 = Vector3(cos(fb_angle) * cos(fb_elev), sin(fb_elev), sin(fb_angle) * cos(fb_elev)).normalized()
			
			var fb_len: float = rng.randf_range(2.0, 3.4) * overall_scale
			var fb_spine = _create_twisty_branch_spine(
				fb_origin, fb_dir, fb_len, 4,
				rng.randf_range(0.25, 0.5) * overall_scale,
				rng.randf_range(0.2, 0.4) * overall_scale
			)
			var fb_radii: Array[float] = [
				fork_radii[fb_idx] * 0.48,
				fork_radii[fb_idx] * 0.35,
				0.09 * overall_scale,
				0.06 * overall_scale,
				0.035 * overall_scale
			]
			_extrude_rmf_cylinder(st_bark, fb_spine, fb_radii, 5, 0.85, false)
			
			canopy_points.append(fb_spine[2])
			canopy_points.append(fb_spine[-1])
	
	# =========================================================================
	# DAHAN & RANTING UTAMA POHON BESAR (LEBIH BERCABANG & LEBIH MELIUK)
	# =========================================================================
	var branch_count: int = rng.randi_range(5, 8)
	var golden_angle: float = 2.3999632
	var base_azimuth: float = rng.randf_range(0.0, TAU)
	
	for b in range(branch_count):
		var t_branch: float = lerp(0.42, 0.88, float(b) / float(branch_count - 1))
		var idx: int = clampi(int(round(t_branch * float(seg_count))), 1, seg_count - 1)
		var origin: Vector3 = spine[idx]
		
		var azimuth: float = base_azimuth + float(b) * golden_angle + rng.randf_range(-0.35, 0.35)
		var elevation: float = rng.randf_range(deg_to_rad(28.0), deg_to_rad(58.0))
		var dir: Vector3 = Vector3(
			cos(azimuth) * cos(elevation),
			sin(elevation),
			sin(azimuth) * cos(elevation)
		).normalized()
		
		var b_len: float = rng.randf_range(3.2, 4.8) * overall_scale * (1.1 - t_branch * 0.22)
		var b_twist_amp: float = rng.randf_range(0.35, 0.75) * overall_scale
		var b_bow: float = rng.randf_range(0.3, 0.65) * overall_scale
		
		# 5 segmen untuk lekukan liuk yang luwes dan dinamis
		var b_spine = _create_twisty_branch_spine(origin, dir, b_len, 5, b_twist_amp, b_bow)
		
		var b_base_r: float = radii[idx] * 0.52
		var b_radii: Array[float] = [
			b_base_r,
			b_base_r * 0.78,
			0.14 * overall_scale,
			0.10 * overall_scale,
			0.065 * overall_scale,
			0.04 * overall_scale
		]
		_extrude_rmf_cylinder(st_bark, b_spine, b_radii, 6, 0.85, false)
		
		canopy_points.append(b_spine[2])
		canopy_points.append(b_spine[3])
		canopy_points.append(b_spine[4])
		canopy_points.append(b_spine[5])
		
		# Ranting Sekunder & Sub-ranting (Lebih Bercabang)
		var sub_count: int = rng.randi_range(2, 3)
		for s in range(sub_count):
			var sub_idx: int = 2 if s == 0 else (3 if s == 1 else 4)
			var sub_orig: Vector3 = b_spine[sub_idx]
			
			var sub_angle_offset: float = rng.randf_range(0.65, 1.25) * (1.0 if s % 2 == 0 else -1.0)
			var sub_dir: Vector3 = dir.rotated(Vector3.UP, sub_angle_offset)
			sub_dir.y += rng.randf_range(0.2, 0.5)
			sub_dir = sub_dir.normalized()
			
			var sub_len: float = b_len * rng.randf_range(0.45, 0.68)
			var sub_spine = _create_twisty_branch_spine(
				sub_orig, sub_dir, sub_len, 4,
				rng.randf_range(0.2, 0.45) * overall_scale,
				rng.randf_range(0.15, 0.35) * overall_scale
			)
			
			var sub_radii: Array[float] = [
				0.10 * overall_scale,
				0.075 * overall_scale,
				0.05 * overall_scale,
				0.035 * overall_scale,
				0.02 * overall_scale
			]
			_extrude_rmf_cylinder(st_bark, sub_spine, sub_radii, 5, 0.8, false)
			
			canopy_points.append(sub_spine[2])
			canopy_points.append(sub_spine[-1])
			
			# Mini-twig di ujung sub-ranting
			if rng.randf() < 0.6:
				var twig_orig = sub_spine[3]
				var twig_dir = sub_dir.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8)).normalized()
				twig_dir.y += 0.3
				twig_dir = twig_dir.normalized()
				var twig_len = sub_len * 0.4
				var twig_tip = twig_orig + twig_dir * twig_len
				var twig_spine: Array[Vector3] = [twig_orig, (twig_orig + twig_tip) * 0.5, twig_tip]
				var twig_radii: Array[float] = [0.035 * overall_scale, 0.022 * overall_scale, 0.012 * overall_scale]
				_extrude_rmf_cylinder(st_bark, twig_spine, twig_radii, 4, 0.9, false)
				canopy_points.append(twig_tip)
	
	# Puncak mahkota pohon utama
	canopy_points.append(spine[-3])
	canopy_points.append(spine[-2])
	canopy_points.append(spine[-1] + Vector3(0, 0.3, 0))
	canopy_points.append(spine[-1] + Vector3(0, 0.9, 0))
	
	# Bangun kanopi daun rimbun
	_build_super_dense_canopy(st_leaves, canopy_points, spine[-1], height, overall_scale)
	
	return { "height": height, "base_radius": base_radius }


# ==============================================================================
# PEMBANGUN KANOPI SUPER RIMBUN (DENSE VOLUMETRIC CANOPY)
# ==============================================================================
func _build_super_dense_canopy(
	st_leaves: SurfaceTool,
	anchor_points: Array[Vector3],
	crown_top: Vector3,
	tree_height: float,
	s_factor: float
) -> void:
	for pt in anchor_points:
		var cluster_card_count: int = rng.randi_range(6, 9)
		var cluster_radius: float = rng.randf_range(1.1, 1.45) * s_factor
		_generate_leaf_sphere(st_leaves, pt, cluster_radius, cluster_card_count, s_factor)
	
	# Kubah Dedaunan Mahkota (Crown Dome)
	var dome_center = crown_top + Vector3(0, -0.2, 0)
	var height_ratio: float = clampf((tree_height / s_factor - mature_height_min) / maxf(mature_height_max - mature_height_min, 0.01), 0.0, 1.0)
	var dome_radius_x: float = lerp(3.5, 4.8, height_ratio) * s_factor
	var dome_radius_y: float = lerp(2.6, 3.8, height_ratio) * s_factor
	var dome_radius_z: float = lerp(3.5, 4.8, height_ratio) * s_factor
	
	var shell_card_count: int = rng.randi_range(int(lerp(65, 95, height_ratio)), int(lerp(85, 115, height_ratio)))
	
	for _i in range(shell_card_count):
		var u = rng.randf()
		var v = rng.randf()
		var theta = u * TAU
		var phi = acos(2.0 * v - 1.0)
		
		var rad_dist = pow(rng.randf(), 0.5)
		var lx = sin(phi) * cos(theta) * dome_radius_x * rad_dist
		var ly = abs(cos(phi)) * dome_radius_y * rad_dist + rng.randf_range(-0.35, 0.35)
		var lz = sin(phi) * sin(theta) * dome_radius_z * rad_dist
		
		var card_pos = dome_center + Vector3(lx, ly, lz)
		var card_w: float = rng.randf_range(1.2, 1.6) * s_factor
		var card_h: float = card_w * rng.randf_range(0.9, 1.15)
		
		var rot_basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * \
						Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6)) * \
						Basis(Vector3.FORWARD, rng.randf_range(-0.4, 0.4))
		
		_add_leaf_card(st_leaves, card_pos, rot_basis, card_w, card_h)


func _generate_leaf_sphere(
	st_leaves: SurfaceTool,
	center: Vector3,
	radius: float,
	count: int,
	s_factor: float
) -> void:
	for _c in range(count):
		var offset = Vector3(
			rng.randf_range(-0.45, 0.45),
			rng.randf_range(-0.35, 0.45),
			rng.randf_range(-0.45, 0.45)
		) * radius
		
		var card_pos = center + offset
		var card_w = rng.randf_range(1.1, 1.45) * s_factor
		var card_h = card_w * rng.randf_range(0.85, 1.15)
		
		var rot_basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * \
						Basis(Vector3.RIGHT, rng.randf_range(-0.55, 0.55)) * \
						Basis(Vector3.FORWARD, rng.randf_range(-0.45, 0.45))
		
		_add_leaf_card(st_leaves, card_pos, rot_basis, card_w, card_h)


func _add_leaf_card(st: SurfaceTool, center: Vector3, rot_basis: Basis, width: float, height: float) -> void:
	var half_w = width * 0.5
	var half_h = height * 0.5
	
	var r = rot_basis.x * half_w
	var u = rot_basis.y * half_h
	
	var v0 = center - r - u
	var v1 = center + r - u
	var v2 = center + r + u
	var v3 = center - r + u
	
	var normal: Vector3 = rot_basis.z.normalized()
	
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(v0)
	
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(v1)
	
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(v2)
	
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(v0)
	
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(v2)
	
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(v3)


# ==============================================================================
# SISTEM LEVEL OF DETAIL (FAR LOD - VERSI GEOMETRI SUPER RINGAN)
# Dibuat khusus untuk pohon di kejauhan (24m - 75m)
# Mengurangi poligon & overdraw ~90% agar tidak menyebabkan lag saat banyak pohon
# ==============================================================================

func _build_sapling_lod(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> void:
	var height: float = rng.randf_range(sapling_height_min, sapling_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - sapling_height_min) / maxf(sapling_height_max - sapling_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.045, 0.075, height_ratio) * overall_scale
	var top_radius: float = 0.022 * overall_scale
	var seg_count: int = 4
	var radial_segs: int = 4
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	var lean_angle1: float = rng.randf_range(0.0, TAU)
	var lean_amount1: float = rng.randf_range(0.12, 0.28) * overall_scale
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		var curve1: float = sin(t * PI * 0.9) * lean_amount1
		var offset_x: float = cos(lean_angle1) * curve1
		var offset_z: float = sin(lean_angle1) * curve1
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(lerp(base_radius, top_radius, t))
	
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 1.2, true)
	
	for _c in range(4):
		var card_pos = spine[-1] + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.15, 0.2), rng.randf_range(-0.25, 0.25))
		var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
		_add_leaf_card(st_leaves, card_pos, rot, 1.2 * overall_scale, 1.2 * overall_scale)


func _build_medium_tree_lod(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> void:
	var height: float = rng.randf_range(medium_height_min, medium_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - medium_height_min) / maxf(medium_height_max - medium_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.18, 0.28, height_ratio) * overall_scale
	var top_radius: float = lerp(0.075, 0.11, height_ratio) * overall_scale
	var seg_count: int = 5
	var radial_segs: int = 4
	
	var curve_dir1: float = rng.randf_range(0.0, TAU)
	var curve_intensity1: float = rng.randf_range(0.35, 0.65) * overall_scale
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		var curve1: float = sin(t * PI * 0.85) * curve_intensity1
		var offset_x: float = cos(curve_dir1) * curve1
		var offset_z: float = sin(curve_dir1) * curve1
		var root_flare: float = 1.0 + (1.0 - clampf(t * 3.5, 0.0, 1.0)) * 0.28
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(lerp(base_radius, top_radius, t) * root_flare)
	
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 0.85, true)
	
	var leaf_clusters: Array[Vector3] = []
	
	for b in range(3):
		var t_b: float = lerp(0.45, 0.82, float(b) / 2.0)
		var idx: int = clampi(int(round(t_b * float(seg_count))), 1, seg_count - 1)
		var origin: Vector3 = spine[idx]
		var angle: float = float(b) * 2.3999632
		var elev: float = deg_to_rad(42.0)
		var dir: Vector3 = Vector3(cos(angle) * cos(elev), sin(elev), sin(angle) * cos(elev)).normalized()
		var b_len: float = 2.2 * overall_scale
		var tip: Vector3 = origin + dir * b_len
		var b_spine: Array[Vector3] = [origin, (origin + tip) * 0.5, tip]
		var b_radii: Array[float] = [radii[idx] * 0.5, radii[idx] * 0.3, 0.04 * overall_scale]
		_extrude_rmf_cylinder(st_bark, b_spine, b_radii, 4, 0.8, false)
		leaf_clusters.append(tip)
	
	leaf_clusters.append(spine[-1] + Vector3(0, 0.2, 0))
	
	for center in leaf_clusters:
		for _c in range(3):
			var offset: Vector3 = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.4), rng.randf_range(-0.5, 0.5)) * overall_scale
			var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			_add_leaf_card(st_leaves, center + offset, rot, 2.0 * overall_scale, 1.9 * overall_scale)


func _build_mature_tree_lod(st_bark: SurfaceTool, st_leaves: SurfaceTool) -> void:
	var height: float = rng.randf_range(mature_height_min, mature_height_max) * overall_scale
	var height_ratio: float = clampf((height / overall_scale - mature_height_min) / maxf(mature_height_max - mature_height_min, 0.01), 0.0, 1.0)
	var base_radius: float = lerp(0.44, 0.65, height_ratio) * overall_scale
	var top_radius: float = lerp(0.15, 0.22, height_ratio) * overall_scale
	
	var seg_count: int = 5
	var radial_segs: int = 4
	
	var bend_dir1: float = rng.randf_range(0.0, TAU)
	var bend_dir2: float = bend_dir1 + rng.randf_range(PI * 0.45, PI * 0.85)
	var crook_intensity1: float = rng.randf_range(0.45, 0.95) * overall_scale
	var crook_intensity2: float = rng.randf_range(0.25, 0.60) * overall_scale
	
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	
	for i in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var y: float = t * height
		var curve1: float = sin(t * PI * 0.8) * crook_intensity1
		var curve2: float = sin(t * PI * 1.6) * crook_intensity2
		var offset_x: float = cos(bend_dir1) * curve1 + cos(bend_dir2) * curve2
		var offset_z: float = sin(bend_dir1) * curve1 + sin(bend_dir2) * curve2
		var root_flare: float = 1.0 + (1.0 - clampf(t * 3.5, 0.0, 1.0)) * 0.38
		spine.append(Vector3(offset_x, y, offset_z))
		radii.append(lerp(base_radius, top_radius, t) * root_flare)
	
	_extrude_rmf_cylinder(st_bark, spine, radii, radial_segs, 0.72, true)
	
	var canopy_centers: Array[Vector3] = []
	
	var has_fork: bool = rng.randf() < 0.88
	if has_fork:
		var fork_t: float = 0.48
		var fork_idx: int = clampi(int(round(fork_t * float(seg_count))), 1, seg_count - 1)
		var fork_origin: Vector3 = spine[fork_idx]
		var fork_azimuth: float = bend_dir1 + PI * 0.65
		var fork_elevation: float = deg_to_rad(56.0)
		var fork_dir: Vector3 = Vector3(
			cos(fork_azimuth) * cos(fork_elevation),
			sin(fork_elevation),
			sin(fork_azimuth) * cos(fork_elevation)
		).normalized()
		var fork_length: float = (height - fork_origin.y) * 0.82
		var fork_tip: Vector3 = fork_origin + fork_dir * fork_length
		var fork_spine: Array[Vector3] = [fork_origin, (fork_origin + fork_tip) * 0.5, fork_tip]
		var fork_radii: Array[float] = [radii[fork_idx] * 0.68, radii[fork_idx] * 0.42, 0.12 * overall_scale]
		_extrude_rmf_cylinder(st_bark, fork_spine, fork_radii, 4, 0.8, false)
		canopy_centers.append(fork_tip)
	
	var branch_count: int = 4
	for b in range(branch_count):
		var t_b: float = lerp(0.45, 0.88, float(b) / float(branch_count - 1))
		var idx: int = clampi(int(round(t_b * float(seg_count))), 1, seg_count - 1)
		var origin: Vector3 = spine[idx]
		var azimuth: float = float(b) * 2.3999632 + rng.randf_range(-0.2, 0.2)
		var elevation: float = deg_to_rad(38.0)
		var dir: Vector3 = Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation)).normalized()
		var b_len: float = 3.6 * overall_scale
		var tip: Vector3 = origin + dir * b_len + Vector3(0, 0.4, 0) * overall_scale
		var b_spine: Array[Vector3] = [origin, (origin + tip) * 0.5, tip]
		var b_radii: Array[float] = [radii[idx] * 0.48, radii[idx] * 0.28, 0.05 * overall_scale]
		_extrude_rmf_cylinder(st_bark, b_spine, b_radii, 4, 0.85, false)
		canopy_centers.append(tip)
	
	canopy_centers.append(spine[-1] + Vector3(0, 0.6, 0))
	
	for center in canopy_centers:
		for _c in range(3):
			var offset: Vector3 = Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.5, 0.6), rng.randf_range(-0.7, 0.7)) * overall_scale
			var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			_add_leaf_card(st_leaves, center + offset, rot, 2.5 * overall_scale, 2.3 * overall_scale)
	
	for _c in range(8):
		var dome_offset = Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(-0.6, 1.4), rng.randf_range(-2.2, 2.2)) * overall_scale
		var rot = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6))
		_add_leaf_card(st_leaves, spine[-1] + dome_offset, rot, 2.8 * overall_scale, 2.6 * overall_scale)


# ==============================================================================
# EKSTRUSI SILINDER ROTATION-MINIMIZING FRAME (RMF) + SEAMLESS UV
# ==============================================================================
func _extrude_rmf_cylinder(
	st: SurfaceTool,
	spine: Array[Vector3],
	radii: Array[float],
	radial_segs: int,
	v_tile_factor: float,
	cap_bottom: bool
) -> void:
	var seg_count: int = spine.size()
	if seg_count < 2:
		return
	
	var ring_verts: Array = []
	var ring_norms: Array = []
	var ring_uvs: Array = []
	var cum_dist: float = 0.0
	
	var t0 = (spine[1] - spine[0]).normalized()
	var initial_ref = Vector3.RIGHT if abs(t0.x) < 0.8 else Vector3.FORWARD
	var cur_right = (initial_ref - t0 * t0.dot(initial_ref)).normalized()
	
	for i in range(seg_count):
		var p = spine[i]
		if i > 0:
			cum_dist += spine[i].distance_to(spine[i - 1])
		
		var fwd: Vector3
		if i == 0:
			fwd = (spine[1] - spine[0]).normalized()
		elif i == seg_count - 1:
			fwd = (spine[i] - spine[i - 1]).normalized()
		else:
			fwd = (spine[i + 1] - spine[i - 1]).normalized()
		
		var proj = cur_right - fwd * fwd.dot(cur_right)
		cur_right = proj.normalized() if proj.length_squared() > 0.0001 else Vector3.RIGHT
		var cur_up = fwd.cross(cur_right).normalized()
		
		var ring: Array[Vector3] = []
		var norms: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		var r = radii[i]
		var v_coord = cum_dist * v_tile_factor
		
		for j in range(radial_segs + 1):
			var u_coord = float(j) / float(radial_segs)
			var angle = (float(j % radial_segs) / float(radial_segs)) * TAU
			var radial_dir = (cur_right * cos(angle) + cur_up * sin(angle)).normalized()
			
			ring.append(p + radial_dir * r)
			norms.append(radial_dir)
			uvs.append(Vector2(u_coord, v_coord))
		
		ring_verts.append(ring)
		ring_norms.append(norms)
		ring_uvs.append(uvs)
	
	for i in range(seg_count - 1):
		var ringA: Array = ring_verts[i]
		var ringB: Array = ring_verts[i + 1]
		var normA: Array = ring_norms[i]
		var normB: Array = ring_norms[i + 1]
		var uvA: Array = ring_uvs[i]
		var uvB: Array = ring_uvs[i + 1]
		
		for j in range(radial_segs):
			var v0 = ringA[j]
			var v1 = ringA[j + 1]
			var v2 = ringB[j + 1]
			var v3 = ringB[j]
			
			var n0 = normA[j]
			var n1 = normA[j + 1]
			var n2 = normB[j + 1]
			var n3 = normB[j]
			
			var u0 = uvA[j]
			var u1 = uvA[j + 1]
			var u2 = uvB[j + 1]
			var u3 = uvB[j]
			
			st.set_normal(n0); st.set_uv(u0); st.add_vertex(v0)
			st.set_normal(n2); st.set_uv(u2); st.add_vertex(v2)
			st.set_normal(n1); st.set_uv(u1); st.add_vertex(v1)
			
			st.set_normal(n0); st.set_uv(u0); st.add_vertex(v0)
			st.set_normal(n3); st.set_uv(u3); st.add_vertex(v3)
			st.set_normal(n2); st.set_uv(u2); st.add_vertex(v2)
	
	if cap_bottom and seg_count > 0:
		var center_bot = spine[0]
		var ring0: Array = ring_verts[0]
		var uv_center = Vector2(0.5, 0.5)
		var down_norm = Vector3.DOWN
		for j in range(radial_segs):
			var v_a = ring0[j]
			var v_b = ring0[j + 1]
			st.set_normal(down_norm); st.set_uv(uv_center); st.add_vertex(center_bot)
			st.set_normal(down_norm); st.set_uv(ring_uvs[0][j]); st.add_vertex(v_a)
			st.set_normal(down_norm); st.set_uv(ring_uvs[0][j + 1]); st.add_vertex(v_b)


# ==============================================================================
# SISTEM DAUN GUGUR (SANTAI & LAMBAT - DESPAWN SAAT MENYENTUH TANAH)
# ==============================================================================
func _setup_falling_leaves(tree_height: float) -> void:
	if falling_leaves_particles != null and is_instance_valid(falling_leaves_particles):
		falling_leaves_particles.queue_free()
	
	falling_leaves_particles = CPUParticles3D.new()
	falling_leaves_particles.name = "FallingLeaves"
	falling_leaves_particles.visibility_range_end = 25.0
	falling_leaves_particles.visibility_range_end_margin = 5.0
	falling_leaves_particles.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(falling_leaves_particles)
	
	var canopy_y: float = tree_height * 0.76
	falling_leaves_particles.position = Vector3(0, canopy_y, 0)
	
	falling_leaves_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var spread: float = lerp(3.2, 4.6, clampf((tree_height / overall_scale - mature_height_min) / maxf(mature_height_max - mature_height_min, 0.01), 0.0, 1.0)) * overall_scale
	falling_leaves_particles.emission_box_extents = Vector3(spread, 1.0, spread)
	
	falling_leaves_particles.amount = 3
	falling_leaves_particles.lifetime = 8.0
	falling_leaves_particles.speed_scale = 0.85
	falling_leaves_particles.explosiveness = 0.0
	falling_leaves_particles.randomness = 0.85
	
	falling_leaves_particles.gravity = Vector3(0.22, -0.92, 0.18)
	falling_leaves_particles.initial_velocity_min = 0.1
	falling_leaves_particles.initial_velocity_max = 0.35
	falling_leaves_particles.direction = Vector3(1.0, -0.15, 0.5)
	
	falling_leaves_particles.tangential_accel_min = -0.6
	falling_leaves_particles.tangential_accel_max = 0.6
	falling_leaves_particles.angular_velocity_min = -1.8
	falling_leaves_particles.angular_velocity_max = 1.8
	falling_leaves_particles.angle_min = 0.0
	falling_leaves_particles.angle_max = 360.0
	
	var leaf_mesh = QuadMesh.new()
	leaf_mesh.size = Vector2(0.16, 0.16)
	
	var leaf_particle_mat = StandardMaterial3D.new()
	leaf_particle_mat.albedo_color = Color(0.42, 0.68, 0.22)
	leaf_particle_mat.roughness = 0.85
	leaf_particle_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mesh.material = leaf_particle_mat
	
	falling_leaves_particles.mesh = leaf_mesh


func play_growth_animation() -> void:
	scale = Vector3(0.01, 0.01, 0.01)
	var tween = create_tween().set_parallel(false)
	
	tween.tween_property(self, "scale", Vector3(1.04, 1.10, 1.04), 0.85)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)
	
	tween.tween_property(self, "scale", Vector3(1.0, 1.0, 1.0), 0.3)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_IN_OUT)
