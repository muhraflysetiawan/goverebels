class_name PlantedSeed
extends StaticBody3D

## Objek Benih Tertanam (Tahap Bibit)
## Memiliki siklus perawatan terstruktur:
## 1. Ditanam -> Butuh Pupuk (Batas 60 detik).
## 2. Diberi Pupuk -> Wajib disiram air (Batas 30 detik).
## 3. Disiram -> Cooldown masa tumbuh 2 menit (120 detik) dengan loading bulat hijau.
## 4. Setelah Cooldown -> Butuh Pupuk kedua (Batas 60 detik).
## 5. Diberi Pupuk -> Wajib disiram air (Batas 30 detik).
## 6. Disiram -> Tumbuh menjadi Pohon Muda (Sapling).
## Jika gagal memenuhi batas waktu -> Layu (melengkung ke bawah & cokelat), harus ditebang kapak.

const TREE_SCENE = preload("res://scenes/ProceduralTree.tscn")
const SHADER_CIRCULAR_PROGRESS = preload("res://shaders/circular_progress.gdshader")

enum CareState {
	NEEDS_FERTILIZER, # Menunggu pupuk (batas 60s)
	NEEDS_WATER,      # Menunggu siram air (batas 30s)
	COOLDOWN,         # Cooldown 2 menit (120s)
	WILTED            # Layu / mati (ditebang kapak)
}

@onready var label_3d: Label3D = $Label3D
@onready var seed_mesh: MeshInstance3D = $SeedMesh
@onready var soil_mound: MeshInstance3D = $SoilMound
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var base_seed_scale: Vector3 = Vector3.ONE

# Komponen Indikator Progress Bulat Hijau (Loading Bulat)
var progress_indicator: Node3D
var progress_mesh: MeshInstance3D
var progress_material: ShaderMaterial
var progress_time_label: Label3D

# State Perawatan
var care_state: CareState = CareState.NEEDS_FERTILIZER
var state_before_wilt: CareState = CareState.NEEDS_FERTILIZER
var fertilizer_count: int = 0
const FERTILIZER_NEEDED: int = 2
var state_timer: float = 60.0 # Batas pupuk awal 60 detik
var state_duration: float = 60.0
var is_chopped: bool = false
var wilt_anim_progress: float = 0.0

# Material kecambah bibit
var seed_material: StandardMaterial3D

# Warna Indikator Status
const COLOR_COOLDOWN = Color(0.25, 0.95, 0.35, 1.0) # Hijau zamrud
const COLOR_FERTILIZER = Color(0.96, 0.72, 0.15, 1.0) # Kuning/Emas
const COLOR_WATER = Color(0.2, 0.78, 1.0, 1.0) # Biru air
const COLOR_WILTED = Color(0.88, 0.22, 0.22, 1.0) # Merah layu


func _ready() -> void:
	add_to_group("planted_seeds")
	
	if seed_mesh:
		base_seed_scale = seed_mesh.scale
		seed_material = StandardMaterial3D.new()
		seed_material.albedo_color = Color(0.38, 0.75, 0.28) # Hijau tunas segar
		seed_material.roughness = 0.5
		seed_mesh.material_override = seed_material
	
	_setup_circular_progress_indicator()
	
	# Animasi pop-in saat pertama kali benih ditanam
	scale = Vector3(0.05, 0.05, 0.05)
	var tween = create_tween()
	tween.tween_property(self, "scale", Vector3.ONE, 0.25)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)
	
	_update_ui_state()


## Menyiapkan indikator loading bulat di atas benih
func _setup_circular_progress_indicator() -> void:
	progress_indicator = Node3D.new()
	progress_indicator.name = "GrowthProgressIndicator"
	add_child(progress_indicator)
	progress_indicator.position = Vector3(0, 0.48, 0)
	
	progress_mesh = MeshInstance3D.new()
	progress_mesh.name = "CircularProgressMesh"
	var quad = QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	progress_mesh.mesh = quad
	
	progress_material = ShaderMaterial.new()
	progress_material.shader = SHADER_CIRCULAR_PROGRESS
	progress_material.set_shader_parameter("fill_color", COLOR_FERTILIZER)
	progress_material.set_shader_parameter("progress", 1.0)
	progress_mesh.material_override = progress_material
	
	progress_mesh.visibility_range_end = 35.0
	progress_mesh.visibility_range_end_margin = 6.0
	progress_mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	progress_indicator.add_child(progress_mesh)
	
	progress_time_label = Label3D.new()
	progress_time_label.name = "ProgressTimeLabel"
	progress_time_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	progress_time_label.no_depth_test = true
	progress_time_label.font_size = 28
	progress_time_label.outline_size = 7
	progress_time_label.modulate = Color(0.95, 1.0, 0.92)
	progress_time_label.outline_modulate = Color(0.04, 0.08, 0.04, 0.95)
	progress_time_label.position = Vector3(0, -0.01, 0.02)
	progress_time_label.visibility_range_end = 35.0
	progress_time_label.visibility_range_end_margin = 6.0
	progress_time_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	progress_indicator.add_child(progress_time_label)
	
	if label_3d:
		label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label_3d.no_depth_test = true
		label_3d.font_size = 22
		label_3d.outline_size = 6
		label_3d.position = Vector3(0, 0.82, 0)
		label_3d.visibility_range_end = 35.0
		label_3d.visibility_range_end_margin = 6.0
		label_3d.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _process(delta: float) -> void:
	if is_chopped:
		return
	
	if care_state == CareState.WILTED:
		return
	
	var effective_delta = delta * ProceduralTree.time_multiplier
	state_timer -= effective_delta
	
	match care_state:
		CareState.NEEDS_FERTILIZER:
			if state_timer <= 0.0:
				state_before_wilt = CareState.NEEDS_FERTILIZER
				_set_wilted("🥀 Bibit Mati: Terlambat diberi pupuk!")
			else:
				_update_countdown_display(COLOR_FERTILIZER)
				# Denyut halus benih menunggu pupuk
				if seed_mesh:
					var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.005) * 0.08
					seed_mesh.scale = base_seed_scale * pulse
					
		CareState.NEEDS_WATER:
			if state_timer <= 0.0:
				state_before_wilt = CareState.NEEDS_WATER
				_set_wilted("🥀 Bibit Mati: Terlambat disiram air!")
			else:
				_update_countdown_display(COLOR_WATER)
				# Denyut lebih cepat menunggu air
				if seed_mesh:
					var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.012) * 0.15
					seed_mesh.scale = base_seed_scale * pulse
					
		CareState.COOLDOWN:
			if state_timer <= 0.0:
				_finish_cooldown()
			else:
				var progress = clampf(1.0 - (state_timer / maxf(state_duration, 0.001)), 0.0, 1.0)
				if progress_material:
					progress_material.set_shader_parameter("progress", progress)
					progress_material.set_shader_parameter("fill_color", COLOR_COOLDOWN)
				if progress_time_label:
					progress_time_label.text = _format_time(state_timer)
				# Denyut pertumbuhan lambat & stabil
				if seed_mesh:
					var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.003) * 0.06
					seed_mesh.scale = base_seed_scale * pulse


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


## Aksi Pemain: Memberi Pupuk pada Bibit
func fertilize() -> bool:
	if care_state != CareState.NEEDS_FERTILIZER:
		return false
	
	care_state = CareState.NEEDS_WATER
	state_duration = 30.0 # Wajib disiram dalam 30 detik
	state_timer = state_duration
	_update_ui_state()
	return true


## Aksi Pemain: Menyiram Air pada Bibit
func water() -> bool:
	if care_state != CareState.NEEDS_WATER:
		return false
	
	fertilizer_count += 1
	
	# Masuk ke masa cooldown (termasuk pada pemupukan ke-2)
	# Bibit tidak langsung berubah jadi pohon, tapi cooldown dulu hingga selesai
	care_state = CareState.COOLDOWN
	state_duration = 120.0 # 2 menit cooldown
	state_timer = state_duration
	_update_ui_state()
	return true


## Selesai Cooldown: Jika pemupukan ke-2 selesai, barulah tumbuh jadi Pohon Muda!
func _finish_cooldown() -> void:
	if fertilizer_count >= FERTILIZER_NEEDED:
		_evolve_to_sapling()
		return
	
	care_state = CareState.NEEDS_FERTILIZER
	state_duration = 60.0
	state_timer = state_duration
	_update_ui_state()


## Tumbuh menjadi Pohon Muda (Sapling)
func _evolve_to_sapling() -> void:
	var parent_node = get_parent()
	if not parent_node:
		parent_node = get_tree().current_scene
	
	var tree_instance = TREE_SCENE.instantiate() as ProceduralTree
	tree_instance.tree_seed = randi()
	tree_instance.current_stage = ProceduralTree.GrowthStage.SAPLING
	
	parent_node.add_child(tree_instance)
	tree_instance.global_position = global_position
	tree_instance.rotation.y = randf() * TAU
	
	tree_instance.play_growth_animation()
	queue_free()


## Bibit Layu: Daun kecambah menyusut ke tanah
var _seed_wilt_tween: Tween = null

func _set_wilted(reason: String) -> void:
	care_state = CareState.WILTED
	_animate_wilt_shed()
	if label_3d:
		label_3d.text = reason
	if progress_time_label:
		progress_time_label.text = "LAYU"
	if progress_material:
		progress_material.set_shader_parameter("progress", 1.0)
		progress_material.set_shader_parameter("fill_color", COLOR_WILTED)


## Animasi Daun Kecambah Layu / Rontok
func _animate_wilt_shed() -> void:
	if _seed_wilt_tween and _seed_wilt_tween.is_valid():
		_seed_wilt_tween.kill()
	_seed_wilt_tween = create_tween().set_parallel(true)
	if seed_mesh:
		_seed_wilt_tween.tween_property(seed_mesh, "scale", Vector3(0.01, 0.01, 0.01), 0.7)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_IN)
		_seed_wilt_tween.tween_property(seed_mesh, "position:y", 0.04, 0.7)


## Animasi Daun Kecambah Tumbuh Kembali Saat Bonemeal
func _animate_wilt_regrow() -> void:
	if _seed_wilt_tween and _seed_wilt_tween.is_valid():
		_seed_wilt_tween.kill()
	_seed_wilt_tween = create_tween().set_parallel(true)
	if seed_mesh:
		seed_mesh.position.y = 0.04
		seed_mesh.scale = Vector3(0.01, 0.01, 0.01)
		seed_mesh.rotation.z = 0.0
		_seed_wilt_tween.tween_property(seed_mesh, "position:y", 0.12, 0.55)\
			.set_trans(Tween.TRANS_BACK)\
			.set_ease(Tween.EASE_OUT)
		_seed_wilt_tween.tween_property(seed_mesh, "scale", base_seed_scale, 0.55)\
			.set_trans(Tween.TRANS_BACK)\
			.set_ease(Tween.EASE_OUT)
	if seed_material:
		seed_material.albedo_color = Color(0.38, 0.75, 0.28)
	
	# Efek pop segar
	_seed_wilt_tween.tween_property(self, "scale", Vector3(1.12, 1.2, 1.12), 0.2)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)
	_seed_wilt_tween.chain().tween_property(self, "scale", Vector3.ONE, 0.18)


## Tebang Bibit Layu dengan Kapak
func chop() -> void:
	if is_chopped:
		return
	is_chopped = true
	
	if collision_shape:
		collision_shape.disabled = true
	if progress_indicator:
		progress_indicator.visible = false
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)


## Segarkan Bibit Layu Menggunakan Bonemeal
func apply_bonemeal() -> bool:
	if care_state != CareState.WILTED or is_chopped:
		return false
	
	care_state = state_before_wilt
	_animate_wilt_regrow()
	
	if care_state == CareState.NEEDS_FERTILIZER:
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
				"prompt": "🌾 [E] / Klik Kiri: Beri Pupuk Bibit (%d/%d) - Sisa: %.0fs" % [fertilizer_count, FERTILIZER_NEEDED, state_timer]
			}
		CareState.NEEDS_WATER:
			return {
				"can_act": true,
				"action": "water",
				"required_tool": "WATERING_CAN",
				"prompt": "💧 [E] / Klik Kiri: Siram Air Segera! - Sisa: %.0fs" % state_timer
			}
		CareState.COOLDOWN:
			if fertilizer_count >= FERTILIZER_NEEDED:
				return {
					"can_act": false,
					"action": "none",
					"required_tool": "",
					"prompt": "🌱 Bibit Menuju Pohon Muda (%s)" % _format_time(state_timer)
				}
			else:
				return {
					"can_act": false,
					"action": "none",
					"required_tool": "",
					"prompt": "🌱 Bibit Sedang Tumbuh (%s)" % _format_time(state_timer)
				}
		CareState.WILTED:
			return {
				"can_act": true,
				"action": "wilted_choice",
				"required_tool": "AXE_OR_BONEMEAL",
				"prompt": "🥀 Bibit Layu ([4] Bersihkan / [5] Segarkan dgn Bonemeal)"
			}
	return {"can_act": false, "action": "none", "required_tool": "", "prompt": ""}


func _update_ui_state() -> void:
	if progress_indicator == null:
		return
	
	match care_state:
		CareState.NEEDS_FERTILIZER:
			if label_3d:
				label_3d.text = "🌾 Bibit (Pupuk %d/%d)" % [fertilizer_count, FERTILIZER_NEEDED]
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_FERTILIZER)
				progress_material.set_shader_parameter("progress", 1.0)
		CareState.NEEDS_WATER:
			if label_3d:
				label_3d.text = "💧 Siram Air Segera!"
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_WATER)
				progress_material.set_shader_parameter("progress", 1.0)
		CareState.COOLDOWN:
			if label_3d:
				if fertilizer_count >= FERTILIZER_NEEDED:
					label_3d.text = "🌱 Bibit Menuju Pohon Muda..."
				else:
					label_3d.text = "🌱 Bibit Tumbuh (%d/%d)" % [fertilizer_count, FERTILIZER_NEEDED]
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_COOLDOWN)
				progress_material.set_shader_parameter("progress", 0.0)
		CareState.WILTED:
			if label_3d:
				label_3d.text = "🥀 Bibit Layu (Tebang / Bonemeal)"
			if progress_material:
				progress_material.set_shader_parameter("fill_color", COLOR_WILTED)
				progress_material.set_shader_parameter("progress", 1.0)
