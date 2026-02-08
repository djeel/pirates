extends CharacterBody3D

# Settings
const WALK_SPEED = 5.0
const SPRINT_SPEED = 9.0
const CROUCH_SPEED = 2.5
const SWIM_SPEED = 3.5
const JUMP_VELOCITY = 6.5 # Snappier jump
const GRAVITY_MULTIPLIER = 1.5 # Heavier feel

# Head Bob
const BOB_FREQ = 2.0
const BOB_AMP = 0.08
var t_bob = 0.0

# FOV
const BASE_FOV = 75.0
const SPRINT_FOV = 85.0

# Crouch
const CAPSULE_HEIGHT_NORMAL = 1.8
const CAPSULE_HEIGHT_CROUCH = 0.9
const CAMERA_Y_NORMAL = 1.6
const CAMERA_Y_CROUCH = 0.8

var mouse_sensitivity = 0.002
const WATER_LEVEL = 0.0

# References
@onready var camera = $Camera3D
@onready var collision_shape = $CollisionShape3D

# Get the gravity from the project settings to be synced with RigidBody nodes.
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity") * GRAVITY_MULTIPLIER

func _ready():
	# Capture mouse on next frame (gives window time to get focus)
	call_deferred("_capture_mouse")

func _capture_mouse():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _input(event):
	# Press Escape to release mouse, click to recapture
	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return # Don't process this click as game input
	
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clamp(camera.rotation.x, -PI / 2, PI / 2)
		
	if event.is_action_pressed("interact"):
		try_interact()

var current_raft: RigidBody3D = null
var is_piloting: bool = false
var original_parent: Node = null

func try_interact() -> void:
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft:
		return
	
	var dist: float = global_position.distance_to(raft.global_position)
	if dist > 6.0:
		return
	
	# Toggle piloting state
	is_piloting = !is_piloting
	
	if is_piloting:
		# Mount: Reparent player to raft
		current_raft = raft
		original_parent = get_parent()
		var _global_pos = global_position
		original_parent.remove_child(self)
		raft.add_child(self)
		position = Vector3(0, 1.5, 0) # Local position on raft
		velocity = Vector3.ZERO
		raft.set_pilot(self)
	else:
		# Dismount: Restore original parent
		if current_raft and original_parent:
			var global_pos = global_position
			var raft_vel = current_raft.linear_velocity
			current_raft.remove_child(self)
			original_parent.add_child(self)
			global_position = global_pos + Vector3(2, 0, 0) # Slight offset to side
			velocity = raft_vel # Inherit momentum
			current_raft.set_pilot(null)
			current_raft = null

func _physics_process(delta):
	# If piloting, skip regular movement (we're parented to raft)
	if is_piloting:
		return

	var speed = WALK_SPEED
	var is_moving = false
	
	# Handle Crouch / Sprint state
	if Input.is_action_pressed("crouch"):
		speed = CROUCH_SPEED
		# Smoothly lower collision and camera
		collision_shape.shape.height = move_toward(collision_shape.shape.height, CAPSULE_HEIGHT_CROUCH, delta * 5.0)
		collision_shape.position.y = move_toward(collision_shape.position.y, CAPSULE_HEIGHT_CROUCH / 2.0, delta * 5.0)
		camera.position.y = move_toward(camera.position.y, CAMERA_Y_CROUCH, delta * 5.0)
	else:
		# Stand up
		collision_shape.shape.height = move_toward(collision_shape.shape.height, CAPSULE_HEIGHT_NORMAL, delta * 5.0)
		collision_shape.position.y = move_toward(collision_shape.position.y, CAPSULE_HEIGHT_NORMAL / 2.0, delta * 5.0)
		camera.position.y = move_toward(camera.position.y, CAMERA_Y_NORMAL, delta * 5.0)
		
		# Sprint only if not crouching
		if Input.is_action_pressed("sprint"):
			speed = SPRINT_SPEED
	
	# Add the gravity.
	if not is_on_floor():
		if global_position.y < WATER_LEVEL:
			# Buoyancy
			speed = SWIM_SPEED
			velocity.y -= (gravity * 0.1) * delta
			if velocity.y < -2.0: velocity.y = -2.0
			
			if Input.is_action_pressed("jump"):
				velocity.y = 2.0
		else:
			velocity.y -= gravity * delta
	else:
		# Handle Jump
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

	# Get the input direction and handle the movement/deceleration.
	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	var accel = 10.0
	var friction = 10.0
	
	if not is_on_floor():
		accel = 2.0 # Less control in air
		friction = 1.0 # Preserve momentum in air (low friction)
	
	if move_dir:
		is_moving = true
		velocity.x = lerp(velocity.x, move_dir.x * speed, delta * accel)
		velocity.z = lerp(velocity.z, move_dir.z * speed, delta * accel)
	else:
		velocity.x = lerp(velocity.x, 0.0, delta * friction)
		velocity.z = lerp(velocity.z, 0.0, delta * friction)

	move_and_slide()
	
	# Head Bobbing Logic
	if is_moving and is_on_floor():
		t_bob += delta * velocity.length() * float(is_on_floor())
		var bob_amount = BOB_AMP
		if Input.is_action_pressed("sprint") and not Input.is_action_pressed("crouch"):
			bob_amount *= 1.5 # Stronger bob when running
			
		camera.transform.origin.y = camera.position.y + sin(t_bob * BOB_FREQ) * bob_amount
		camera.transform.origin.x = cos(t_bob * BOB_FREQ * 0.5) * bob_amount * 0.5 # Side sway
	else:
		# Reset bob
		t_bob = 0.0
		camera.transform.origin.y = lerp(camera.transform.origin.y, camera.position.y, delta * 5.0)
		camera.transform.origin.x = lerp(camera.transform.origin.x, 0.0, delta * 5.0)
		
	# Dynamic FOV
	var target_fov = BASE_FOV
	if Input.is_action_pressed("sprint") and is_moving and is_on_floor() and not Input.is_action_pressed("crouch"):
		target_fov = SPRINT_FOV
	
	camera.fov = lerp(camera.fov, target_fov, delta * 8.0)
