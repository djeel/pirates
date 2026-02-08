extends Node3D

# Constants
const CHUNK_SIZE = 256
const STEP_SIZE = 1.0 # Keep at 1.0 for performance
const TERRAIN_HEIGHT = 20.0
const WATER_LEVEL = 0.0
const SEABED_LEVEL = -15.0

# Noise Setup
var noise = FastNoiseLite.new()

# Mesh Data
var mesh_instance: MeshInstance3D
var surface_tool = SurfaceTool.new()

# Material
var terrain_material: StandardMaterial3D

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
	terrain_material = StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	terrain_material.metallic = 0.0
	
	print("TerrainGenerator: Generating terrain...")
	# Generate Terrain
	generate_terrain()
	
	print("TerrainGenerator: Creating collision...")
	# Add Collision
	create_collision()
	
	# Generate Vegetation
	generate_vegetation()
	
	# Generate Water
	create_water()
	
	# Generate Infinite Seabed (Safety Net)
	create_seabed()
	
	print("TerrainGenerator: Done")

func create_water():
	var water_mesh = PlaneMesh.new()
	water_mesh.size = Vector2(2000, 2000)
	water_mesh.subdivide_width = 100 # Subdivisions for wave displacement
	water_mesh.subdivide_depth = 100
	
	# Load stylized water shader
	var water_shader = load("res://shaders/water.gdshader")
	var water_mat = ShaderMaterial.new()
	water_mat.shader = water_shader
	
	# Shader parameters (can be tweaked)
	water_mat.set_shader_parameter("shallow_color", Color(0.22, 0.65, 0.85, 0.7))
	water_mat.set_shader_parameter("deep_color", Color(0.05, 0.25, 0.45, 0.9))
	water_mat.set_shader_parameter("foam_color", Color(1.0, 1.0, 1.0, 1.0))
	water_mat.set_shader_parameter("wave_speed", 0.5)
	water_mat.set_shader_parameter("wave_height", 0.3)
	water_mat.set_shader_parameter("wave_freq", 2.0)
	water_mat.set_shader_parameter("foam_amount", 0.4)
	water_mat.set_shader_parameter("color_bands", 4.0)
	
	water_mesh.material = water_mat
	
	var water_instance = MeshInstance3D.new()
	water_instance.mesh = water_mesh
	water_instance.position.y = -0.1 # Slightly below Y=0 to avoid Z-fighting
	add_child(water_instance)

func create_seabed():
	# 1. Visual Seabed
	var seabed_mesh = PlaneMesh.new()
	seabed_mesh.size = Vector2(2000, 2000)
	
	var seabed_mat = StandardMaterial3D.new()
	seabed_mat.albedo_color = Color("#2d3c1f") # Match deep terrain
	seabed_mat.roughness = 1.0
	
	var seabed_visual = MeshInstance3D.new()
	seabed_visual.mesh = seabed_mesh
	seabed_visual.material_override = seabed_mat
	seabed_visual.position = Vector3(0, SEABED_LEVEL - 0.1, 0) # Lower slightly to avoid z-fighting
	add_child(seabed_visual)
	
	# 2. Collision
	var static_body = StaticBody3D.new()
	var collision_shape = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = Vector3(2000, 1, 2000)
	collision_shape.shape = shape
	collision_shape.position = Vector3(0, SEABED_LEVEL - 0.5, 0)
	
	static_body.add_child(collision_shape)
	add_child(static_body)

# Island Definition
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
	
	# Create a main central island
	var main_island = IslandDef.new()
	main_island.x = 0
	main_island.z = 0
	main_island.radius = CHUNK_SIZE * 0.2 # Adjusted for larger chunk
	main_island.island_seed = rng.randi()
	main_island.shape = "blob" # Organic shape
	main_island.rotation = rng.randf() * TAU
	main_island.elongation = 1.0 + rng.randf() * 0.5
	islands.append(main_island)
	
	# Add a smaller secondary island
	var sec_island = IslandDef.new()
	sec_island.x = CHUNK_SIZE * 0.25
	sec_island.z = CHUNK_SIZE * 0.25
	sec_island.radius = CHUNK_SIZE * 0.08
	sec_island.island_seed = rng.randi()
	sec_island.shape = "crescent"
	sec_island.rotation = rng.randf() * TAU
	sec_island.elongation = 1.0
	islands.append(sec_island)

func generate_terrain():
	_init_islands()
	
	if mesh_instance:
		mesh_instance.queue_free()
		
	mesh_instance = MeshInstance3D.new()
	add_child(mesh_instance)
	
	# Use surface tool for generating terrain mesh
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var steps: int = int(CHUNK_SIZE / STEP_SIZE)
	for zi in range(steps - 1):
		for xi in range(steps - 1):
			var x: float = xi * STEP_SIZE
			var z: float = zi * STEP_SIZE
			
			# Quad made of 2 triangles
			# Triangle 1
			var h1 = get_height_at(x - CHUNK_SIZE / 2.0, z - CHUNK_SIZE / 2.0)
			var h2 = get_height_at(x + STEP_SIZE - CHUNK_SIZE / 2.0, z - CHUNK_SIZE / 2.0)
			var h3 = get_height_at(x - CHUNK_SIZE / 2.0, z + STEP_SIZE - CHUNK_SIZE / 2.0)
			var avg_h1 = (h1 + h2 + h3) / 3.0
			var c1 = get_color_at(avg_h1)
			
			add_vertex_custom(x, z, h1, c1)
			add_vertex_custom(x + STEP_SIZE, z, h2, c1)
			add_vertex_custom(x, z + STEP_SIZE, h3, c1)
			
			# Triangle 2
			var h4 = get_height_at(x + STEP_SIZE - CHUNK_SIZE / 2.0, z - CHUNK_SIZE / 2.0)
			var h5 = get_height_at(x + STEP_SIZE - CHUNK_SIZE / 2.0, z + STEP_SIZE - CHUNK_SIZE / 2.0)
			var h6 = get_height_at(x - CHUNK_SIZE / 2.0, z + STEP_SIZE - CHUNK_SIZE / 2.0)
			var avg_h2 = (h4 + h5 + h6) / 3.0
			var c2 = get_color_at(avg_h2)
			
			add_vertex_custom(x + STEP_SIZE, z, h4, c2)
			add_vertex_custom(x + STEP_SIZE, z + STEP_SIZE, h5, c2)
			add_vertex_custom(x, z + STEP_SIZE, h6, c2)
	
	surface_tool.generate_normals()
	mesh_instance.mesh = surface_tool.commit()
	
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	terrain_material.metallic = 0.0
	mesh_instance.material_override = terrain_material

func add_vertex_custom(x, z, h, color):
	surface_tool.set_color(color)
	surface_tool.set_uv(Vector2(x, z))
	surface_tool.add_vertex(Vector3(x - CHUNK_SIZE / 2.0, h, z - CHUNK_SIZE / 2.0))

func get_shaped_distance(x: float, z: float, island: IslandDef) -> float:
	var dx = x - island.x
	var dz = z - island.z
	
	var cos_r = cos(-island.rotation)
	var sin_r = sin(-island.rotation)
	var rx = dx * cos_r - dz * sin_r
	var rz = dx * sin_r + dz * cos_r
	
	var sx = rx / island.elongation
	var sz = rz
	
	var base_dist = sqrt(sx * sx + sz * sz)
	if base_dist < 0.01: return 0.0
	
	var angle = atan2(sz, sx)
	var shape_factor = 1.0
	
	# Low poly shape logic
	if island.shape == "blob":
		var warp = noise.get_noise_2d(cos(angle * 2.0) * 50.0, sin(angle * 2.0) * 50.0) * 0.3
		shape_factor = 1.0 + warp
	elif island.shape == "crescent":
		var offset_x = sx + island.radius * 0.5
		var inner_dist = sqrt(offset_x * offset_x + sz * sz)
		if inner_dist < island.radius * 0.7:
			shape_factor = 2.0
	
	return base_dist * shape_factor

func get_height_at(x: float, z: float) -> float:
	var max_island_height = SEABED_LEVEL
	
	for island in islands:
		var dist = get_shaped_distance(x, z, island)
		var outer_radius = island.radius * 2.5
		
		if dist < outer_radius:
			var norm_dist = dist / outer_radius
			var h = SEABED_LEVEL
			
			# Base shape: Simple curve
			# We want the quantization to do the work of making it "stepped"
			# so we can just use a smooth curve and snap it later.
			if norm_dist < 0.2:
				h = 5.0 + noise.get_noise_2d(x * 0.5, z * 0.5) * 5.0
			else:
				# Simple linear falloff
				var t = (norm_dist - 0.2) / 0.8
				h = lerp(5.0, SEABED_LEVEL, t)
				
				# Add some large scale variation
				h += noise.get_noise_2d(x, z) * 3.0
			
			if h > max_island_height:
				max_island_height = h
	
	# Global quantization (The "Minecraft" / "Terrace" effect)
	var step_size = 1.0 # Height of each block/terrace
	if max_island_height > SEABED_LEVEL + 0.5:
		# Snap to nearest step
		max_island_height = snapped(max_island_height, step_size)
	
	return max_island_height

func get_color_at(height: float) -> Color:
	# Quatized Colors for Low Poly Banding
	if height < WATER_LEVEL + 0.5:
		if height <= SEABED_LEVEL + 1.0:
			return Color("#2d3c1f") # Deep Seabed (Matches simple seabed)
		return Color("#f4e4bc") # Sand
	elif height < WATER_LEVEL + 2.0:
		return Color("#66a337") # Light Grass
	elif height < WATER_LEVEL + 8.0:
		return Color("#4a7c26") # Dark Grass
	else:
		return Color("#7a7a7a") # Rock

func create_collision():
	if mesh_instance.get_child_count() > 0:
		for child in mesh_instance.get_children():
			if child is StaticBody3D:
				child.queue_free()
			
	mesh_instance.create_trimesh_collision()

func generate_vegetation():
	# Clean up old vegetation
	for child in get_children():
		if child is MultiMeshInstance3D:
			child.queue_free()
			
	var tree_mesh = create_palm_mesh()
	
	var multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tree_mesh
	multimesh.instance_count = 1000
	
	var instance_id = 0
	
	for z in range(0, CHUNK_SIZE, 2):
		for x in range(0, CHUNK_SIZE, 2):
			if instance_id >= multimesh.instance_count:
				break
			
			var cx: float = x - CHUNK_SIZE / 2.0
			var cz: float = z - CHUNK_SIZE / 2.0
			var h = get_height_at(cx, cz)
			
			if h > WATER_LEVEL + 1.5 and h < WATER_LEVEL + 10.0:
				var veg_noise = noise.get_noise_2d(cx * 5.0, cz * 5.0)
				if veg_noise > 0.35: # Less dense
					var pos = Vector3(cx, h, cz)
					var scale_r = 1.0 + randf() * 0.8
					
					var _basis = Basis()
					_basis = _basis.rotated(Vector3.UP, randf() * TAU)
					_basis = _basis.scaled(Vector3(scale_r, scale_r, scale_r))
					
					var _transform = Transform3D(_basis, pos)
					multimesh.set_instance_transform(instance_id, _transform)
					instance_id += 1
					
	multimesh.visible_instance_count = instance_id
	
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = multimesh
	add_child(mmi)

func create_palm_mesh() -> ArrayMesh:
	var st = SurfaceTool.new()
	
	# TRUNK (Low Poly Cylinder)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_mat = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#8b5a2b")
	trunk_mat.roughness = 1.0
	st.set_material(trunk_mat)
	
	# Simple 5-sided extruded polygon
	var segments = 5
	var height = 3.5
	var r_base = 0.3
	var r_top = 0.15
	
	# Bottom cap
	# (Simplified logic: Just creating sides for brevity, caps usually hidden)
	
	for j in range(segments):
		var theta1 = (float(j) / segments) * TAU
		var theta2 = (float(j + 1) / segments) * TAU
		
		var p1 = Vector3(cos(theta1) * r_base, 0, sin(theta1) * r_base)
		var p2 = Vector3(cos(theta2) * r_base, 0, sin(theta2) * r_base)
		var p3 = Vector3(cos(theta1) * r_top, height, sin(theta1) * r_top)
		var p4 = Vector3(cos(theta2) * r_top, height, sin(theta2) * r_top)
		
		# Quad p1-p2-p4-p3
		st.set_normal(Vector3(cos(theta1), 0, sin(theta1))) # Flat approx
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p3)
		
		st.add_vertex(p2)
		st.add_vertex(p4)
		st.add_vertex(p3)
			
	var trunk_mesh = st.commit()
	
	# LEAVES (Chunky Boxes)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_mat = StandardMaterial3D.new()
	leaf_mat.albedo_color = Color("#5fa926")
	leaf_mat.roughness = 1.0
	st.set_material(leaf_mat)
	
	var num_leaves = 5
	for l in range(num_leaves):
		var angle = (float(l) / num_leaves) * TAU
		
		# Create a distorted box for each leaf
		var w = 0.4 # Width
		var leaf_length = 2.0 # Length
		var _th = 0.1 # Thickness
		
		var center = Vector3(0, height, 0)
		var dir = Vector3(cos(angle), -0.2, sin(angle)).normalized()
		var right = Vector3.UP.cross(dir).normalized()
		var up = dir.cross(right).normalized()
		
		# Box vertices relative to center/direction
		# We can just push vertices manually without a full transform for simplicity
		# A leaf is a quad extending from center
		
		var p_start = center + dir * 0.2
		var p_end = center + dir * leaf_length
		
		var v1 = p_start - right * w / 2
		var v2 = p_start + right * w / 2
		var v3 = p_end - right * 0.1 # Tapered end
		var v4 = p_end + right * 0.1
		
		# Top face
		st.set_normal(up)
		st.add_vertex(v1)
		st.add_vertex(v2)
		st.add_vertex(v3)
		st.add_vertex(v2)
		st.add_vertex(v4)
		st.add_vertex(v3)
		
		# Bottom face (flip normal)
		st.set_normal(-up)
		st.add_vertex(v2)
		st.add_vertex(v1)
		st.add_vertex(v3)
		st.add_vertex(v2)
		st.add_vertex(v3)
		st.add_vertex(v4)

	var leaves_mesh = st.commit()
	
	var final_mesh = ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(0, trunk_mat)
	
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves_mesh.surface_get_arrays(0))
	final_mesh.surface_set_material(1, leaf_mat)
	
	return final_mesh
