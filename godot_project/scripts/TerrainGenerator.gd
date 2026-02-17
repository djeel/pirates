extends Node3D

# Constants
const CHUNK_SIZE = 512
const STEP_SIZE = 1.0
const TERRAIN_HEIGHT = 20.0
const WATER_LEVEL = 0.0
const SEABED_LEVEL = -15.0

# Noise Setup
var noise = FastNoiseLite.new()

# Mesh Data
var mesh_instance: MeshInstance3D
var surface_tool = SurfaceTool.new()

# Material
var terrain_material: ShaderMaterial

# Save path
const SAVE_PATH = "user://save.cfg"

# Spawn data (set during generation)
var beach_spawn_pos: Vector3 = Vector3(0, 5, -40)
var raft_spawn_pos: Vector3 = Vector3(0, 0, -55)

func _ready():
	print("TerrainGenerator: _ready started")
	var seed_value = _load_seed()
	
	if not noise:
		noise = FastNoiseLite.new()
		
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.01
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	
	var shader = load("res://shaders/terrain.gdshader")
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	
	print("TerrainGenerator: Generating terrain (seed: ", seed_value, ")...")
	generate_terrain()
	
	print("TerrainGenerator: Creating collision...")
	create_collision()
	
	print("TerrainGenerator: Finding spawn points...")
	_find_spawn_points()
	_apply_spawn_positions()
	
	print("TerrainGenerator: Generating props...")
	generate_vegetation()
	
	create_water()
	create_seabed()
	
	print("TerrainGenerator: Done")

func _input(event):
	if event.is_action_pressed("regenerate"):
		regenerate_world()

func regenerate_world():
	print("TerrainGenerator: Regenerating world...")
	for child in get_children():
		child.queue_free()
	
	mesh_instance = null
	noise.seed = randi()
	_save_seed(noise.seed)
	
	generate_terrain()
	create_collision()
	_find_spawn_points()
	_apply_spawn_positions()
	generate_vegetation()
	create_water()
	create_seabed()
	
	print("TerrainGenerator: World regenerated with seed: ", noise.seed)

# --- Spawn Points ---

func _find_spawn_points():
	# Walk outward from island center to find the beach (h near 0.5-1.5)
	var main = islands[0]
	var best_beach = Vector3(main.x, 2.0, main.z - 40.0)
	var best_raft = Vector3(main.x, -0.3, main.z - 55.0)
	
	# Try multiple angles to find a good beach spot
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 999
	var best_angle = 0.0
	
	for i in range(16):
		var angle = (float(i) / 16.0) * TAU
		# Walk from center outward
		for dist_step in range(10, int(main.radius * 3), 2):
			var px = main.x + cos(angle) * float(dist_step)
			var pz = main.z + sin(angle) * float(dist_step)
			var h = get_height_at(px, pz)
			
			if h > 0.3 and h < 1.5:
				best_beach = Vector3(px, h + 0.5, pz)
				# Raft a bit further out in water
				var raft_px = main.x + cos(angle) * float(dist_step + 12)
				var raft_pz = main.z + sin(angle) * float(dist_step + 12)
				best_raft = Vector3(raft_px, -0.3, raft_pz)
				best_angle = angle
				break
		if best_beach.y < 3.0:
			break
	
	beach_spawn_pos = best_beach
	raft_spawn_pos = best_raft
	print("TerrainGenerator: Beach spawn at ", beach_spawn_pos)
	print("TerrainGenerator: Raft spawn at ", raft_spawn_pos)

func _apply_spawn_positions():
	# Move player and raft to computed spawn points
	await get_tree().process_frame
	
	var player = get_node_or_null("/root/Main/Player")
	if player:
		player.global_position = beach_spawn_pos + Vector3(0, 1, 0)
		print("TerrainGenerator: Player moved to beach")
	
	var raft = get_node_or_null("/root/Main/Raft")
	if raft:
		raft.global_position = raft_spawn_pos
		print("TerrainGenerator: Raft moved to water")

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
	water_mesh.size = Vector2(2000, 2000)
	
	var water_shader = load("res://shaders/water.gdshader")
	var water_mat = ShaderMaterial.new()
	water_mat.shader = water_shader
	
	water_mat.set_shader_parameter("shallow_color", Color(0.22, 0.65, 0.85, 0.7))
	water_mat.set_shader_parameter("deep_color", Color(0.05, 0.25, 0.45, 0.9))
	
	var water_instance = MeshInstance3D.new()
	water_instance.mesh = water_mesh
	water_instance.position.y = -0.1
	water_instance.material_override = water_mat
	add_child(water_instance)

func create_seabed():
	var seabed_mesh = PlaneMesh.new()
	seabed_mesh.size = Vector2(2000, 2000)
	
	var seabed_mat = StandardMaterial3D.new()
	seabed_mat.albedo_color = Color("#1a2a1a")
	
	var seabed_visual = MeshInstance3D.new()
	seabed_visual.mesh = seabed_mesh
	seabed_visual.material_override = seabed_mat
	seabed_visual.position = Vector3(0, SEABED_LEVEL - 0.1, 0)
	add_child(seabed_visual)

# --- Island System ---

class IslandDef:
	var x: float
	var z: float
	var radius: float
	var island_seed: int
	var shape: String
	var rotation: float
	var elongation: float
	var height_mult: float

var islands: Array[IslandDef] = []

func _init_islands():
	islands.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	var main_island = IslandDef.new()
	main_island.x = 0
	main_island.z = 0
	main_island.radius = CHUNK_SIZE * 0.12
	main_island.island_seed = rng.randi()
	main_island.shape = "blob"
	main_island.rotation = rng.randf() * TAU
	main_island.elongation = 1.3
	main_island.height_mult = 1.0
	islands.append(main_island)
	
	var num_secondary = rng.randi_range(4, 6)
	# Spread islands evenly around, close enough to be reachable by raft
	for i in range(num_secondary):
		var island = IslandDef.new()
		# Distribute evenly with some jitter
		var base_angle = (float(i) / num_secondary) * TAU
		var angle = base_angle + rng.randf_range(-0.3, 0.3)
		var dist = rng.randf_range(100.0, 180.0)
		island.x = cos(angle) * dist
		island.z = sin(angle) * dist
		island.radius = rng.randf_range(30.0, 55.0) # Bigger islands
		island.island_seed = rng.randi()
		island.shape = "blob"
		island.rotation = rng.randf() * TAU
		island.elongation = rng.randf_range(1.0, 1.6)
		island.height_mult = rng.randf_range(0.6, 1.0)
		islands.append(island)
	
	print("TerrainGenerator: Generated ", islands.size(), " islands")
	for idx in range(islands.size()):
		var isl = islands[idx]
		print("  Island ", idx, ": pos=(", int(isl.x), ", ", int(isl.z), ") radius=", int(isl.radius))

# --- Terrain Generation ---

func generate_terrain():
	_init_islands()
	if mesh_instance:
		mesh_instance.queue_free()
	mesh_instance = MeshInstance3D.new()
	add_child(mesh_instance)
	
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var half = CHUNK_SIZE / 2.0
	var steps: int = int(CHUNK_SIZE / STEP_SIZE)
	var cull_threshold = SEABED_LEVEL + 0.5 # Skip quads at pure seabed level
	for zi in range(steps - 1):
		for xi in range(steps - 1):
			var x_start = xi * STEP_SIZE - half
			var z_start = zi * STEP_SIZE - half
			
			var h1 = get_height_at(x_start, z_start)
			var h2 = get_height_at(x_start + STEP_SIZE, z_start)
			var h3 = get_height_at(x_start, z_start + STEP_SIZE)
			var h4 = get_height_at(x_start + STEP_SIZE, z_start + STEP_SIZE)
			
			# Skip quads entirely underwater (eliminates square seabed edge)
			if h1 <= cull_threshold and h2 <= cull_threshold and h3 <= cull_threshold and h4 <= cull_threshold:
				continue
			
			add_vertex_simple(x_start, z_start, h1)
			add_vertex_simple(x_start + STEP_SIZE, z_start, h2)
			add_vertex_simple(x_start, z_start + STEP_SIZE, h3)
			
			add_vertex_simple(x_start + STEP_SIZE, z_start, h2)
			add_vertex_simple(x_start + STEP_SIZE, z_start + STEP_SIZE, h4)
			add_vertex_simple(x_start, z_start + STEP_SIZE, h3)
	
	surface_tool.generate_normals()
	mesh_instance.mesh = surface_tool.commit()
	mesh_instance.material_override = terrain_material

func add_vertex_simple(px, pz, ph):
	surface_tool.set_uv(Vector2(px, pz))
	surface_tool.add_vertex(Vector3(px, ph, pz))

const HEIGHT_SNAP = 0.1

func get_height_at(px: float, pz: float) -> float:
	var max_h = SEABED_LEVEL
	for island in islands:
		var dx = px - island.x
		var dz = pz - island.z
		
		var cos_r = cos(island.rotation)
		var sin_r = sin(island.rotation)
		var rx = dx * cos_r - dz * sin_r
		var rz = dx * sin_r + dz * cos_r
		rx /= island.elongation
		
		var dist = sqrt(rx * rx + rz * rz)
		var norm_dist = dist / (island.radius * 2.5)
		
		if norm_dist < 1.0:
			var base_height = 8.0 * island.height_mult
			var h = lerp(base_height, SEABED_LEVEL, pow(norm_dist, 2.0))
			h += noise.get_noise_2d(px, pz) * 2.5
			if h > max_h: max_h = h
			
	return snapped(max_h, HEIGHT_SNAP)

func create_collision():
	mesh_instance.create_trimesh_collision()

# --- Vegetation & Props ---

func generate_vegetation():
	for child in get_children():
		if child is MultiMeshInstance3D:
			child.queue_free()
	
	generate_palm_trees()
	generate_rocks()
	generate_bushes()
	generate_driftwood()

# --- PALM TREES ---

func generate_palm_trees():
	var tree_mesh = _create_palm_mesh()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_mesh
	mm.instance_count = 3000
	
	var count = 0
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	var half = CHUNK_SIZE / 2.0
	for z in range(0, CHUNK_SIZE, 4):
		for x in range(0, CHUNK_SIZE, 4):
			if count >= mm.instance_count: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-2.0, 2.0)
			var oz = rng.randf_range(-2.0, 2.0)
			var h = get_height_at(cx + ox, cz + oz)
			
			if h > 1.2 and h < 8.0:
				var v_n = noise.get_noise_2d((cx + ox) * 3.0, (cz + oz) * 3.0)
				if v_n > 0.0:
					var pos = Vector3(cx + ox, h, cz + oz)
					var basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
					var s = 1.0 + rng.randf() * 1.0
					basis = basis.scaled(Vector3(s, s, s))
					mm.set_instance_transform(count, Transform3D(basis, pos))
					count += 1
			
	mm.visible_instance_count = count
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.name = "PalmTreeInstances"
	add_child(mmi)
	print("TerrainGenerator: Spawned ", count, " palm trees")

# --- ROCKS ---

func generate_rocks():
	var rock_mesh = _create_rock_mesh()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	mm.instance_count = 2000
	
	var count = 0
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 100
	
	var half = CHUNK_SIZE / 2.0
	for z in range(0, CHUNK_SIZE, 5):
		for x in range(0, CHUNK_SIZE, 5):
			if count >= mm.instance_count: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-2.5, 2.5)
			var oz = rng.randf_range(-2.5, 2.5)
			var h = get_height_at(cx + ox, cz + oz)
			
			# Rocks on beaches (0.2-1.5), slopes (3-8), and underwater near shore (-1 to 0.2)
			var place = false
			# Cellular noise for clumping (rocks like to group)
			var rock_noise = noise.get_noise_2d((cx + ox) * 4.0, (cz + oz) * 4.0)
			var cluster_noise = noise.get_noise_2d((cx + ox) * 0.5, (cz + oz) * 0.5) # Large clusters
			
			if h > -1.0 and h < 1.5 and rock_noise > 0.25:
				place = true # Beach/shore rocks
			elif h > 4.0 and h < 8.0 and (rock_noise > 0.1 or cluster_noise > 0.4):
				place = true # Mountain/Cliff outcroppings
			
			if place:
				var pos = Vector3(cx + ox, h - 0.2, cz + oz) # Slightly deeper in ground
				var basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
				# Tilt rocks more organically
				basis = basis.rotated(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
				basis = basis.rotated(Vector3.FORWARD, rng.randf_range(-0.5, 0.5))
				
				# Scale: very small to huge boulders
				var size_roll = rng.randf()
				var s: float
				if size_roll < 0.5:
					s = rng.randf_range(0.2, 1.2) # Small rocks
				elif size_roll < 0.8:
					s = rng.randf_range(1.5, 3.5) # Medium
				else:
					s = rng.randf_range(4.0, 9.0) # Massive crags
				
				# Non-uniform scaling for rocky look
				var sx = s * rng.randf_range(0.8, 1.4)
				var sy = s * rng.randf_range(0.5, 1.2)
				var sz = s * rng.randf_range(0.8, 1.4)
				basis = basis.scaled(Vector3(sx, sy, sz))
				
				mm.set_instance_transform(count, Transform3D(basis, pos))
				count += 1
	
	mm.visible_instance_count = count
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.name = "RockInstances"
	add_child(mmi)
	print("TerrainGenerator: Spawned ", count, " rocks")

func _create_rock_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var rock_mat = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.42, 0.4, 0.38)
	rock_mat.roughness = 0.9
	st.set_material(rock_mat)
	
	# Create a "shattered" look using noise displacement on segments
	var rock_noise = FastNoiseLite.new()
	rock_noise.seed = 123
	rock_noise.frequency = 0.1
	
	# A sphere-like box mesh
	var res = 3
	var verts: Array[Vector3] = []
	
	# Generate points on a cube and project to sphere with noise
	for side in range(6):
		for y in range(res + 1):
			for x in range(res + 1):
				var u = float(x) / res * 2.0 - 1.0
				var v = float(y) / res * 2.0 - 1.0
				var p: Vector3
				match side:
					0: p = Vector3(u, v, 1.0)
					1: p = Vector3(u, v, -1.0)
					2: p = Vector3(1.0, u, v)
					3: p = Vector3(-1.0, u, v)
					4: p = Vector3(u, 1.0, v)
					5: p = Vector3(u, -1.0, v)
				
				p = p.normalized() * 0.5
				# Apply jagged noise to vertices
				var dist = rock_noise.get_noise_3dv(p * 15.0) * 0.25
				p += p.normalized() * dist
				verts.append(p)
	
	# Add faces (approximate for the 6 sides)
	var per_side = (res + 1) * (res + 1)
	for side in range(6):
		var offset = side * per_side
		for y in range(res):
			for x in range(res):
				var i = offset + y * (res + 1) + x
				# Triangle 1
				st.add_vertex(verts[i])
				st.add_vertex(verts[i + 1])
				st.add_vertex(verts[i + res + 1])
				# Triangle 2
				st.add_vertex(verts[i + 1])
				st.add_vertex(verts[i + res + 2])
				st.add_vertex(verts[i + res + 1])
	
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

# --- BUSHES ---

func generate_bushes():
	var bush_mesh = _create_bush_mesh()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bush_mesh
	mm.instance_count = 1500
	
	var count = 0
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed + 200
	
	var half = CHUNK_SIZE / 2.0
	for z in range(0, CHUNK_SIZE, 5):
		for x in range(0, CHUNK_SIZE, 5):
			if count >= mm.instance_count: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-2.0, 2.0)
			var oz = rng.randf_range(-2.0, 2.0)
			var h = get_height_at(cx + ox, cz + oz)
			
			# Bushes on grassy areas
			if h > 1.5 and h < 5.5:
				var bush_noise = noise.get_noise_2d((cx + ox) * 6.0, (cz + oz) * 6.0)
				# Proximity to trees: bushes like to grow near palm trees
				var tree_noise = noise.get_noise_2d((cx + ox) * 3.0, (cz + oz) * 3.0)
				
				if bush_noise > 0.1 or tree_noise > 0.4:
					var pos = Vector3(cx + ox, h, cz + oz)
					var basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
					var s = rng.randf_range(0.8, 2.0)
					var sy = rng.randf_range(0.5, 1.2)
					basis = basis.scaled(Vector3(s, sy, s))
					mm.set_instance_transform(count, Transform3D(basis, pos))
					count += 1
	
	mm.visible_instance_count = count
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.name = "BushInstances"
	add_child(mmi)
	print("TerrainGenerator: Spawned ", count, " bushes")

func _create_bush_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var bush_mat = StandardMaterial3D.new()
	bush_mat.albedo_color = Color(0.15, 0.45, 0.1) # Vibrant tropical green
	bush_mat.roughness = 0.8
	bush_mat.cull_mode = StandardMaterial3D.CULL_DISABLED # Double sided leaves
	st.set_material(bush_mat)
	
	var bush_rng = RandomNumberGenerator.new()
	bush_rng.seed = 99
	
	# Volumetric quads for "leafy" bush look
	for i in range(12):
		var angle = (float(i) / 12.0) * TAU
		var p1 = Vector3(cos(angle) * 0.5, 0, sin(angle) * 0.5)
		var p2 = Vector3(cos(angle + PI) * 0.2, 0.8 + bush_rng.randf_range(-0.2, 0.2), sin(angle + PI) * 0.2)
		var p3 = Vector3(cos(angle + PI / 2) * 0.3, 0.4, sin(angle + PI / 2) * 0.3)
		
		# Leaf-like triangle
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p3)
		
		# Another set of planes
		var tilt = bush_rng.randf() * TAU
		var v1 = Vector3(cos(tilt), 0.2, sin(tilt)) * 0.4
		var v2 = Vector3(cos(tilt + 2.0), 0.6, sin(tilt + 2.0)) * 0.5
		var v3 = Vector3(0, 0.5, 0)
		st.add_vertex(v1); st.add_vertex(v2); st.add_vertex(v3)
	
	st.generate_normals()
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
					var basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
					# Lay flat with slight tilt
					basis = basis.rotated(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
					var s = rng.randf_range(0.4, 1.2)
					basis = basis.scaled(Vector3(s, s * 0.6, s))
					mm.set_instance_transform(count, Transform3D(basis, pos))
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

func _create_palm_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	
	# TRUNK
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_mat = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#8b5a2b")
	trunk_mat.roughness = 1.0
	st.set_material(trunk_mat)
	
	var segments = 5
	var height = 3.5
	var r_base = 0.3
	var r_top = 0.15
	
	for j in range(segments):
		var theta1 = (float(j) / segments) * TAU
		var theta2 = (float(j + 1) / segments) * TAU
		
		var p1 = Vector3(cos(theta1) * r_base, 0, sin(theta1) * r_base)
		var p2 = Vector3(cos(theta2) * r_base, 0, sin(theta2) * r_base)
		var p3 = Vector3(cos(theta1) * r_top, height, sin(theta1) * r_top)
		var p4 = Vector3(cos(theta2) * r_top, height, sin(theta2) * r_top)
		
		st.set_normal(Vector3(cos(theta1), 0, sin(theta1)))
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p3)
		
		st.add_vertex(p2)
		st.add_vertex(p4)
		st.add_vertex(p3)
			
	var trunk_mesh = st.commit()
	
	# LEAVES
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_mat = StandardMaterial3D.new()
	leaf_mat.albedo_color = Color("#5fa926")
	leaf_mat.roughness = 1.0
	st.set_material(leaf_mat)
	
	var num_leaves = 6
	for l in range(num_leaves):
		var angle = (float(l) / num_leaves) * TAU
		var w = 0.5
		var leaf_length = 2.5
		
		var center = Vector3(0, height, 0)
		var dir = Vector3(cos(angle), -0.25, sin(angle)).normalized()
		var right = Vector3.UP.cross(dir).normalized()
		var up = dir.cross(right).normalized()
		
		var p_start = center + dir * 0.2
		var p_end = center + dir * leaf_length
		
		var v1 = p_start - right * w / 2.0
		var v2 = p_start + right * w / 2.0
		var v3 = p_end - right * 0.1
		var v4 = p_end + right * 0.1
		
		st.set_normal(up)
		st.add_vertex(v1); st.add_vertex(v2); st.add_vertex(v3)
		st.add_vertex(v2); st.add_vertex(v4); st.add_vertex(v3)
		st.set_normal(-up)
		st.add_vertex(v2); st.add_vertex(v1); st.add_vertex(v3)
		st.add_vertex(v2); st.add_vertex(v3); st.add_vertex(v4)

	var leaves_mesh = st.commit()
	
	var final_mesh = ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(0, trunk_mat)
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(1, leaf_mat)
	
	return final_mesh
