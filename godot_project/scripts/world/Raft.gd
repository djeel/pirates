extends RigidBody3D
## Raft with buoyancy, piloting, and self-righting

# --- Tuning ---
@export var speed: float = 600.0
@export var turn_speed: float = 120.0
@export var float_force: float = 5500.0
@export var water_drag: float = 1.5
@export var angular_drag: float = 2.0
@export var righting_force: float = 80.0 # Anti-flip torque

const WATER_LEVEL: float = 0.0

# --- Networking ---
@export var drive_input: float = 0.0
@export var turn_input: float = 0.0
@export var pilot_path: NodePath = "":
	set(val):
		pilot_path = val
		_update_pilot_from_path()

# --- State ---
var pilot: Node3D = null
var was_submerged_flags: Dictionary = {} # probe_name -> bool

# --- References ---
@onready var probes: Node3D = $Probes

func _ready() -> void:
	can_sleep = false
	gravity_scale = 1.0
	
	# Add mast visual
	_create_mast()

func _create_mast():
	# Mast pole
	var mast_mesh = CylinderMesh.new()
	mast_mesh.top_radius = 0.04
	mast_mesh.bottom_radius = 0.06
	mast_mesh.height = 3.0
	
	var mast_mat = StandardMaterial3D.new()
	mast_mat.albedo_color = Color("#6b4226")
	mast_mat.roughness = 0.9
	
	var mast_instance = MeshInstance3D.new()
	mast_instance.mesh = mast_mesh
	mast_instance.material_override = mast_mat
	mast_instance.position = Vector3(0, 1.5, 0) # Center of raft, pointing up
	mast_instance.name = "Mast"
	add_child(mast_instance)
	
	# Small flag/pennant at top
	var flag_st = SurfaceTool.new()
	flag_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var flag_mat = StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.85, 0.2, 0.15) # Red flag
	flag_mat.roughness = 1.0
	flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flag_st.set_material(flag_mat)
	
	# Triangle flag
	flag_st.add_vertex(Vector3(0, 0, 0))
	flag_st.add_vertex(Vector3(0.8, -0.15, 0))
	flag_st.add_vertex(Vector3(0, -0.4, 0))
	
	flag_st.generate_normals()
	
	var flag_instance = MeshInstance3D.new()
	flag_instance.mesh = flag_st.commit()
	flag_instance.material_override = flag_mat
	flag_instance.position = Vector3(0, 2.9, 0)
	flag_instance.name = "Flag"
	add_child(flag_instance)

func _physics_process(_delta: float) -> void:
	var submerged := 0
	
	# --- Buoyancy ---
	for probe in probes.get_children():
		var depth: float = WATER_LEVEL - probe.global_position.y
		if depth > 0.0:
			var force_point: Vector3 = probe.global_position - global_position
			apply_force(Vector3.UP * float_force * depth, force_point)
			submerged += 1
			
			# Splash logic
			if not was_submerged_flags.get(probe.name, false):
				if linear_velocity.y < -3.0: # Significant impact
					var net = get_node_or_null("/root/Main/NetworkManager")
					if net:
						net.rpc_spawn_splash.rpc(probe.global_position, 1.2)
			
			was_submerged_flags[probe.name] = true
		else:
			was_submerged_flags[probe.name] = false
	
	# --- Self-righting (anti-flip) ---
	var up = global_transform.basis.y
	var dot_up = up.dot(Vector3.UP)
	
	if dot_up < 0.95:
		# Calculate corrective torque to right the raft
		var correction_axis = up.cross(Vector3.UP)
		if correction_axis.length() > 0.001:
			correction_axis = correction_axis.normalized()
			var correction_strength = (1.0 - dot_up) * righting_force
			# Stronger correction when fully flipped
			if dot_up < 0.0:
				correction_strength *= 3.0
			apply_torque(correction_axis * correction_strength)
	
	# --- Movement (when piloted) ---
	if pilot:
		var drive: float = drive_input
		var turn: float = turn_input
		
		# If pilot is local, update inputs to sync
		if pilot.is_multiplayer_authority():
			drive = Input.get_axis("move_backward", "move_forward")
			turn = Input.get_axis("move_right", "move_left")
			# This will be picked up by MultiplayerSynchronizer if added to config
			drive_input = drive
			turn_input = turn

		if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server(): return # Physics only on server
		
		var force_mult: float = 1.0 if submerged > 0 else 0.3
		
		if drive != 0.0:
			var force_dir: Vector3 = - global_transform.basis.z * drive * speed * force_mult
			apply_central_force(force_dir)
		
		if turn != 0.0:
			apply_torque(Vector3.UP * turn * turn_speed * force_mult)
	
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server(): return # Damping only on server
	if submerged > 0:
		linear_damp = water_drag
		angular_damp = angular_drag
	else:
		linear_damp = 0.1 # Real air damping
		angular_damp = 0.5

func set_pilot(node: Node3D) -> void:
	pilot = node
	if pilot:
		pilot_path = pilot.get_path()
		print("[Raft] Pilot set: ", pilot.name)
	else:
		pilot_path = ""
		print("[Raft] No pilot")

func _update_pilot_from_path():
	if pilot_path.is_empty():
		pilot = null
	else:
		pilot = get_node_or_null(pilot_path)
