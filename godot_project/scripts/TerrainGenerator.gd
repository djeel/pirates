extends Node3D

# Constants
const CHUNK_SIZE = 256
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

func _ready():
	print("TerrainGenerator: _ready started")
	# Configure Noise
	if not noise:
		noise = FastNoiseLite.new()
		
	noise.seed = randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.01
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	
	# Create Material
	var shader = load("res://shaders/terrain.gdshader")
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	
	print("TerrainGenerator: Generating terrain...")
	generate_terrain()
	
	print("TerrainGenerator: Creating collision...")
	create_collision()
	
	print("TerrainGenerator: Generating vegetation...")
	generate_vegetation()
	
	create_water()
	create_seabed()
	
	print("TerrainGenerator: Done")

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
	seabed_mat.albedo_color = Color("#1a2a1a") # Dark deep sea bottom
	
	var seabed_visual = MeshInstance3D.new()
	seabed_visual.mesh = seabed_mesh
	seabed_visual.material_override = seabed_mat
	seabed_visual.position = Vector3(0, SEABED_LEVEL - 0.1, 0)
	add_child(seabed_visual)

class IslandDef:
	var x: float
	var z: float
	var radius: float
	var island_seed: int
	var shape: String
	var rotation: float
	var elongation: float

var islands: Array[IslandDef] = []

func _init_islands():
	islands.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	var main_island = IslandDef.new()
	main_island.x = 0
	main_island.z = 0
	main_island.radius = CHUNK_SIZE * 0.25 # Slightly larger island
	main_island.island_seed = rng.randi()
	main_island.shape = "blob"
	main_island.rotation = rng.randf() * TAU
	main_island.elongation = 1.3
	islands.append(main_island)

func generate_terrain():
	_init_islands()
	if mesh_instance:
		mesh_instance.queue_free()
	mesh_instance = MeshInstance3D.new()
	add_child(mesh_instance)
	
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var steps: int = int(CHUNK_SIZE / STEP_SIZE)
	for zi in range(steps - 1):
		for xi in range(steps - 1):
			var x_start = xi * STEP_SIZE - CHUNK_SIZE / 2.0
			var z_start = zi * STEP_SIZE - CHUNK_SIZE / 2.0
			
			var h1 = get_height_at(x_start, z_start)
			var h2 = get_height_at(x_start + STEP_SIZE, z_start)
			var h3 = get_height_at(x_start, z_start + STEP_SIZE)
			var h4 = get_height_at(x_start + STEP_SIZE, z_start + STEP_SIZE)
			
			# Triangle 1
			add_vertex_simple(x_start, z_start, h1)
			add_vertex_simple(x_start + STEP_SIZE, z_start, h2)
			add_vertex_simple(x_start, z_start + STEP_SIZE, h3)
			# Triangle 2
			add_vertex_simple(x_start + STEP_SIZE, z_start, h2)
			add_vertex_simple(x_start + STEP_SIZE, z_start + STEP_SIZE, h4)
			add_vertex_simple(x_start, z_start + STEP_SIZE, h3)
	
	surface_tool.generate_normals()
	mesh_instance.mesh = surface_tool.commit()
	mesh_instance.material_override = terrain_material

func add_vertex_simple(px, pz, ph):
	surface_tool.set_uv(Vector2(px, pz))
	surface_tool.add_vertex(Vector3(px, ph, pz))

const HEIGHT_SNAP = 0.1 # Real-time smoothing

func get_height_at(px: float, pz: float) -> float:
	var max_h = SEABED_LEVEL
	for island in islands:
		var dx = px - island.x
		var dz = pz - island.z
		var dist = sqrt(dx * dx + dz * dz)
		var norm_dist = dist / (island.radius * 2.5)
		
		if norm_dist < 1.0:
			var h = lerp(8.0, SEABED_LEVEL, pow(norm_dist, 2.0))
			h += noise.get_noise_2d(px, pz) * 2.5
			if h > max_h: max_h = h
			
	return snapped(max_h, HEIGHT_SNAP)

func create_collision():
	mesh_instance.create_trimesh_collision()

func generate_vegetation():
	for child in get_children():
		if child.name == "GrassContainer" or child is MultiMeshInstance3D:
			child.queue_free()
	
	generate_palm_trees()
	generate_grass()

func generate_palm_trees():
	var tree_mesh = create_palm_mesh()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_mesh
	mm.instance_count = 1000 # Lush island
	
	var count = 0
	var rng = RandomNumberGenerator.new()
	rng.seed = noise.seed
	
	# Use a grid with jitter for better coverage
	for z in range(0, CHUNK_SIZE, 5):
		for x in range(0, CHUNK_SIZE, 5):
			if count >= mm.instance_count: break
			
			var cx = x - CHUNK_SIZE / 2.0
			var cz = z - CHUNK_SIZE / 2.0
			
			# Jitter
			var ox = rng.randf_range(-2.0, 2.0)
			var oz = rng.randf_range(-2.0, 2.0)
			
			var h = get_height_at(cx + ox, cz + oz)
			
			if h > 1.2 and h < 8.0:
				var v_n = noise.get_noise_2d((cx + ox) * 3.0, (cz + oz) * 3.0)
				if v_n > 0.0: # Moderate density
					var pos = Vector3(cx + ox, h, cz + oz)
					var basis = Basis().rotated(Vector3.UP, rng.randf() * TAU)
					var s = 1.0 + rng.randf() * 1.0 # Larger scale
					basis = basis.scaled(Vector3(s, s, s))
					
					mm.set_instance_transform(count, Transform3D(basis, pos))
					count += 1
			
	mm.visible_instance_count = count
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	# Add custom name for easy identification
	mmi.name = "PalmTreeInstances"
	add_child(mmi)
	print("TerrainGenerator: Spawned ", count, " palm trees")

func generate_grass():
	if not has_node("/root/SimpleGrass"): return
	var GrassClass = load("res://addons/simplegrasstextured/grass.gd")
	if not GrassClass: return
	
	var grass_container = Node3D.new()
	grass_container.name = "GrassContainer"
	add_child(grass_container)
	
	var grass = GrassClass.new()
	grass_container.add_child(grass)
	# CRITICAL: Enable after adding to scene
	grass.set_process(true)
	
	# Resources
	grass.mesh = load("res://addons/simplegrasstextured/default_mesh.tres")
	grass.texture_albedo = load("res://addons/simplegrasstextured/textures/grassbushcc008.png")
	
	grass.albedo = Color(0.15, 0.45, 0.08) # Rich green
	grass.scale_h = 2.0 # MUCH bigger to "cover" the sol
	grass.scale_w = 1.5 # MUCH wider
	grass.sgt_dist_min = 0.1
	
	var transforms: Array[Transform3D] = []
	var grass_rng = RandomNumberGenerator.new()
	grass_rng.seed = noise.seed + 999
	
	for z in range(0, CHUNK_SIZE, 1.0): # Ultra dense grid
		for x in range(0, CHUNK_SIZE, 1.0):
			var cx = x - CHUNK_SIZE / 2.0
			var cz = z - CHUNK_SIZE / 2.0
			
			# Jitter to avoid row look
			var ox = grass_rng.randf_range(-0.5, 0.5)
			var oz = grass_rng.randf_range(-0.5, 0.5)
			var fx = cx + ox
			var fz = cz + oz
			
			var h = get_height_at(fx, fz)
			
			if h > 0.8 and h < 9.0:
				var n = noise.get_noise_2d(fx * 7.0, fz * 7.0)
				if n > -0.6: # High coverage
					var pos = Vector3(fx, h + 0.1, fz)
					var basis = Basis().rotated(Vector3.UP, grass_rng.randf() * TAU)
					var s = 0.8 + grass_rng.randf() * 0.7
					basis = basis.scaled(Vector3(s, s, s))
					transforms.append(Transform3D(basis, pos))
	
	if transforms.size() > 0:
		grass.add_grass_batch(transforms)
		print("TerrainGenerator: Spawned ", transforms.size(), " grass blades")

func create_palm_mesh() -> ArrayMesh:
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
		
		st.set_normal(Vector3(cos(theta1), 0, sin(theta1))) # Flat shading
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
	
	var num_leaves = 6 # One more for luck
	for l in range(num_leaves):
		var angle = (float(l) / num_leaves) * TAU
		var w = 0.5 # Wider leaves
		var leaf_length = 2.5 # Longer leaves
		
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
		
		# Top
		st.set_normal(up)
		st.add_vertex(v1); st.add_vertex(v2); st.add_vertex(v3)
		st.add_vertex(v2); st.add_vertex(v4); st.add_vertex(v3)
		# Bottom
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
