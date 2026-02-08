extends RigidBody3D
## Raft with buoyancy and piloting system

# --- Tuning ---
@export var speed: float = 500.0 # Force in Newtons
@export var turn_speed: float = 100.0 # Torque
@export var float_force: float = 4000.0 # Buoyancy
@export var water_drag: float = 2.0 # Linear damping in water
@export var angular_drag: float = 3.0 # Angular damping

const WATER_LEVEL: float = 0.0

# --- State ---
var pilot: Node3D = null

# --- References ---
@onready var probes: Node3D = $Probes

func _ready() -> void:
	# Physics config
	can_sleep = false
	gravity_scale = 1.0

func _physics_process(_delta: float) -> void:
	var submerged := 0
	
	# --- Buoyancy ---
	for probe in probes.get_children():
		var depth: float = WATER_LEVEL - probe.global_position.y
		if depth > 0.0:
			var force_point: Vector3 = probe.global_position - global_position
			apply_force(Vector3.UP * float_force * depth, force_point)
			submerged += 1
	
	# --- Movement (when piloted) ---
	if pilot:
		var drive: float = Input.get_axis("move_backward", "move_forward")
		var turn: float = Input.get_axis("move_right", "move_left")
		
		# Apply force (reduced if grounded)
		var force_mult: float = 1.0 if submerged > 0 else 0.3
		
		if drive != 0.0:
			var force_dir: Vector3 = - global_transform.basis.z * drive * speed * force_mult
			apply_central_force(force_dir)
		
		if turn != 0.0:
			apply_torque(Vector3.UP * turn * turn_speed * force_mult)
	
	# --- Damping ---
	if submerged > 0:
		# Water drag
		linear_damp = water_drag
		angular_damp = angular_drag
	else:
		# Ground friction (higher to slow down on sand)
		linear_damp = 5.0
		angular_damp = 5.0

func set_pilot(node: Node3D) -> void:
	pilot = node
	if pilot:
		print("[Raft] Pilot: ", pilot.name)
	else:
		print("[Raft] No pilot")
