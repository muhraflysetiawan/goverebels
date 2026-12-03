class_name Main
extends Node3D

## Scene Utama Game
## Mengatur lingkungan hutan alami waktu sore hari (Golden Hour),
## pencahayaan hangat, kabut atmosferik realistis,
## dan pohon contoh dari berbagai tahap pertumbuhan (Muda, Sedang, Besar).

const PROCEDURAL_TREE_SCENE = preload("res://scenes/ProceduralTree.tscn")

@onready var trees_container: Node3D = $Trees
@onready var cheat_notification: Label = get_node_or_null("GameUI/CheatNotification") as Label

var is_spawning_cheat: bool = false


func _ready() -> void:
	_spawn_initial_sample_trees()


func _unhandled_input(event: InputEvent) -> void:
	# Cheat Shortcut: Tombol "/" untuk memunculkan banyak pohon guna menguji performa & LOD
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SLASH or event.physical_keycode == KEY_SLASH or event.key_label == KEY_SLASH or event.unicode == 47 or event.keycode == KEY_KP_DIVIDE:
			spawn_cheat_forest(50)


## Menempatkan contoh pohon dengan jarak aman yang luas (>= 14 meter antar pohon)
## Menampilkan variasi ketinggian, batang membengkok, dan cabang batang
func _spawn_initial_sample_trees() -> void:
	if not trees_container:
		return
	
	var initial_trees = [
		{ "stage": ProceduralTree.GrowthStage.MATURE, "pos": Vector3(-18.0, 0.0, -14.0), "seed": 101 },
		{ "stage": ProceduralTree.GrowthStage.MATURE, "pos": Vector3(18.0, 0.0, -12.0), "seed": 404 },
		{ "stage": ProceduralTree.GrowthStage.MEDIUM, "pos": Vector3(16.0, 0.0, 14.0), "seed": 202 },
		{ "stage": ProceduralTree.GrowthStage.MEDIUM, "pos": Vector3(-18.0, 0.0, 4.0), "seed": 505 },
		{ "stage": ProceduralTree.GrowthStage.SAPLING, "pos": Vector3(-12.0, 0.0, 16.0), "seed": 303 },
		{ "stage": ProceduralTree.GrowthStage.SAPLING, "pos": Vector3(4.0, 0.0, 18.0), "seed": 606 }
	]
	
	for item in initial_trees:
		var tree_inst: ProceduralTree = PROCEDURAL_TREE_SCENE.instantiate() as ProceduralTree
		tree_inst.tree_seed = item["seed"]
		tree_inst.current_stage = item["stage"]
		tree_inst.auto_advance_stages = false
		trees_container.add_child(tree_inst)
		tree_inst.global_position = item["pos"]
		tree_inst.rotation.y = randf() * TAU


## Cheat Sementara: Memunculkan banyak pohon di dalam plate/ground untuk uji performa LOD
## Menggunakan instansiasi bertahap (staggered) agar tidak menyebabkan frame lag saat spawning
func spawn_cheat_forest(count: int = 50) -> void:
	if is_spawning_cheat:
		return
	is_spawning_cheat = true
	
	if not trees_container:
		trees_container = get_node_or_null("Trees")
		if not trees_container:
			trees_container = Node3D.new()
			trees_container.name = "Trees"
			add_child(trees_container)
	
	_show_cheat_notification("🌲 [CHEAT] Memunculkan %d pohon di area ground..." % count)
	
	# Dapatkan posisi player agar pohon tidak menumpuk tepat di player
	var player_node = get_node_or_null("Player")
	var player_pos_2d = Vector2(0, 4)
	if player_node is Node3D:
		player_pos_2d = Vector2(player_node.global_position.x, player_node.global_position.z)
	
	# Koleksi posisi pohon yang sudah ada
	var existing_positions: Array[Vector2] = []
	for child in trees_container.get_children():
		if child is Node3D:
			existing_positions.append(Vector2(child.global_position.x, child.global_position.z))
	
	# Hasilkan posisi acak di dalam batas ground (ukuran ground: 120x120, batas aman: [-50, 50])
	var spawn_candidates: Array[Vector3] = []
	var attempts: int = 0
	var max_attempts: int = count * 25
	var min_dist: float = 6.2
	
	while spawn_candidates.size() < count and attempts < max_attempts:
		attempts += 1
		var cand_x = randf_range(-50.0, 50.0)
		var cand_z = randf_range(-50.0, 50.0)
		var cand_2d = Vector2(cand_x, cand_z)
		
		# Jangan terlalu dekat dengan player (radius aman 4.5m)
		if cand_2d.distance_to(player_pos_2d) < 4.5:
			continue
		
		# Jangan terlalu dekat dengan pohon yang sudah ada
		var is_valid = true
		for pos in existing_positions:
			if cand_2d.distance_to(pos) < min_dist:
				is_valid = false
				break
		if not is_valid:
			continue
		
		for pos in spawn_candidates:
			if cand_2d.distance_to(Vector2(pos.x, pos.z)) < min_dist:
				is_valid = false
				break
		if not is_valid:
			continue
		
		spawn_candidates.append(Vector3(cand_x, 0.0, cand_z))
	
	# Spawn pohon secara bertahap (staggered 3 pohon per frame) untuk menjaga FPS tetap 60 FPS
	var spawned_count = 0
	for pos in spawn_candidates:
		var tree_inst: ProceduralTree = PROCEDURAL_TREE_SCENE.instantiate() as ProceduralTree
		tree_inst.tree_seed = randi()
		
		# Variasi tahap pohon: 70% Pohon Besar (Mature), 20% Pohon Sedang (Medium), 10% Pohon Muda (Sapling)
		var r = randf()
		if r < 0.70:
			tree_inst.current_stage = ProceduralTree.GrowthStage.MATURE
		elif r < 0.90:
			tree_inst.current_stage = ProceduralTree.GrowthStage.MEDIUM
		else:
			tree_inst.current_stage = ProceduralTree.GrowthStage.SAPLING
		
		tree_inst.auto_advance_stages = false
		trees_container.add_child(tree_inst)
		tree_inst.global_position = pos
		tree_inst.rotation.y = randf() * TAU
		tree_inst.play_growth_animation()
		
		existing_positions.append(Vector2(pos.x, pos.z))
		spawned_count += 1
		
		# Jeda 1 frame setiap 3 pohon
		if spawned_count % 3 == 0:
			await get_tree().process_frame
	
	_show_cheat_notification("🌲 [CHEAT] %d Pohon aktif! (LOD Aktif: Pohon jauh dioptimasi ringan)" % existing_positions.size())
	is_spawning_cheat = false


func _show_cheat_notification(text: String) -> void:
	if cheat_notification == null:
		cheat_notification = get_node_or_null("GameUI/CheatNotification") as Label
	if cheat_notification != null:
		cheat_notification.text = text
		cheat_notification.visible = true
		var tween = create_tween()
		tween.tween_interval(3.5)
		tween.tween_callback(func(): 
			if is_instance_valid(cheat_notification): 
				cheat_notification.visible = false
		)
