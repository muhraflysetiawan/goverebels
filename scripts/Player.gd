class_name Player
extends CharacterBody3D

## Kontrol First-Person Player & Sistem Peralatan Menanam, Merawat, dan Menebang Pohon
## 1. SEED [1]: Menanam benih di tanah bebas
## 2. FERTILIZER [2]: Memberi pupuk karung pada benih/pohon yang membutuhkan
## 3. WATERING CAN [3]: Menyiram tanaman dalam batas waktu 30 detik
## 4. AXE [4]: Menebang pohon atau benih yang layu/mati
## 5. BONEMEAL [5]: Menyegarkan kembali tanaman yang layu untuk melanjutkan fase yang gagal

enum ToolType {
	SEED,
	FERTILIZER,
	WATERING_CAN,
	AXE,
	BONEMEAL
}

const PLANTED_SEED_SCENE = preload("res://scenes/PlantedSeed.tscn")
const SHADER_PLANTING_RING = preload("res://shaders/planting_ring.gdshader")

@export var move_speed: float = 5.0
@export var mouse_sensitivity: float = 0.0025
@export var planting_range: float = 3.8
@export var interaction_range: float = 3.2
@export var plant_radius: float = 3.5

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var raycast: RayCast3D = $Head/Camera3D/RayCast3D
@onready var held_item: Node3D = $Head/Camera3D/HeldItem
@onready var interaction_label: Label = $HUD/InteractionLabel

# Node 3D Alat yang Dipegang
@onready var tool_seed: Node3D = $Head/Camera3D/HeldItem/ToolSeed
@onready var tool_fertilizer: Node3D = $Head/Camera3D/HeldItem/ToolFertilizer
@onready var tool_watering_can: Node3D = $Head/Camera3D/HeldItem/ToolWateringCan
@onready var tool_axe: Node3D = $Head/Camera3D/HeldItem/ToolAxe
@onready var tool_bonemeal: Node3D = $Head/Camera3D/HeldItem/ToolBonemeal

# Node Hotbar HUD
@onready var slot1: PanelContainer = $HUD/HotbarContainer/Slot1
@onready var slot2: PanelContainer = $HUD/HotbarContainer/Slot2
@onready var slot3: PanelContainer = $HUD/HotbarContainer/Slot3
@onready var slot4: PanelContainer = $HUD/HotbarContainer/Slot4
@onready var slot5: PanelContainer = $HUD/HotbarContainer/Slot5
@onready var debug_speed_label: Label = $HUD/DebugSpeedLabel

var indicator_mesh: MeshInstance3D
var indicator_material: ShaderMaterial

var held_base_pos: Vector3
var is_mouse_captured: bool = true
var current_tool: ToolType = ToolType.SEED

# Gaya Slot Aktif dan Normal
var style_active: StyleBoxFlat
var style_normal: StyleBoxFlat

# Warna indikator radius tanam
const COLOR_VALID = Color(0.25, 0.95, 0.35, 1.0) # Hijau zamrud (bisa menanam)
const COLOR_INVALID = Color(0.96, 0.22, 0.22, 1.0) # Merah (terlalu dekat dengan tanaman lain)


func _ready() -> void:
	_ensure_input_mappings()
	_setup_planting_indicator()
	_setup_hotbar()
	
	if held_item:
		held_base_pos = held_item.position
	
	if raycast:
		raycast.target_position = Vector3(0, 0, -maxf(planting_range, interaction_range) - 0.5)
	
	_set_mouse_captured(true)
	_select_tool(ToolType.SEED)


## Menyiapkan tema visual Hotbar HUD
func _setup_hotbar() -> void:
	style_active = StyleBoxFlat.new()
	style_active.bg_color = Color(0.18, 0.45, 0.28, 0.92)
	style_active.border_width_left = 3
	style_active.border_width_top = 3
	style_active.border_width_right = 3
	style_active.border_width_bottom = 3
	style_active.border_color = Color(0.35, 0.95, 0.45, 1.0)
	style_active.corner_radius_top_left = 6
	style_active.corner_radius_top_right = 6
	style_active.corner_radius_bottom_right = 6
	style_active.corner_radius_bottom_left = 6
	
	style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.12, 0.14, 0.16, 0.75)
	style_normal.border_width_left = 2
	style_normal.border_width_top = 2
	style_normal.border_width_right = 2
	style_normal.border_width_bottom = 2
	style_normal.border_color = Color(0.35, 0.38, 0.42, 0.8)
	style_normal.corner_radius_top_left = 6
	style_normal.corner_radius_top_right = 6
	style_normal.corner_radius_bottom_right = 6
	style_normal.corner_radius_bottom_left = 6


## Mengganti alat yang aktif
func _select_tool(tool: ToolType) -> void:
	current_tool = tool
	
	# Update visibilitas model 3D alat di tangan
	if tool_seed: tool_seed.visible = (current_tool == ToolType.SEED)
	if tool_fertilizer: tool_fertilizer.visible = (current_tool == ToolType.FERTILIZER)
	if tool_watering_can: tool_watering_can.visible = (current_tool == ToolType.WATERING_CAN)
	if tool_axe: tool_axe.visible = (current_tool == ToolType.AXE)
	if tool_bonemeal: tool_bonemeal.visible = (current_tool == ToolType.BONEMEAL)
	
	# Update highlight slot hotbar di HUD
	var slots = [slot1, slot2, slot3, slot4, slot5]
	for i in range(slots.size()):
		if slots[i]:
			slots[i].add_theme_stylebox_override("panel", style_active if i == int(current_tool) else style_normal)
	
	# Animasi ganti alat (sedikit turun lalu naik kembali)
	if held_item:
		var tween = create_tween()
		tween.tween_property(held_item, "position", held_base_pos + Vector3(0, -0.08, 0.04), 0.06)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)
		tween.tween_property(held_item, "position", held_base_pos, 0.12)\
			.set_trans(Tween.TRANS_BACK)\
			.set_ease(Tween.EASE_OUT)


## Menyiapkan objek bulatan indikator radius tanam
func _setup_planting_indicator() -> void:
	indicator_mesh = get_node_or_null("PlantingIndicator") as MeshInstance3D
	if indicator_mesh == null:
		indicator_mesh = MeshInstance3D.new()
		indicator_mesh.name = "PlantingIndicator"
		add_child(indicator_mesh)
	
	indicator_mesh.top_level = true
	indicator_mesh.visible = false
	
	var diameter = plant_radius * 2.0
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(diameter, diameter)
	indicator_mesh.mesh = plane_mesh
	
	indicator_material = ShaderMaterial.new()
	indicator_material.shader = SHADER_PLANTING_RING
	indicator_material.set_shader_parameter("ring_color", COLOR_VALID)
	indicator_material.set_shader_parameter("inner_fill_alpha", 0.14)
	indicator_material.set_shader_parameter("border_thickness", 0.024)
	indicator_material.set_shader_parameter("pulse_speed", 2.5)
	
	indicator_mesh.material_override = indicator_material


func _unhandled_input(event: InputEvent) -> void:
	# Cheat Spawn Hutan dengan tombol "/"
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SLASH or event.physical_keycode == KEY_SLASH or event.key_label == KEY_SLASH or event.unicode == 47 or event.keycode == KEY_KP_DIVIDE:
			var main_scene = get_tree().current_scene
			if main_scene and main_scene.has_method("spawn_cheat_forest"):
				main_scene.spawn_cheat_forest(50)
			return
		
		# Debug Toggle Kecepatan Waktu Pertumbuhan dengan tombol F1
		if event.keycode == KEY_F1:
			_toggle_debug_time_speed()
			return
		
		# Tombol Angka 1-5 untuk Memilih Alat
		if event.keycode == KEY_1:
			_select_tool(ToolType.SEED)
			return
		elif event.keycode == KEY_2:
			_select_tool(ToolType.FERTILIZER)
			return
		elif event.keycode == KEY_3:
			_select_tool(ToolType.WATERING_CAN)
			return
		elif event.keycode == KEY_4:
			_select_tool(ToolType.AXE)
			return
		elif event.keycode == KEY_5:
			_select_tool(ToolType.BONEMEAL)
			return
	
	# Scroll Mouse Wheel untuk Mengganti Alat (5 Item)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var next_tool = (int(current_tool) - 1 + 5) % 5
			_select_tool(next_tool as ToolType)
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var next_tool = (int(current_tool) + 1) % 5
			_select_tool(next_tool as ToolType)
			return
	
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_mouse_captured(not is_mouse_captured)
		return
	
	if event is InputEventMouseButton and event.pressed and not is_mouse_captured:
		_set_mouse_captured(true)
		return
	
	if is_mouse_captured and event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


## Toggle kecepatan waktu debug (1x vs 10x)
func _toggle_debug_time_speed() -> void:
	if ProceduralTree.time_multiplier <= 1.0:
		ProceduralTree.time_multiplier = 10.0
		if debug_speed_label:
			debug_speed_label.text = "⚡ [F1] Kecepatan: 10x (DEBUG AKTIF)"
			debug_speed_label.modulate = Color(1.0, 0.85, 0.3)
	else:
		ProceduralTree.time_multiplier = 1.0
		if debug_speed_label:
			debug_speed_label.text = "[F1] Kecepatan: 1x (Normal)"
			debug_speed_label.modulate = Color.WHITE


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	if direction != Vector3.ZERO:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 10.0 * delta)
	
	move_and_slide()
	
	_update_raycast_interaction()
	_animate_held_item(input_dir != Vector2.ZERO)


## Evaluasi interaksi bidikan raycast terhadap pohon, benih, atau tanah
## Memastikan interaksi hanya terjadi pada jarak dekat di dekat pohon tujuan
func _update_raycast_interaction() -> void:
	var hit_pos: Vector3 = Vector3.ZERO
	var is_aiming_plant: bool = false
	var is_aiming_ground: bool = false
	
	if raycast and raycast.is_colliding():
		var collider = raycast.get_collider()
		var normal: Vector3 = raycast.get_collision_normal()
		hit_pos = raycast.get_collision_point()
		var dist: float = camera.global_position.distance_to(hit_pos)
		
		# Toleransi bidikan: Jika raycast mengenai tanah di sekitar benih atau pohon kecil,
		# arahkan fokus interaksi ke tanaman tersebut agar player tidak kesulitan mencari titik presisi
		if collider != null and not collider.has_method("get_interaction_info"):
			var nearby_plant = _get_nearby_plant(hit_pos, 1.1)
			if nearby_plant != null:
				collider = nearby_plant
		
		# KASUS 1: Membidik Tanaman (Pohon atau Benih yang memiliki interaksi)
		if collider != null and collider.has_method("get_interaction_info"):
			is_aiming_plant = true
			if indicator_mesh:
				indicator_mesh.visible = false
			
			# Batasi jarak interaksi dekat (hanya bisa berinteraksi di dekat pohon tujuan)
			if dist <= interaction_range:
				var info: Dictionary = collider.get_interaction_info()
				var action: String = info.get("action", "none")
				var prompt_text: String = info.get("prompt", "")
				
				match action:
					"fertilize":
						if current_tool == ToolType.FERTILIZER:
							interaction_label.text = prompt_text
							interaction_label.visible = true
							if Input.is_action_just_pressed("plant"):
								if collider.fertilize():
									_play_tool_use_animation()
						else:
							interaction_label.text = "⚠️ Butuh Pupuk! (Tekan [2] Karung Pupuk)"
							interaction_label.visible = true
							
					"water":
						if current_tool == ToolType.WATERING_CAN:
							interaction_label.text = prompt_text
							interaction_label.visible = true
							if Input.is_action_just_pressed("plant"):
								if collider.water():
									_play_tool_use_animation()
						else:
							interaction_label.text = "⚠️ Wajib Disiram Air! (Tekan [3] Penyiram Air)"
							interaction_label.visible = true
							
					"wilted_choice":
						# Tanaman layu: bisa ditebang dengan kapak atau disegarkan dengan Bonemeal
						if current_tool == ToolType.AXE:
							interaction_label.text = "🪓 [E] / Klik Kiri: Tebang Tanaman Layu"
							interaction_label.visible = true
							if Input.is_action_just_pressed("plant"):
								collider.chop()
								_play_tool_use_animation()
						elif current_tool == ToolType.BONEMEAL:
							interaction_label.text = "🦴 [E] / Klik Kiri: Segarkan Tanaman Layu (Bonemeal)"
							interaction_label.visible = true
							if Input.is_action_just_pressed("plant"):
								if collider.apply_bonemeal():
									_play_tool_use_animation()
						else:
							interaction_label.text = "🥀 Tanaman Layu! ([4] Tebang / [5] Segarkan dgn Bonemeal)"
							interaction_label.visible = true
							
					"chop":
						if current_tool == ToolType.AXE:
							interaction_label.text = prompt_text
							interaction_label.visible = true
							if Input.is_action_just_pressed("plant"):
								collider.chop()
								_play_tool_use_animation()
						else:
							interaction_label.text = "⚠️ Tanaman Layu! (Tekan [4] Kapak untuk Tebang)"
							interaction_label.visible = true
							
					"none":
						if current_tool == ToolType.AXE and not prompt_text.contains("Layu"):
							interaction_label.text = "🌳 Pohon Sehat (Hanya tanaman layu yang bisa ditebang)"
							interaction_label.visible = true
						elif current_tool == ToolType.BONEMEAL:
							interaction_label.text = "🌳 Tanaman Sehat (Bonemeal hanya untuk tanaman layu)"
							interaction_label.visible = true
						else:
							interaction_label.text = prompt_text
							interaction_label.visible = prompt_text != ""
			else:
				# Di luar batas jarak interaksi dekat
				interaction_label.text = "⚠️ Terlalu jauh (Dekati pohon untuk berinteraksi)"
				interaction_label.visible = true
		
		# KASUS 2: Membidik Tanah Datar untuk Menanam (Hanya saat memegang Benih)
		elif normal.y > 0.5 and collider is CollisionObject3D and not collider.is_in_group("trees"):
			is_aiming_ground = true
			
			if current_tool == ToolType.SEED:
				if dist <= planting_range:
					if indicator_mesh:
						indicator_mesh.global_position = hit_pos + Vector3(0, 0.025, 0)
						indicator_mesh.visible = true
					
					var can_plant = _is_location_clear(hit_pos)
					if can_plant:
						if indicator_material:
							indicator_material.set_shader_parameter("ring_color", COLOR_VALID)
						if interaction_label:
							interaction_label.text = "🌱 Klik Kiri / [E] Tanam Benih"
							interaction_label.visible = true
						
						if Input.is_action_just_pressed("plant"):
							_plant_seed(hit_pos)
					else:
						if indicator_material:
							indicator_material.set_shader_parameter("ring_color", COLOR_INVALID)
						if interaction_label:
							interaction_label.text = "⚠️ Terlalu dekat dengan tanaman lain (Cari area bebas)"
							interaction_label.visible = true
				else:
					if indicator_mesh:
						indicator_mesh.visible = false
					if interaction_label:
						interaction_label.visible = false
			else:
				if indicator_mesh:
					indicator_mesh.visible = false
				if interaction_label:
					interaction_label.visible = false
	
	if not is_aiming_plant and not is_aiming_ground:
		if indicator_mesh:
			indicator_mesh.visible = false
		if interaction_label:
			interaction_label.visible = false


## Memastikan tidak ada pohon atau benih dalam radius plant_radius
func _is_location_clear(pos: Vector3) -> bool:
	var pos_2d = Vector2(pos.x, pos.z)
	
	# 1. Cek semua pohon di dalam scene
	for tree_node in get_tree().get_nodes_in_group("trees"):
		if tree_node is Node3D and tree_node != self:
			var tree_pos_2d = Vector2(tree_node.global_position.x, tree_node.global_position.z)
			if pos_2d.distance_to(tree_pos_2d) < plant_radius:
				return false
	
	# 2. Cek semua benih di dalam scene
	for seed_node in get_tree().get_nodes_in_group("planted_seeds"):
		if seed_node is Node3D and seed_node != self:
			var seed_pos_2d = Vector2(seed_node.global_position.x, seed_node.global_position.z)
			if pos_2d.distance_to(seed_pos_2d) < plant_radius:
				return false
	
	# 3. Cek node anak di container Trees
	var target_parent = get_parent()
	if target_parent:
		var trees_container = target_parent.get_node_or_null("Trees")
		if trees_container:
			for child in trees_container.get_children():
				if child is Node3D:
					var child_pos_2d = Vector2(child.global_position.x, child.global_position.z)
					if pos_2d.distance_to(child_pos_2d) < plant_radius:
						return false
	
	return true


## Mencari tanaman (pohon atau benih) terdekat di sekitar titik bidikan dengan toleransi jarak
func _get_nearby_plant(pos: Vector3, threshold_radius: float = 1.1) -> Node3D:
	var pos_2d = Vector2(pos.x, pos.z)
	var closest_plant: Node3D = null
	var closest_dist: float = threshold_radius
	
	# 1. Cek benih tertanam (PlantedSeed)
	for seed_node in get_tree().get_nodes_in_group("planted_seeds"):
		if seed_node is Node3D and is_instance_valid(seed_node):
			var dist = pos_2d.distance_to(Vector2(seed_node.global_position.x, seed_node.global_position.z))
			if dist < closest_dist:
				closest_dist = dist
				closest_plant = seed_node
	
	# 2. Cek pohon (ProceduralTree)
	for tree_node in get_tree().get_nodes_in_group("trees"):
		if tree_node is Node3D and is_instance_valid(tree_node) and tree_node != self:
			var dist = pos_2d.distance_to(Vector2(tree_node.global_position.x, tree_node.global_position.z))
			if dist < closest_dist:
				closest_dist = dist
				closest_plant = tree_node
				
	return closest_plant


func _plant_seed(spawn_pos: Vector3) -> void:
	var seed_inst: PlantedSeed = PLANTED_SEED_SCENE.instantiate() as PlantedSeed
	
	var target_parent = get_parent()
	var trees_container = target_parent.get_node_or_null("Trees")
	if trees_container:
		trees_container.add_child(seed_inst)
	else:
		target_parent.add_child(seed_inst)
	
	seed_inst.global_position = spawn_pos
	_play_tool_use_animation()


## Animasi ayunan alat saat digunakan
func _play_tool_use_animation() -> void:
	if not held_item:
		return
	
	var tween = create_tween()
	tween.tween_property(held_item, "position", held_base_pos + Vector3(0.04, -0.16, 0.12), 0.1)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_OUT)
	tween.tween_property(held_item, "position", held_base_pos, 0.2)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)


func _animate_held_item(is_moving: bool) -> void:
	if not held_item:
		return
	
	var time: float = float(Time.get_ticks_msec()) * 0.001
	var bob_speed: float = 8.0 if is_moving else 2.5
	var bob_amount: float = 0.012 if is_moving else 0.004
	
	var offset_y: float = sin(time * bob_speed) * bob_amount
	var offset_x: float = cos(time * (bob_speed * 0.5)) * (bob_amount * 0.5)
	
	held_item.position.y = held_base_pos.y + offset_y
	held_item.position.x = held_base_pos.x + offset_x


func _set_mouse_captured(captured: bool) -> void:
	is_mouse_captured = captured
	if captured:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _ensure_input_mappings() -> void:
	var keys_map = {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"plant": [KEY_E],
		"cheat_spawn": [KEY_SLASH, KEY_KP_DIVIDE]
	}
	
	for action in keys_map:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys_map[action]:
			var ev = InputEventKey.new()
			ev.physical_keycode = k
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)
	
	if InputMap.has_action("plant"):
		var mouse_ev = InputEventMouseButton.new()
		mouse_ev.button_index = MOUSE_BUTTON_LEFT
		if not InputMap.action_has_event("plant", mouse_ev):
			InputMap.action_add_event("plant", mouse_ev)
