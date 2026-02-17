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
	_create_bush_variants()
	generate_bushes()
	generate_driftwood()

# --- PALM TREES ---

func generate_palm_trees():
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	var trees_root = Node3D.new()
	trees_root.name = "PalmTrees"
	add_child(trees_root)
	
	var count = 0
	var max_trees = 1200 # Balanced density vs physics cost
	var half = CHUNK_SIZE / 2.0
	
	for z in range(0, CHUNK_SIZE, 5):
		for x in range(0, CHUNK_SIZE, 5):
			if count >= max_trees: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-2.5, 2.5)
			var oz = rng.randf_range(-2.5, 2.5)
			var h = get_height_at(cx + ox, cz + oz)
			
			if h > 1.2 and h < 8.0:
				var v_n = noise.get_noise_2d((cx + ox) * 3.0, (cz + oz) * 3.0)
				if v_n > 0.0:
					var tree_node = _create_collidable_palm(rng)
					tree_node.position = Vector3(cx + ox, h, cz + oz)
					trees_root.add_child(tree_node)
					count += 1
			
	print("TerrainGenerator: Spawned ", count, " physical curved palm trees")

func _create_collidable_palm(rng: RandomNumberGenerator) -> StaticBody3D:
	var tree_body = StaticBody3D.new()
	
	var mesh_inst = MeshInstance3D.new()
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
	rng.seed = noise.seed + 100
	
	# Group rocks in a container for easy cleanup
	var rocks_root = Node3D.new()
	rocks_root.name = "Rocks"
	add_child(rocks_root)
	
	var half = CHUNK_SIZE / 2.0
	var count = 0
	var max_rocks = 600 # Limiting for performance since we now have collision nodes
	
	# Use a coarser grid for rock placement to keep node count sane
	for z in range(0, CHUNK_SIZE, 8):
		for x in range(0, CHUNK_SIZE, 8):
			if count >= max_rocks: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-3.5, 3.5)
			var oz = rng.randf_range(-3.5, 3.5)
			var h = get_height_at(cx + ox, cz + oz)
			
			var rock_noise = noise.get_noise_2d((cx + ox) * 4.0, (cz + oz) * 4.0)
			var cluster_noise = noise.get_noise_2d((cx + ox) * 0.5, (cz + oz) * 0.5)
			
			var place = false
			if h > -1.0 and h < 1.5 and rock_noise > 0.3:
				place = true # Beach
			elif h > 4.0 and h < 8.0 and (rock_noise > 0.15 or cluster_noise > 0.45):
				place = true # Peaks
				
			if place:
				var rock_node = _create_collidable_rock(rng)
				rock_node.position = Vector3(cx + ox, h - 0.2, cz + oz)
				rocks_root.add_child(rock_node)
				count += 1
	
	print("TerrainGenerator: Spawned ", count, " collidable rocks")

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
	rock_mat.roughness = 0.9
	st_rock.set_material(rock_mat)
	
	var st_moss = SurfaceTool.new()
	st_moss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var moss_mat = StandardMaterial3D.new()
	moss_mat.albedo_color = Color(0.2, 0.3, 0.1) # Natural moss
	moss_mat.roughness = 1.0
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
	
	var bushes_root = Node3D.new()
	bushes_root.name = "Bushes"
	add_child(bushes_root)
	
	var count = 0
	var max_bushes = 1000 # Increased since no collision cost
	var half = CHUNK_SIZE / 2.0
	
	for z in range(0, CHUNK_SIZE, 5): # Denser grid for variety
		for x in range(0, CHUNK_SIZE, 5):
			if count >= max_bushes: break
			
			var cx = x - half
			var cz = z - half
			var ox = rng.randf_range(-2.5, 2.5)
			var oz = rng.randf_range(-2.5, 2.5)
			var h = get_height_at(cx + ox, cz + oz)
			
			if h > 1.5 and h < 6.5:
				var bush_noise = noise.get_noise_2d((cx + ox) * 6.0, (cz + oz) * 6.0)
				var tree_noise = noise.get_noise_2d((cx + ox) * 3.0, (cz + oz) * 3.0)
				
				if bush_noise > 0.12 or tree_noise > 0.35:
					var mesh_inst = MeshInstance3D.new()
					mesh_inst.mesh = bush_variants[rng.randi() % bush_variants.size()]
					mesh_inst.position = Vector3(cx + ox, h, cz + oz)
					
					var s = rng.randf_range(1.0, 2.8)
					mesh_inst.scale = Vector3(s, s * rng.randf_range(0.7, 1.2), s)
					
					# Random tilts on all axes for overgrown look
					mesh_inst.rotation_degrees = Vector3(
						rng.randf_range(-15, 15),
						rng.randf() * 360.0,
						rng.randf_range(-15, 15)
					)
					
					bushes_root.add_child(mesh_inst)
					count += 1
	
	print("TerrainGenerator: Spawned ", count, " non-solid varied bushes")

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
	
	var height = 4.5
	var r_base = 0.3
	var r_top = 0.15
	var num_segs = 4 # More segments for smoother slight curve
	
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
		
	var leaves_mesh = st.commit()
	
	# COCONUTS (1-5 per tree)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coco_mat = StandardMaterial3D.new()
	coco_mat.albedo_color = Color("#5d3a1a") # Nut brown
	coco_mat.roughness = 0.9
	st.set_material(coco_mat)
	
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
