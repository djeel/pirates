extends Node3D

# Constants
const CHUNK_SIZE = 2000.0
const HEIGHT_SNAP = 0.1
const SEABED_LEVEL = -5.0
const PALM_CHUNK_COUNT = 8 # 8x8 grid for culling
const PHYSICS_RADIUS = 60.0 # Increased from 40m for better buffer

# Noise Setup
var noise = FastNoiseLite.new()
var warp_noise = FastNoiseLite.new() # For coastline perturbation

# Mesh Data
var terrain_chunks: Node3D
var surface_tool = SurfaceTool.new()

# Material
var terrain_material: ShaderMaterial

# Save path
const SAVE_PATH = "user://save.cfg"

# Spawn data (set during generation)
var beach_spawn_pos: Vector3 = Vector3(0, 5, -40)
var raft_spawn_pos: Vector3 = Vector3(0, 0, -55)

@onready var player = get_tree().get_first_node_in_group("player")
var palm_chunks = []
var palm_positions = []
var rock_positions = []
var bush_positions = []
var physics_tick = 0.0

# Performance Tuning
var _last_yield_time: int = 0
var current_frame_budget: int = 10 # Default for background tasks
const GEN_FRAME_BUDGET = 100 # High throughput during loading
const NORMAL_FRAME_BUDGET = 10

var _is_generating: bool = false
@export var auto_generate: bool = false

func _yield_if_needed():
	var now = Time.get_ticks_msec()
	if now - _last_yield_time > current_frame_budget:
		await get_tree().process_frame
		_last_yield_time = Time.get_ticks_msec()

func _process(delta):
	if not player:
		player = get_tree().get_first_node_in_group("player")
		return
		
	physics_tick += delta
	if physics_tick > 0.2: # Update physics bubble 5 times per second
		physics_tick = 0.0
		_update_proximity_physics()
		_update_shadow_lod() # New: Disable distant shadows

func _update_shadow_lod():
	var p_pos = player.global_position
	for chunk in palm_chunks:
		var d = chunk.mmi.global_position.distance_to(p_pos)
		# Only cast shadows if closer than 180m (Huge FPS boost)
		if d < 180.0:
			chunk.mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		else:
			chunk.mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _update_proximity_physics():
	var p_pos = player.global_position
	for chunk in palm_chunks:
		# Use stored chunk center for proximity check (MMI position is often 0,0,0)
		if chunk.center.distance_to(p_pos) > 400.0:
			if not chunk.colliders.is_empty():
				for col in chunk.colliders.values(): col.queue_free()
				chunk.colliders.clear()
			continue
			
		# Granular proximity within chunk
		var to_remove = []
		for tree_pos in chunk.colliders.keys():
			if tree_pos.distance_to(p_pos) > PHYSICS_RADIUS + 10.0:
				chunk.colliders[tree_pos].queue_free()
				to_remove.append(tree_pos)
		for r in to_remove: chunk.colliders.erase(r)
		
		for pos in chunk.positions:
			if pos.distance_to(p_pos) < PHYSICS_RADIUS:
				if not chunk.colliders.has(pos):
					var col = _create_simple_collider(pos)
					add_child(col)
					chunk.colliders[pos] = col

func _create_simple_collider(pos: Vector3) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.position = pos
	var col = CollisionShape3D.new()
	var shape = CylinderShape3D.new()
	shape.height = 4.5
	shape.radius = 0.5 # Slightly thicker for better detection
	col.shape = shape
	col.position.y = 2.25
	body.add_child(col)
	
	# Set collision layer for player interaction (layer 1)
	body.collision_layer = 1
	body.collision_mask = 1
	
	return body

func _ready():
	print("TerrainGenerator: _ready started")
	if auto_generate:
		var seed_val = _load_seed()
		await _rebuild_world_sequence(seed_val)
		print("TerrainGenerator: Done")
		emit_signal("terrain_ready")
	else:
		_setup_menu_background()

func _setup_menu_background():
	print("TerrainGenerator: Setting up lightweight menu environment")
	# Only visuals needed for background
	create_water()
	create_seabed()
	
	# Ensure Raft is visible/positioned for menu
	var raft = get_node_or_null("/root/Main/Raft")
	if raft:
		raft.position = Vector3(0, 0, -60)
		raft.rotation_degrees = Vector3(0, 0, 0)

func start_game_generation(p_seed: int):
	print("TerrainGenerator: Starting GAME generation with seed: ", p_seed)
	_save_seed(p_seed)
	await _rebuild_world_sequence(p_seed)
	print("TerrainGenerator: Game Generation Complete")
	emit_signal("terrain_ready")

signal terrain_ready

# --- Networking ---

@rpc("any_peer", "call_remote", "reliable")
func sync_seed(p_seed: int):
	print("TerrainGenerator: Received synced seed: ", p_seed)
	_save_seed(p_seed)
	# Trigger full generation on client
	start_game_generation(p_seed)


func _handle_regeneration(p_seed: int):
	await _rebuild_world_sequence(p_seed)

func _rebuild_world_sequence(p_seed: int):
	if _is_generating: return
	_is_generating = true
	
	print("TerrainGenerator: Building world with seed: ", p_seed)
	beach_spawn_pos = Vector3(0, 5, -40) # Reset to default
	current_frame_budget = GEN_FRAME_BUDGET # Turbo mode ON
	_last_yield_time = Time.get_ticks_msec()
	var start_ms = Time.get_ticks_msec()
	
	# 1. Freeze & Cleanup
	var p_node = get_node_or_null("/root/Main/Player")
	# NetworkManager handles player spawning/freezing now
	
	# Clear everything EXCEPT Water and Seabed (to prevent void flicker)
	for child in get_children():
		# Check if it's MainMenu stuff we want to keep? 
		# Actually we want to keep the Water/Seabed created by _setup_menu_background or previous gen
		# We can check the mesh type or name if we named them?
		# Let's check names.
		if child.name == "Water" or child.name == "Seabed":
			continue
		child.queue_free()
	
	# Wait for cleanup to finish
	await get_tree().process_frame
	
	# 2. Setup Noise & Materials
	if not noise: noise = FastNoiseLite.new()
	noise.seed = p_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.01
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	
	if not warp_noise: warp_noise = FastNoiseLite.new()
	warp_noise.seed = p_seed + 1337
	warp_noise.frequency = 0.02
	warp_noise.fractal_octaves = 2
	
	var shader = load("res://shaders/terrain.gdshader")
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	
	# 3. Initialize Foundations
	terrain_chunks = Node3D.new()
	terrain_chunks.name = "TerrainChunks"
	add_child(terrain_chunks)
	
	_init_islands() # CRITICAL: MUST be called before find_spawn and generate
	
	# 4. Terrain Generation (Parallel + Budgeted)
	print("TerrainGenerator: Generating terrain foundation...")
	await generate_terrain()
	
	# 5. Critical Physics Sync
	print("TerrainGenerator: Syncing physics server...")
	for i in range(2): # Minimal wait for player stability
		await get_tree().process_frame
	
	# 6. Spawn & Placement (Now that ground is solid)
	_find_spawn_points()
	# Spawn positions applied by NetworkManager
	
	# 7. Aesthetics & Props (After player is safely on ground)
	print("TerrainGenerator: Generating aesthetics...")
	await generate_vegetation()
	if not get_node_or_null("Water"): create_water()
	if not get_node_or_null("Seabed"): create_seabed()
	
	# Trigger handheld map update so it's ready on spawn
	if player and player.has_method("force_map_update"):
		player.force_map_update()
	
	# 8. Release
	# 8. Release
	if p_node:
		# p_node.is_frozen = false # Handled by NetworkManager/TerrainReady signal
		player = p_node # Update class member
		var total_time = float(Time.get_ticks_msec() - start_ms) / 1000.0
		print("TerrainGenerator: Player released (Total load: ", total_time, "s)")
	
	current_frame_budget = NORMAL_FRAME_BUDGET # Back to smooth background mode
	_is_generating = false

# --- Spawn Points ---

func _find_spawn_points():
	# Walk outward from island center to find the beach (h near 0.5-1.5)
	var main = islands[0]
	var best_beach = Vector3(main.x, 2.0, main.z - 40.0)
	var best_raft = Vector3(main.x, -0.3, main.z - 55.0)
	
	# Try multiple angles to find a good beach spot
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 999
	
	for i in range(16):
		var angle = (float(i) / 16.0) * TAU
		for dist_step in range(10, int(main.radius * 3), 2):
			var px = main.x + cos(angle) * float(dist_step)
			var pz = main.z + sin(angle) * float(dist_step)
			var h = get_height_at(px, pz)
			
			if h > 0.3 and h < 1.5:
				best_beach = Vector3(px, h + 0.5, pz)
				
				# Better Raft Check: Walk further out until we hit real water
				var found_water = false
				for raft_dist in range(dist_step + 10, dist_step + 25, 2):
					var rpx = main.x + cos(angle) * float(raft_dist)
					var rpz = main.z + sin(angle) * float(raft_dist)
					var rh = get_height_at(rpx, rpz)
					if rh < -1.0: # Deep enough water for a raft
						best_raft = Vector3(rpx, -0.3, rpz)
						found_water = true
						break
				
				if found_water: break
		if best_beach.y < 3.0:
			break
	
	beach_spawn_pos = best_beach
	raft_spawn_pos = best_raft
	print("TerrainGenerator: Beach spawn at ", beach_spawn_pos)
	print("TerrainGenerator: Raft spawn at ", raft_spawn_pos)

func _apply_spawn_positions():
	pass # Handling in NetworkManager

# --- Seed Persistence ---

func _load_seed() -> int:
	var config = ConfigFile.new()
	var err = config.load(SAVE_PATH)
	if err == OK:
		var seed_val = config.get_value("world", "seed", -1)
		if seed_val != -1:
			print("TerrainGenerator: Loaded seed: ", seed_val)
			return seed_val
	var new_seed = randi()
	_save_seed(new_seed)
	print("TerrainGenerator: Generated new seed: ", new_seed)
	return new_seed

func _save_seed(seed_value: int):
	var config = ConfigFile.new()
	config.set_value("world", "seed", seed_value)
	config.save(SAVE_PATH)

# --- Water & Seabed ---

func create_water():
	var water_mesh = PlaneMesh.new()
	water_mesh.size = Vector2(4000, 4000)
	# CRITICAL for vertex shader waves
	water_mesh.subdivide_width = 150
	water_mesh.subdivide_depth = 150
	
	var water_shader = load("res://shaders/water.gdshader")
	var water_mat = ShaderMaterial.new()
	water_mat.shader = water_shader
	
	water_mat.set_shader_parameter("shallow_color", Color(0.22, 0.65, 0.85, 0.7))
	water_mat.set_shader_parameter("deep_color", Color(0.05, 0.25, 0.45, 0.9))
	
	var water_instance = MeshInstance3D.new()
	water_instance.mesh = water_mesh
	water_instance.position.y = -0.1
	water_instance.material_override = water_mat
	water_instance.name = "Water"
	add_child(water_instance)

func create_seabed():
	var seabed_mesh = PlaneMesh.new()
	seabed_mesh.size = Vector2(4000, 4000)
	
	var seabed_mat = StandardMaterial3D.new()
	seabed_mat.albedo_color = Color("#1a2a1a")
	
	var seabed_visual = MeshInstance3D.new()
	seabed_visual.mesh = seabed_mesh
	seabed_visual.material_override = seabed_mat
	seabed_visual.position = Vector3(0, SEABED_LEVEL - 0.1, 0)
	seabed_visual.name = "Seabed"
	add_child(seabed_visual)
	seabed_visual.create_trimesh_collision()

# --- Island System ---

class IslandDef:
	var x: float
	var z: float
	var radius: float
	var island_seed: int
	var rotation: float
	var elongation: float
	var height_mult: float
	var ruggedness: float = 1.0 # Multiplier for terrain noise
	var beach_slope: float = 0.8 # Factor for falloff smoothness
	var vegetation_density: float = 1.0 # Per-island density multiplier
	
	# Cached values for optimization
	var cos_r: float
	var sin_r: float
	var aabb_sq: Rect2 # Simple squared AABB for quick rejection

var islands: Array[IslandDef] = []

func _init_islands():
	islands.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	# 1. Main Island (Center) - Denser & Concentrated
	var main_island = IslandDef.new()
	main_island.x = 0
	main_island.z = 0
	main_island.radius = CHUNK_SIZE * 0.05 # Smaller for more dense trees
	main_island.rotation = rng.randf() * TAU
	main_island.elongation = 1.3
	main_island.height_mult = 1.0
	main_island.ruggedness = 0.7
	main_island.beach_slope = 0.6
	islands.append(main_island)
	
	# 2. Secondary Islands (Ring) - Smaller & Denser
	var num_secondary = rng.randi_range(12, 18)
	for i in range(num_secondary):
		var island = IslandDef.new()
		var base_angle = (float(i) / num_secondary) * TAU
		var angle = base_angle + rng.randf_range(-0.4, 0.4)
		var dist = rng.randf_range(200.0, 800.0)
		island.x = cos(angle) * dist
		island.z = sin(angle) * dist
		island.radius = rng.randf_range(30.0, 60.0)
		island.island_seed = rng.randi()
		island.rotation = rng.randf() * TAU
		island.elongation = rng.randf_range(1.1, 1.6)
		island.height_mult = rng.randf_range(0.6, 1.0)
		island.ruggedness = 0.8
		island.beach_slope = 0.7
		island.vegetation_density = 2.5
		islands.append(island)
	
	# Cache values for optimization
	for isl in islands:
		isl.cos_r = cos(isl.rotation)
		isl.sin_r = sin(isl.rotation)
		# Rejection box (circular blob + elongation safety)
		var max_r = isl.radius * 2.8 * max(1.0, isl.elongation)
		isl.aabb_sq = Rect2(isl.x - max_r, isl.z - max_r, max_r * 2.0, max_r * 2.0)
	
	print("TerrainGenerator: Restored ", islands.size(), " classic islands")

# --- Terrain Generation ---

func generate_terrain():
	# Use smaller chunks for better parallelism and faster trimesh creation
	var sub_chunk_size = 128.0
	var half = CHUNK_SIZE / 2.0
	var num_chunks = int(CHUNK_SIZE / sub_chunk_size)
	
	var coords = []
	for zi in range(num_chunks):
		for xi in range(num_chunks):
			coords.append(Vector2(xi * sub_chunk_size - half, zi * sub_chunk_size - half))
	
	# Priority to center
	coords.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
	
	# Prepare storage for thread results
	var chunk_data_list = []
	chunk_data_list.resize(coords.size())
	
	# Calculation phase (Multi-threaded)
	var tasks = []
	for i in range(coords.size()):
		var c = coords[i]
		# Extreme LOD: Very far chunks are extremely thin
		var lod_step = 1.0
		var dist = c.length()
		if dist > 800.0: lod_step = 8.0 # Aggressive for 2km map
		elif dist > 450.0: lod_step = 4.0
		elif dist > 250.0: lod_step = 2.0
		
		var task_id = WorkerThreadPool.add_task(
			func():
				chunk_data_list[i] = _prepare_chunk_arrays(c.x, c.y, sub_chunk_size, lod_step)
		)
		tasks.append(task_id)
	
	# Wait for calculations while staying responsive
	var all_done = false
	while not all_done:
		all_done = true
		for tid in tasks:
			if not WorkerThreadPool.is_task_completed(tid):
				all_done = false
				break
		if not all_done:
			await get_tree().process_frame
	
	# Commit phase (Main thread, budgeted)
	for i in range(coords.size()):
		if not is_instance_valid(terrain_chunks): break
		var arrays = chunk_data_list[i]
		if arrays and arrays.size() > 0:
			_commit_chunk_mesh(arrays, coords[i])
		# Only yield every few chunks in Turbo mode
		if i % 4 == 0: await _yield_if_needed()

func _prepare_chunk_arrays(x_off: float, z_off: float, size: float, p_step: float) -> Array:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var steps = int(size / p_step)
	var cull_threshold = SEABED_LEVEL + 0.5
	var has_data = false
	
	for zi in range(steps):
		for xi in range(steps):
			var x_start = x_off + xi * p_step
			var z_start = z_off + zi * p_step
			
			var h1 = get_height_at(x_start, z_start)
			var h2 = get_height_at(x_start + p_step, z_start)
			var h3 = get_height_at(x_start, z_start + p_step)
			var h4 = get_height_at(x_start + p_step, z_start + p_step)
			
			if h1 <= cull_threshold and h2 <= cull_threshold and h3 <= cull_threshold and h4 <= cull_threshold:
				continue
			
			has_data = true
			st.set_uv(Vector2(x_start, z_start)); st.add_vertex(Vector3(x_start, h1, z_start))
			st.set_uv(Vector2(x_start + p_step, z_start)); st.add_vertex(Vector3(x_start + p_step, h2, z_start))
			st.set_uv(Vector2(x_start, z_start + p_step)); st.add_vertex(Vector3(x_start, h3, z_start + p_step))
			st.set_uv(Vector2(x_start + p_step, z_start)); st.add_vertex(Vector3(x_start + p_step, h2, z_start))
			st.set_uv(Vector2(x_start + p_step, z_start + p_step)); st.add_vertex(Vector3(x_start + p_step, h4, z_start + p_step))
			st.set_uv(Vector2(x_start, z_start + p_step)); st.add_vertex(Vector3(x_start, h3, z_start + p_step))
			
	if not has_data: return []
	
	st.generate_normals()
	return st.commit_to_arrays()

func _commit_chunk_mesh(arrays: Array, _pos: Vector2):
	if not is_instance_valid(terrain_chunks): return
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	var inst = MeshInstance3D.new()
	inst.mesh = mesh
	var mat = terrain_material.duplicate()
	mat.set_shader_parameter("fade", 0.0)
	inst.material_override = mat
	
	terrain_chunks.add_child(inst)
	inst.create_trimesh_collision()
	
	var tween = get_tree().create_tween()
	tween.tween_property(mat, "shader_parameter/fade", 1.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func get_height_at(px: float, pz: float) -> float:
	var max_h = SEABED_LEVEL
	var p = Vector2(px, pz)
	
	for island in islands:
		if not island.aabb_sq.has_point(p):
			continue
			
		var dx = px - island.x
		var dz = pz - island.z
		
		var rx = dx * island.cos_r - dz * island.sin_r
		var rz = dx * island.sin_r + dz * island.cos_r
		rx /= island.elongation
		
		# Organic Fractal Shaping (Toned down warping to reduce "River Holes")
		var dist = sqrt(rx * rx + rz * rz)
		
		var w_noise = warp_noise.get_noise_2d(px * 0.4, pz * 0.4) * 0.8 # Less aggressive warping
		w_noise += warp_noise.get_noise_2d(px * 1.5, pz * 1.5) * 0.2
		
		var warp_range = island.radius * 3.5
		var warp_influence = smoothstep(2.5, 0.0, dist / warp_range)
		dist += w_noise * island.radius * 0.7 * warp_influence
		
		var norm_dist = dist / (island.radius * 2.1)
		var shape_influence = clamp(1.0 - norm_dist, 0.0, 1.0)
		
		if shape_influence > 0.01:
			var base_height = 8.0 * island.height_mult
			# Classic soft falloff
			var falloff = pow(shape_influence, 0.8)
			var h = lerp(SEABED_LEVEL, base_height, falloff)
			
			# Very subtle noise (Minimal bumps)
			h += noise.get_noise_2d(px, pz) * 1.5 * island.ruggedness
			
			if h > max_h: max_h = h
			
	if max_h <= SEABED_LEVEL:
		# Variantes de dunes pour le fond de l'océan (Phase 2 Polish)
		max_h += noise.get_noise_2d(px * 0.1, pz * 0.1) * 3.5
		
	return snapped(max_h, HEIGHT_SNAP)

# --- Vegetation & Props ---

func generate_vegetation():
	await generate_palm_trees()
	await generate_rocks()
	_create_bush_variants()
	await generate_bushes()
	generate_driftwood()

# --- PALM TREES ---

func generate_palm_trees():
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	var trees_root = Node3D.new()
	trees_root.name = "PalmTrees"
	add_child(trees_root)
	
	var half = CHUNK_SIZE / 2.0
	var max_trees = 30000
	
	# 1. Parallel gathering
	var candidates = []
	var pool_size = 14
	var zone_size = float(CHUNK_SIZE) / pool_size
	var tasks = []
	var thread_results = []
	thread_results.resize(pool_size * pool_size)
	
	for zi in range(pool_size):
		for xi in range(pool_size):
			var idx = zi * pool_size + xi
			var tx = xi * zone_size
			var tz = zi * zone_size
			var task_id = WorkerThreadPool.add_task(func():
				var local_rng = RandomNumberGenerator.new()
				local_rng.seed = noise.seed + idx
				var res = []
				for z in range(tz, tz + zone_size, 4):
					for x in range(tx, tx + zone_size, 4):
						var cx = x - half
						var cz = z - half
						var h = get_height_at(cx, cz)
						if h > 0.1 and h < 8.5:
							# Exclusion Zone: No trees near spawn point
							var d_to_spawn = Vector2(cx, cz).distance_to(Vector2(beach_spawn_pos.x, beach_spawn_pos.z))
							if d_to_spawn < 10.0: continue
							
							# Rock Exclusion: Don't spawn where rocks are likely
							var rock_noise = noise.get_noise_2d(cx * 4.0, cz * 4.0)
							if rock_noise > 0.3: continue
							
							# EXTREME Organic Clustering: Tighter clumps + clearings
							var grove_noise = noise.get_noise_2d(cx * 6.5, cz * 6.5)
							if grove_noise > 0.1:
								res.append(Vector3(cx, h, cz))
				thread_results[idx] = res
			)
			tasks.append(task_id)
	
	while true:
		var done = true
		for tid in tasks:
			if not WorkerThreadPool.is_task_completed(tid): done = false; break
		if done: break
		await get_tree().process_frame
	
	for res in thread_results: candidates.append_array(res)
	candidates.shuffle()
	
	var final_candidates = candidates.slice(0, max_trees)
	palm_positions = final_candidates # Cache for physics
	
	# 2. Setup MultiMesh Chunks with Mesh Variation
	palm_chunks.clear()
	var grid_size = CHUNK_SIZE / PALM_CHUNK_COUNT
	var chunk_grids = []
	chunk_grids.resize(PALM_CHUNK_COUNT * PALM_CHUNK_COUNT)
	for i in range(chunk_grids.size()): chunk_grids[i] = []
	
	for pos in final_candidates:
		var gx = clamp(int((pos.x + half) / grid_size), 0, PALM_CHUNK_COUNT - 1)
		var gz = clamp(int((pos.z + half) / grid_size), 0, PALM_CHUNK_COUNT - 1)
		chunk_grids[gz * PALM_CHUNK_COUNT + gx].append(pos)
		
	var variants = []
	for v in range(5):
		variants.append(_create_palm_mesh(noise.seed + v))
	
	for i in range(chunk_grids.size()):
		var grid_pos = chunk_grids[i]
		if grid_pos.is_empty(): continue
		
		var gx = i % PALM_CHUNK_COUNT
		var gz = int(floor(float(i) / PALM_CHUNK_COUNT))
		
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		# Pick a primary variant for this chunk to keep draw calls low
		mm.mesh = variants[i % variants.size()]
		mm.instance_count = grid_pos.size()
		
		var mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Distance culling for performance
		mmi.visibility_range_end = 450.0
		mmi.visibility_range_end_margin = 30.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		
		trees_root.add_child(mmi)
		
		for j in range(grid_pos.size()):
			var p = grid_pos[j]
			# Natural Jitter: Break the grid
			p.x += rng.randf_range(-1.8, 1.8)
			p.z += rng.randf_range(-1.8, 1.8)
			# Re-snap Y for jittered pos
			p.y = get_height_at(p.x, p.z)
			
			var s = rng.randf_range(0.7, 1.5) # more varied scale
			var tf = Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p)
			mm.set_instance_transform(j, tf)
			
		palm_chunks.append({
			"mmi": mmi,
			"positions": grid_pos,
			"center": Vector3(gx * grid_size - half + grid_size / 2.0, 0, gz * grid_size - half + grid_size / 2.0),
			"colliders": {} # Active physics bodies
		})
		if i % 4 == 0: await _yield_if_needed()
			
	print("TerrainGenerator: Optimized ", final_candidates.size(), " trees into ", palm_chunks.size(), " chunks")

func _create_collidable_palm(rng: RandomNumberGenerator) -> StaticBody3D:
	var tree_body = StaticBody3D.new()
	
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON # CRITICAL for immersion
	# Pass a sub-seed for unique curve per tree
	mesh_inst.mesh = _create_palm_mesh(rng.randi())
	
	var s = rng.randf_range(0.8, 1.5)
	mesh_inst.scale = Vector3(s, s, s)
	mesh_inst.rotation_degrees.y = rng.randf() * 360.0
	tree_body.add_child(mesh_inst)
	
	# Stable primitive collision for trunk (fixes falling through floor)
	var col = CollisionShape3D.new()
	var trunk_shape = CylinderShape3D.new()
	trunk_shape.height = 4.5
	trunk_shape.radius = 0.22 # Tighter hitbox as requested
	col.shape = trunk_shape
	col.position.y = 2.25 # Center of 4.5m height
	col.scale = mesh_inst.scale
	tree_body.add_child(col)
	
	return tree_body

# --- ROCKS ---

func generate_rocks():
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 300
	
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# Use a slightly more detailed rock mesh for batching
	mm.mesh = _create_rock_mesh(rng.randi())
	mm.instance_count = 1500
	
	var rocks_root = MultiMeshInstance3D.new()
	rocks_root.multimesh = mm
	rocks_root.name = "Rocks_Batched"
	rocks_root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(rocks_root)
	
	var rocks_physics = Node3D.new()
	rocks_physics.name = "Rocks_Physics"
	add_child(rocks_physics)
	
	var half = CHUNK_SIZE / 2.0
	
	# Parallel gathering
	var candidates = []
	var pool_size = 14
	var zone_size = float(CHUNK_SIZE) / pool_size
	var tasks = []
	var thread_results = []
	thread_results.resize(pool_size * pool_size)
	
	for zi in range(pool_size):
		for xi in range(pool_size):
			var idx = zi * pool_size + xi
			var tx = xi * zone_size
			var tz = zi * zone_size
			var task_id = WorkerThreadPool.add_task(func():
				var local_rng = RandomNumberGenerator.new()
				local_rng.seed = noise.seed + 300 + idx
				var res = []
				for z in range(tz, tz + zone_size, 10):
					for x in range(tx, tx + zone_size, 10):
						var cx = x - half
						var cz = z - half
						var h = get_height_at(cx, cz)
						if h > -0.5 and h < 10.0:
							var r_noise = noise.get_noise_2d(cx * 4.0, cz * 4.0)
							if r_noise > 0.35:
								res.append(Vector3(cx, h - 0.2, cz))
				thread_results[idx] = res
			)
			tasks.append(task_id)
	
	while true:
		var done = true
		for tid in tasks:
			if not WorkerThreadPool.is_task_completed(tid): done = false; break
		if done: break
		await get_tree().process_frame
	
	for res in thread_results: candidates.append_array(res)
	
	# Lush distribution: Shuffle instead of sorting by distance
	candidates.shuffle()
	
	var count = 0
	for i in range(min(candidates.size(), mm.instance_count)):
		var pos = candidates[i]
		var s = rng.randf_range(1.0, 5.0)
		if rng.randf() > 0.8: s *= 2.0 # occasional boulder
		var _basis = Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.6, 1.2), s))
		mm.set_instance_transform(count, Transform3D(_basis, pos))
		
		# Restored Collision: Simple primitive sphere for physics performance
		# Restored Collision: Using convex hull for better fit (prevents seeing through)
		var body = StaticBody3D.new()
		body.position = pos
		var col = CollisionShape3D.new()
		col.shape = mm.mesh.create_convex_shape()
		col.scale = _basis.get_scale()
		col.rotation = _basis.get_rotation_quaternion().get_euler()
		body.add_child(col)
		rocks_physics.add_child(body)
		
		count += 1
		if count % 300 == 0: await _yield_if_needed()
	
	mm.visible_instance_count = count
	rock_positions = candidates.slice(0, count)
	print("TerrainGenerator: Batched ", count, " rocks for the archipelago")

func _create_collidable_rock(rng: RandomNumberGenerator) -> StaticBody3D:
	var rock_body = StaticBody3D.new()
	
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = _create_rock_mesh(rng.randi()) # Unique rock shape per instance
	
	# Random orientation and scale
	var s = 1.0
	var roll = rng.randf()
	if roll < 0.5: s = rng.randf_range(0.3, 1.5)
	elif roll < 0.85: s = rng.randf_range(1.5, 4.0)
	else: s = rng.randf_range(4.0, 10.0)
	
	mesh_inst.scale = Vector3(
		s * rng.randf_range(0.8, 1.4),
		s * rng.randf_range(0.5, 1.2),
		s * rng.randf_range(0.8, 1.4)
	)
	mesh_inst.rotation_degrees = Vector3(
		rng.randf_range(-30, 30),
		rng.randf() * 360.0,
		rng.randf_range(-30, 30)
	)
	
	rock_body.add_child(mesh_inst)
	
	# Simplified collision shape (convex)
	var col = CollisionShape3D.new()
	col.shape = mesh_inst.mesh.create_convex_shape()
	col.scale = mesh_inst.scale
	col.rotation = mesh_inst.rotation
	rock_body.add_child(col)
	
	return rock_body

func _create_rock_mesh(p_seed: int) -> ArrayMesh:
	var r_noise = FastNoiseLite.new()
	r_noise.seed = p_seed
	r_noise.frequency = 0.4
	r_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	
	# ICosphere for more faces / detail
	var st_rock = SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_mat = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.4, 0.4, 0.4)
	rock_mat.roughness = 0.8
	rock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	rock_mat.cull_mode = StandardMaterial3D.CULL_DISABLED
	st_rock.set_material(rock_mat)
	
	var st_moss = SurfaceTool.new()
	st_moss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var moss_mat = StandardMaterial3D.new()
	moss_mat.albedo_color = Color(0.2, 0.3, 0.1) # Natural moss
	moss_mat.roughness = 1.0
	moss_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	st_moss.set_material(moss_mat)
	
	# Base octahedron
	var v: Array[Vector3] = [
		Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(1, 0, 0),
		Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)
	]
	var t = [0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 4, 2, 1, 3, 4, 1, 5, 3, 1, 2, 5]
	
	# Subdivide once for more detail
	var v_final: Array[Vector3] = []
	for i in range(0, t.size(), 3):
		var v1 = v[t[i]]
		var v2 = v[t[i + 1]]
		var v3 = v[t[i + 2]]
		var m12 = (v1 + v2).normalized()
		var m23 = (v2 + v3).normalized()
		var m31 = (v3 + v1).normalized()
		v_final.append_array([v1, m12, m31, v2, m23, m12, v3, m31, m23, m12, m23, m31])
		
	# Displace and commit
	for i in range(0, v_final.size(), 3):
		var tri: Array[Vector3] = [v_final[i], v_final[i + 1], v_final[i + 2]]
		for j in range(3):
			var d = r_noise.get_noise_3dv(tri[j] * 4.0)
			tri[j] = tri[j] * (0.6 + d * 0.5)
		
		var n = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		# Add to Rock or Moss surface based on normal
		var target_st = st_moss if n.y > 0.5 else st_rock
		target_st.set_normal(n)
		target_st.add_vertex(tri[0]); target_st.add_vertex(tri[1]); target_st.add_vertex(tri[2])
	
	var final_mesh = ArrayMesh.new()
	var rock_mesh = st_rock.commit()
	var moss_mesh = st_moss.commit()
	
	if rock_mesh.get_surface_count() > 0:
		final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rock_mesh.surface_get_arrays(0))
		final_mesh.surface_set_material(0, rock_mat)
	if moss_mesh.get_surface_count() > 0:
		var s_idx = final_mesh.get_surface_count()
		final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, moss_mesh.surface_get_arrays(0))
		final_mesh.surface_set_material(s_idx, moss_mat)
		
	return final_mesh

# --- BUSHES ---

var bush_variants: Array[ArrayMesh] = []

func _create_bush_variants():
	bush_variants.clear()
	for i in range(5): # Increase to 5 variants
		bush_variants.append(_create_bush_mesh(i * 555 + 123))

func generate_bushes():
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 200
	
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# Pre-generate a bush variant
	mm.mesh = _create_bush_mesh(rng.randi())
	mm.instance_count = 3500 # Increased for lush world
	
	var bushes_root = MultiMeshInstance3D.new()
	bushes_root.multimesh = mm
	bushes_root.name = "Bushes"
	bushes_root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(bushes_root)
	
	var half = CHUNK_SIZE / 2.0
	
	# Parallel gathering
	var candidates = []
	var pool_size = 14
	var zone_size = float(CHUNK_SIZE) / pool_size
	var tasks = []
	var thread_results = []
	thread_results.resize(pool_size * pool_size)
	
	for zi in range(pool_size):
		for xi in range(pool_size):
			var idx = zi * pool_size + xi
			var tx = xi * zone_size
			var tz = zi * zone_size
			var task_id = WorkerThreadPool.add_task(func():
				var local_rng = RandomNumberGenerator.new()
				local_rng.seed = noise.seed + 200 + idx
				var res = []
				for z in range(tz, tz + zone_size, 5):
					for x in range(tx, tx + zone_size, 5):
						var cx = x - half
						var cz = z - half
						var h = get_height_at(cx, cz)
						if h > 0.8 and h < 7.0: # Lush range
							var b_noise = noise.get_noise_2d(cx * 4.0, cz * 4.0)
							if b_noise > 0.35:
								res.append(Vector3(cx, h, cz))
				thread_results[idx] = res
			)
			tasks.append(task_id)
	
	while true:
		var done = true
		for tid in tasks:
			if not WorkerThreadPool.is_task_completed(tid): done = false; break
		if done: break
		await get_tree().process_frame
	
	for res in thread_results: candidates.append_array(res)
	candidates.shuffle() # Spread across all islands
	
	var count = 0
	for i in range(min(candidates.size(), mm.instance_count)):
		var pos = candidates[i]
		var s = rng.randf_range(1.0, 2.8)
		var _basis = Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		mm.set_instance_transform(count, Transform3D(_basis, pos))
		count += 1
		if count % 500 == 0: await _yield_if_needed()
	
	mm.visible_instance_count = count
	bush_positions = candidates.slice(0, count)
	print("TerrainGenerator: Batched ", count, " bushes")

func _create_bush_mesh(p_seed: int) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var b_rng = RandomNumberGenerator.new()
	b_rng.seed = p_seed
	
	# Luxury Cloud Shader
	var bush_mat = ShaderMaterial.new()
	bush_mat.shader = load("res://shaders/bush.gdshader")
	var green_val = b_rng.randf_range(0.3, 0.5)
	bush_mat.set_shader_parameter("albedo", Color(green_val * 0.5, green_val, green_val * 0.2))
	bush_mat.set_shader_parameter("wind_speed", b_rng.randf_range(0.8, 1.2))
	bush_mat.set_shader_parameter("wind_strength", 0.08) # Lowered for subtlety
	st.set_material(bush_mat)
	
	# Create a "Blob" mesh using a subdivided icosphere
	# Start with an octahedron and subdivide once for low-poly cloud look
	var base_verts: Array[Vector3] = [
		Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1)
	]
	var tris = [
		0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2,
		1, 4, 2, 1, 3, 4, 1, 5, 3, 1, 2, 5
	]
	
	var final_verts: Array[Vector3] = []
	for i in range(0, tris.size(), 3):
		var v1 = base_verts[tris[i]]
		var v2 = base_verts[tris[i + 1]]
		var v3 = base_verts[tris[i + 2]]
		# Midpoints to subdivide
		var m12 = (v1 + v2).normalized()
		var m23 = (v2 + v3).normalized()
		var m31 = (v3 + v1).normalized()
		
		final_verts.append_array([v1, m12, m31])
		final_verts.append_array([v2, m23, m12])
		final_verts.append_array([v3, m31, m23])
		final_verts.append_array([m12, m23, m31])

	# Apply "Cloud" noise displacement
	var c_noise = FastNoiseLite.new()
	c_noise.seed = p_seed
	c_noise.frequency = 0.4
	
	for i in range(0, final_verts.size(), 3):
		var triangle: Array[Vector3] = [final_verts[i], final_verts[i + 1], final_verts[i + 2]]
		for j in range(3):
			var p = triangle[j]
			var d = c_noise.get_noise_3dv(p * 4.0)
			triangle[j] = p * (0.6 + d * 0.5)
		
		# Flat shaded look (Cloud look)
		var n = (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).normalized()
		st.set_normal(n)
		st.add_vertex(triangle[0])
		st.add_vertex(triangle[1])
		st.add_vertex(triangle[2])
		
	return st.commit()

# --- DRIFTWOOD ---

func generate_driftwood():
	var wood_mesh = _create_driftwood_mesh()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = wood_mesh
	mm.instance_count = 500
	
	var count = 0
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 300
	
	var half = CHUNK_SIZE / 2.0
	for z in range(0, CHUNK_SIZE, 8):
		for x in range(0, CHUNK_SIZE, 8):
			if count >= mm.instance_count: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-3.0, 3.0)
			var oz = rng.randf_range(-3.0, 3.0)
			var h = get_height_at(cx + ox, cz + oz)
			
			# Driftwood on beaches near waterline
			if h > -0.2 and h < 1.2:
				var wood_noise = noise.get_noise_2d((cx + ox) * 8.0, (cz + oz) * 8.0)
				if wood_noise > 0.3:
					var pos = Vector3(cx + ox, h, cz + oz)
					var wood_basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
					# Lay flat with slight tilt
					wood_basis = wood_basis.rotated(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
					var s = rng.randf_range(0.4, 1.2)
					wood_basis = wood_basis.scaled(Vector3(s, s * 0.6, s))
					mm.set_instance_transform(count, Transform3D(wood_basis, pos))
					count += 1
	
	mm.visible_instance_count = count
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.name = "DriftwoodInstances"
	add_child(mmi)
	print("TerrainGenerator: Spawned ", count, " driftwood pieces")

func _create_driftwood_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.55, 0.42, 0.28)
	wood_mat.roughness = 0.95
	st.set_material(wood_mat)
	
	# Irregular log shape — elongated hexagonal prism
	var length = 1.2
	var radius = 0.08
	var segments = 5
	
	for j in range(segments):
		var theta1 = (float(j) / segments) * TAU
		var theta2 = (float(j + 1) / segments) * TAU
		
		var r1a = radius * (1.0 + sin(theta1 * 3.0) * 0.3)
		var r1b = radius * (1.0 + sin(theta2 * 3.0) * 0.3)
		
		var p1 = Vector3(-length / 2.0, cos(theta1) * r1a, sin(theta1) * r1a)
		var p2 = Vector3(-length / 2.0, cos(theta2) * r1b, sin(theta2) * r1b)
		var p3 = Vector3(length / 2.0, cos(theta1) * r1a * 0.7, sin(theta1) * r1a * 0.7)
		var p4 = Vector3(length / 2.0, cos(theta2) * r1b * 0.7, sin(theta2) * r1b * 0.7)
		
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p3)
		
		st.add_vertex(p2)
		st.add_vertex(p4)
		st.add_vertex(p3)
	
	st.generate_normals()
	return st.commit()

# --- PALM TREE MESH ---

func _create_palm_mesh(p_seed: int) -> ArrayMesh:
	var st = SurfaceTool.new()
	var rng = RandomNumberGenerator.new()
	rng.seed = p_seed
	
	# TRUNK - Simple segmented cylinder with slight random bends
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_mat = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#8b5a2b")
	trunk_mat.roughness = 1.0
	st.set_material(trunk_mat)
	st.set_color(Color(1, 1, 1, 0.0)) # NO wind for trunk
	
	var height = 4.5
	var r_base = 0.3
	var r_top = 0.15
	var num_segs = 3 # Reduced for 30k optimization
	
	var curr_pos = Vector3.ZERO
	var lean = Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
	
	for i in range(num_segs):
		var h_step = height / num_segs
		var next_pos = curr_pos + Vector3(lean.x, h_step, lean.z)
		
		var r1 = lerp(r_base, r_top, float(i) / num_segs)
		var r2 = lerp(r_base, r_top, float(i + 1) / num_segs)
		
		# Faces
		var sides = 6
		for j in range(sides):
			var a1 = (float(j) / sides) * TAU
			var a2 = (float(j + 1) / sides) * TAU
			
			var p1 = curr_pos + Vector3(cos(a1) * r1, 0, sin(a1) * r1)
			var p2 = curr_pos + Vector3(cos(a2) * r1, 0, sin(a2) * r1)
			var p3 = next_pos + Vector3(cos(a1) * r2, 0, sin(a1) * r2)
			var p4 = next_pos + Vector3(cos(a2) * r2, 0, sin(a2) * r2)
			
			st.add_vertex(p1); st.add_vertex(p2); st.add_vertex(p3)
			st.add_vertex(p2); st.add_vertex(p4); st.add_vertex(p3)
			
		curr_pos = next_pos
		# Add a bit more lean for the next segment
		lean += Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
			
	st.generate_normals()
	var trunk_mesh = st.commit()
	
	# LEAVES
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_mat = ShaderMaterial.new()
	leaf_mat.shader = load("res://shaders/bush.gdshader")
	# Natural desaturated green instead of fluo
	leaf_mat.set_shader_parameter("albedo", Color("#4a7023"))
	leaf_mat.set_shader_parameter("wind_speed", 1.0)
	leaf_mat.set_shader_parameter("wind_strength", 0.1) # Lowered for subtlety
	st.set_material(leaf_mat)
	
	var num_leaves = 6
	for l in range(num_leaves):
		var angle = (float(l) / num_leaves) * TAU
		var w = 0.6
		var l_len = 2.5
		
		var p_start = curr_pos
		var p_end = curr_pos + Vector3(cos(angle) * l_len, -1.0, sin(angle) * l_len)
		var right = Vector3.UP.cross((p_end - p_start).normalized()).normalized() * (w / 2.0)
		
		var v1 = p_start - right
		var v2 = p_start + right
		var v3 = p_end - right * 0.2
		var v4 = p_end + right * 0.2
		
		# Set vertex color Alpha as wind weight (0 = anchored at trunk, 1 = tip sways)
		st.set_color(Color(1, 1, 1, 0.0)) # Base
		st.add_vertex(v1)
		st.set_color(Color(1, 1, 1, 0.0)) # Base
		st.add_vertex(v2)
		st.set_color(Color(1, 1, 1, 1.0)) # Tip
		st.add_vertex(v3)
		
		st.set_color(Color(1, 1, 1, 0.0)) # Base
		st.add_vertex(v2)
		st.set_color(Color(1, 1, 1, 1.0)) # Tip
		st.add_vertex(v4)
		st.set_color(Color(1, 1, 1, 1.0)) # Tip
		st.add_vertex(v3)
		
	st.generate_normals()
	var leaves_mesh = st.commit()
	
	# COCONUTS (1-5 per tree)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coco_mat = StandardMaterial3D.new()
	coco_mat.albedo_color = Color("#5d3a1a") # Nut brown
	coco_mat.roughness = 0.9
	st.set_material(coco_mat)
	st.set_color(Color(1, 1, 1, 0.0)) # NO wind for coconuts
	
	var num_cocos = rng.randi_range(1, 5)
	for c in range(num_cocos):
		var coco_angle = (float(c) / num_cocos) * TAU + rng.randf()
		var coco_r = 0.15
		var coco_dist = 0.15
		var c_pos = curr_pos + Vector3(cos(coco_angle) * coco_dist, -0.1, sin(coco_angle) * coco_dist)
		
		# Tiny octahedron for coconut
		var cv: Array[Vector3] = [
			Vector3(0, 1, 0) * coco_r, Vector3(0, -1, 0) * coco_r,
			Vector3(1, 0, 0) * coco_r, Vector3(-1, 0, 0) * coco_r,
			Vector3(0, 0, 1) * coco_r, Vector3(0, 0, -1) * coco_r
		]
		var ct = [0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 4, 2, 1, 3, 4, 1, 5, 3, 1, 2, 5]
		for idx in range(0, ct.size(), 3):
			st.add_vertex(c_pos + cv[ct[idx]])
			st.add_vertex(c_pos + cv[ct[idx + 1]])
			st.add_vertex(c_pos + cv[ct[idx + 2]])
			
	st.generate_normals()
	var coco_mesh = st.commit()
	
	var final_mesh = ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(0, trunk_mat)
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(1, leaf_mat)
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coco_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(2, coco_mat)
	
	return final_mesh
