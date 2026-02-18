extends CharacterBody3D

# Settings
const WALK_SPEED = 5.0
const SPRINT_SPEED = 9.0
const CROUCH_SPEED = 2.5
const SWIM_SPEED = 5.0
const JUMP_VELOCITY = 8.0
const GRAVITY_MULTIPLIER = 2.2

# Head Bob
const BOB_FREQ = 2.0
const BOB_AMP = 0.08
var t_bob = 0.0

# FOV (Base and sprint adapt to settings)
var current_base_fov = 75.0
var current_sprint_fov = 85.0
const SPYGLASS_FOV = 20.0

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
var walk_sound: AudioStreamPlayer

var gravity = ProjectSettings.get_setting("physics/3d/default_gravity") * GRAVITY_MULTIPLIER
var time_since_last_step: float = 0.0

# --- Item System ---
var equipped_item: String = ""
var item_raised: bool = false # Universal raise state (right click)
var lantern_on: bool = false
var lantern_light: OmniLight3D = null
var last_equipped_item: String = "" # For X toggle

# 3D held items (children of camera)
var held_items: Dictionary = {} # name -> Node3D
var hand_anchor: Node3D
var item_container: Node3D # New: for reload/swap animations
var lantern: Node3D # Added back
var item_sway: float = 0.0

# Map SubViewport
var map_viewport: SubViewport
var map_viewport_container: Control

# Spyglass scope overlay
var scope_canvas: CanvasLayer
var scope_overlay: Control
var scope_vignette_inner: float = 0.0 # Animated # Root container inside viewport
var last_terrain_seed: int = -1 # To detect map regeneration
var map_generating: bool = false
var map_ready: bool = false
var is_frozen: bool = false
var was_in_water: bool = false # Water detection
var is_moving: bool = false
var settings_manager: Node = null

# --- PvP / Modular Weapons ---
var health: float = 100.0
var weapon_slots: Array[String] = ["pistol", "sniper"] # Defaults
var active_slot: int = 0 # 0 or 1
var is_swapping: bool = false
var weapon_instances: Dictionary = {} # name -> Weapon node
var weapon_fire_times: Dictionary = {"pistol": 0.0, "sniper": 0.0, "blunderbuss": 0.0} # Added back
var last_hit_received_time: float = 0.0 # For 2-tap window tracking
var fruit_count: int = 5 # Initial fruits

func _enter_tree():
	set_multiplayer_authority(name.to_int())

func _ready():
	_setup_hand_anchor()
	_create_held_items()
	
	
	_setup_audio()
	
	if not is_multiplayer_authority():
		camera.current = false
		collision_shape.disabled = true # Authority handles collisions
		return


	# Hide own body to avoid seeing inside it
	$MeshInstance3D.visible = false
	
	call_deferred("_capture_mouse")
	camera.make_current() # Ensure we take over from MenuCamera
	_create_scope_overlay()
	_start_map_generation()
	
	await get_tree().process_frame
	var item_wheel = get_node_or_null("/root/Main/ItemWheel")
	if item_wheel:
		item_wheel.item_selected.connect(_on_item_selected)
	
	_setup_weapon_instances()
	
	await get_tree().process_frame # Wait for full init
	_select_weapon_slot(0)
	
	# Settings
	settings_manager = get_node("/root/SettingsManager")
	if settings_manager:
		settings_manager.settings_changed.connect(_on_settings_changed)
		_on_settings_changed()

func _on_settings_changed():
	if not settings_manager: return
	mouse_sensitivity = settings_manager.mouse_sensitivity
	current_base_fov = settings_manager.fov
	current_sprint_fov = current_base_fov + 10.0
	
	# Ensure collision mask includes environment (Layer 1)
	collision_mask |= 1

func _capture_mouse():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# --- 3D Item Setup ---

func _setup_hand_anchor():
	hand_anchor = Node3D.new()
	hand_anchor.name = "HandAnchor"
	hand_anchor.position = Vector3(0.35, -0.25, -0.5)
	camera.add_child(hand_anchor)
	
	item_container = Node3D.new()
	item_container.name = "ItemContainer"
	hand_anchor.add_child(item_container)

func _create_held_items():
	# --- SPYGLASS ---
	var spyglass = Node3D.new()
	spyglass.name = "Spyglass"
	
	var tube = CylinderMesh.new()
	tube.top_radius = 0.025
	tube.bottom_radius = 0.035
	tube.height = 0.6
	var tube_mat = StandardMaterial3D.new()
	tube_mat.albedo_color = Color(0.72, 0.55, 0.2)
	tube_mat.metallic = 0.7
	tube_mat.roughness = 0.3
	var tube_inst = MeshInstance3D.new()
	tube_inst.mesh = tube
	tube_inst.material_override = tube_mat
	tube_inst.rotation_degrees = Vector3(0, 0, 15) # Angled slightly, held horizontally
	spyglass.add_child(tube_inst)
	
	var lens = CylinderMesh.new()
	lens.top_radius = 0.04
	lens.bottom_radius = 0.04
	lens.height = 0.04
	var lens_mat = StandardMaterial3D.new()
	lens_mat.albedo_color = Color(0.6, 0.45, 0.15)
	lens_mat.metallic = 0.8
	var lens_inst = MeshInstance3D.new()
	lens_inst.mesh = lens
	lens_inst.material_override = lens_mat
	lens_inst.position = Vector3(0.0, 0.29, 0.0)
	lens_inst.rotation_degrees = Vector3(0, 0, 15)
	spyglass.add_child(lens_inst)
	
	spyglass.visible = false
	spyglass.position = Vector3(0.0, 0.0, 0.0) # Initial position in hand
	spyglass.rotation_degrees = Vector3(0, 0, 0) # Initial rotation in hand
	item_container.add_child(spyglass)
	held_items["spyglass"] = spyglass
	
	# --- COMPASS ---
	var compass = Node3D.new()
	compass.name = "Compass"
	
	var comp_body = CylinderMesh.new()
	comp_body.top_radius = 0.06
	comp_body.bottom_radius = 0.06
	comp_body.height = 0.02
	var comp_mat = StandardMaterial3D.new()
	comp_mat.albedo_color = Color(0.65, 0.5, 0.2)
	comp_mat.metallic = 0.6
	comp_mat.roughness = 0.4
	var comp_inst = MeshInstance3D.new()
	comp_inst.mesh = comp_body
	comp_inst.material_override = comp_mat
	compass.add_child(comp_inst)
	
	var face = CylinderMesh.new()
	face.top_radius = 0.052
	face.bottom_radius = 0.052
	face.height = 0.005
	var face_mat = StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.92, 0.9, 0.82)
	var face_inst = MeshInstance3D.new()
	face_inst.mesh = face
	face_inst.material_override = face_mat
	face_inst.position.y = 0.012
	compass.add_child(face_inst)
	
	var needle_holder = Node3D.new()
	needle_holder.name = "NeedleHolder"
	needle_holder.position.y = 0.012
	compass.add_child(needle_holder)
	
	var needle_mesh = BoxMesh.new()
	needle_mesh.size = Vector3(0.005, 0.008, 0.045)
	var needle_mat = StandardMaterial3D.new()
	needle_mat.albedo_color = Color(0.85, 0.12, 0.1) # North (Red)
	var needle_inst = MeshInstance3D.new()
	needle_inst.mesh = needle_mesh
	needle_inst.material_override = needle_mat
	needle_inst.position.z = -0.022 # Pointing forward
	needle_inst.name = "NeedleN"
	needle_holder.add_child(needle_inst)
	
	var needle_s_mesh = BoxMesh.new()
	needle_s_mesh.size = Vector3(0.005, 0.008, 0.045)
	var needle_s_mat = StandardMaterial3D.new()
	needle_s_mat.albedo_color = Color(0.2, 0.2, 0.5) # South (Blue)
	var needle_s_inst = MeshInstance3D.new()
	needle_s_inst.mesh = needle_s_mesh
	needle_s_inst.material_override = needle_s_mat
	needle_s_inst.position.z = 0.022 # Pointing backward
	needle_s_inst.name = "NeedleS"
	needle_holder.add_child(needle_s_inst)
	
	compass.rotation_degrees = Vector3(-30, 0, 5)
	compass.position = Vector3(0.0, 0.05, 0.08)
	compass.scale = Vector3(1.3, 1.3, 1.3)
	compass.visible = false
	item_container.add_child(compass)
	held_items["compass"] = compass
	
	# --- LANTERN ---
	lantern = Node3D.new()
	lantern.name = "Lantern"
	
	var handle = CylinderMesh.new()
	handle.top_radius = 0.008
	handle.bottom_radius = 0.008
	handle.height = 0.12
	var handle_mat = StandardMaterial3D.new()
	handle_mat.albedo_color = Color(0.3, 0.25, 0.15)
	handle_mat.metallic = 0.5
	var handle_inst = MeshInstance3D.new()
	handle_inst.mesh = handle
	handle_inst.material_override = handle_mat
	handle_inst.position = Vector3(0, 0.15, 0)
	handle_inst.rotation_degrees.z = 90
	lantern.add_child(handle_inst)
	
	var top_ring = CylinderMesh.new()
	top_ring.top_radius = 0.04
	top_ring.bottom_radius = 0.04
	top_ring.height = 0.01
	var ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.25, 0.2, 0.1)
	ring_mat.metallic = 0.6
	var top_inst = MeshInstance3D.new()
	top_inst.mesh = top_ring
	top_inst.material_override = ring_mat
	top_inst.position.y = 0.09
	lantern.add_child(top_inst)
	
	var bot_inst = MeshInstance3D.new()
	bot_inst.mesh = top_ring
	bot_inst.material_override = ring_mat
	bot_inst.position.y = -0.04
	lantern.add_child(bot_inst)
	
	var glass = CylinderMesh.new()
	glass.top_radius = 0.035
	glass.bottom_radius = 0.035
	glass.height = 0.12
	var glass_mat = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.9, 0.85, 0.6, 0.25)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.1
	var glass_inst = MeshInstance3D.new()
	glass_inst.mesh = glass
	glass_inst.material_override = glass_mat
	glass_inst.position.y = 0.025
	lantern.add_child(glass_inst)
	
	var glow_mesh = SphereMesh.new()
	glow_mesh.radius = 0.015
	glow_mesh.height = 0.03
	var glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.85, 0.4)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.8, 0.3)
	glow_mat.emission_energy_multiplier = 2.0
	var glow_inst = MeshInstance3D.new()
	glow_inst.mesh = glow_mesh
	glow_inst.material_override = glow_mat
	glow_inst.position.y = 0.02
	glow_inst.name = "Flame"
	lantern.add_child(glow_inst)
	
	lantern_light = OmniLight3D.new()
	lantern_light.light_color = Color(1.0, 0.85, 0.5)
	lantern_light.light_energy = 0.0
	lantern.add_child(lantern_light)
	lantern.visible = false
	item_container.add_child(lantern)
	held_items["lantern"] = lantern

func _setup_weapon_instances():
	# Pistol
	var p = PistolWeapon.new()
	p.name = "PistolInstance"
	item_container.add_child(p)
	weapon_instances["pistol"] = p
	
	# Sniper
	var s = SniperWeapon.new()
	s.name = "SniperInstance"
	item_container.add_child(s)
	weapon_instances["sniper"] = s
	
	# Blunderbuss (Optional)
	# var b = BlunderbussWeapon.new()
	# ...
	lantern_light.omni_range = 15.0
	lantern_light.omni_attenuation = 1.0 # Softer falloff
	lantern_light.shadow_enabled = true
	lantern_light.shadow_blur = 3.0
	lantern_light.position.y = 0.25 # Raised to reduce ground shadow
	lantern_light.name = "LanternLight"
	
	# --- MAP (3D parchment with SubViewport texture) ---
	_create_map_item()
	
	# --- BUCKET ---
	var bucket = Node3D.new()
	bucket.name = "Bucket"
	
	var bucket_body = CylinderMesh.new()
	bucket_body.top_radius = 0.06
	bucket_body.bottom_radius = 0.045
	bucket_body.height = 0.1
	var bucket_mat = StandardMaterial3D.new()
	bucket_mat.albedo_color = Color(0.5, 0.4, 0.3)
	bucket_mat.roughness = 0.9
	var bucket_inst = MeshInstance3D.new()
	bucket_inst.mesh = bucket_body
	bucket_inst.material_override = bucket_mat
	bucket.add_child(bucket_inst)
	
	var band = CylinderMesh.new()
	band.top_radius = 0.062
	band.bottom_radius = 0.062
	band.height = 0.008
	var band_mat = StandardMaterial3D.new()
	band_mat.albedo_color = Color(0.35, 0.35, 0.3)
	band_mat.metallic = 0.5
	var band1 = MeshInstance3D.new()
	band1.mesh = band
	band1.material_override = band_mat
	band1.position.y = 0.03
	bucket.add_child(band1)
	var band2 = MeshInstance3D.new()
	band2.mesh = band
	band2.material_override = band_mat
	band2.position.y = -0.02
	bucket.add_child(band2)
	
	var bhandle = CylinderMesh.new()
	bhandle.top_radius = 0.004
	bhandle.bottom_radius = 0.004
	bhandle.height = 0.1
	var bhandle_inst = MeshInstance3D.new()
	bhandle_inst.mesh = bhandle
	bhandle_inst.material_override = band_mat
	bhandle_inst.position.y = 0.08
	bhandle_inst.rotation_degrees.z = 90
	bucket.add_child(bhandle_inst)
	
	bucket.scale = Vector3(2.0, 2.0, 2.0)
	bucket.position = Vector3(0.0, 0.0, 0.05)
	bucket.visible = false
	item_container.add_child(bucket)
	held_items["bucket"] = bucket


func _create_map_item():
	var map_obj = Node3D.new()
	map_obj.name = "Map"
	
	# SubViewport to render map content
	map_viewport = SubViewport.new()
	map_viewport.size = Vector2i(512, 512)
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	map_viewport.transparent_bg = false
	map_viewport.name = "MapViewport"
	add_child(map_viewport)
	
	# Root container inside viewport
	map_viewport_container = Control.new()
	map_viewport.add_child(map_viewport_container)
	# Set size/anchors after add_child to avoid warning
	map_viewport_container.size = Vector2(512, 512)
	map_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	# Plane mesh textured with the SubViewport
	var map_mesh = PlaneMesh.new()
	map_mesh.size = Vector2(0.35, 0.25)
	
	var map_mat = StandardMaterial3D.new()
	map_mat.albedo_texture = map_viewport.get_texture()
	map_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED # Fix: ALWAYS visible map
	map_mat.roughness = 0.95
	map_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	var map_inst = MeshInstance3D.new()
	map_inst.mesh = map_mesh
	map_inst.material_override = map_mat
	map_inst.rotation_degrees = Vector3(180, 0, 0) # Flip so textured face points toward camera
	map_inst.name = "MapMesh"
	map_obj.add_child(map_inst)
	
	map_obj.position = Vector3(-0.2, 0.05, 0.0)
	map_obj.rotation_degrees = Vector3(-40, 0, 5)
	map_obj.visible = false
	item_container.add_child(map_obj)
	held_items["map"] = map_obj
	
	_create_fruit_item()

func _create_fruit_item():
	var banana = Node3D.new()
	banana.name = "Fruit" # Keep internal name for item system
	
	# Banana mesh (Yellow, elongated capsule)
	var f_mesh = CapsuleMesh.new()
	f_mesh.radius = 0.02
	f_mesh.height = 0.12
	
	var f_inst = MeshInstance3D.new()
	f_inst.mesh = f_mesh
	f_inst.rotation_degrees.z = 45 # Slight tilt for banana vibe
	
	var f_mat = StandardMaterial3D.new()
	f_mat.albedo_color = Color(1.0, 0.9, 0.2) # Banana Yellow
	f_inst.material_override = f_mat
	
	banana.add_child(f_inst)
	banana.visible = false
	item_container.add_child(banana)
	held_items["fruit"] = banana

func _create_scope_overlay():
	scope_canvas = CanvasLayer.new()
	scope_canvas.name = "ScopeCanvas"
	scope_canvas.layer = 5
	add_child(scope_canvas)
	
	# Custom drawn scope overlay
	var ScopeOverlayScript = preload("res://scripts/ui/ScopeOverlay.gd")
	var scope_draw = ScopeOverlayScript.new()
	scope_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_draw.visible = false
	scope_draw.name = "ScopeOverlay"
	scope_canvas.add_child(scope_draw)
	scope_overlay = scope_draw

func _update_scope_overlay():
	if scope_overlay:
		var has_scope = (equipped_item == "spyglass" or equipped_item == "sniper")
		scope_overlay.visible = (item_raised and has_scope)
		if not (item_raised and has_scope):
			scope_vignette_inner = 0.0
	
	# Screenshot (Capture) - F12
	if Input.is_action_just_pressed("ui_screenshot") or Input.is_key_pressed(KEY_F12):
		_take_screenshot()

func _take_screenshot():
	var image = get_viewport().get_texture().get_image()
	var time = Time.get_datetime_dict_from_system()
	var path = "user://screenshot_%d%02d%02d_%02d%02d%02d.png" % [time.year, time.month, time.day, time.hour, time.minute, time.second]
	image.save_png(path)
	print("Player: Screenshot saved to ", path)
	# Trigger hitmarker feedback as flash for confirmation? No, maybe a log.

# --- Map rendering into SubViewport ---

var map_terrain_image: Image = null # Cached terrain image
var map_terrain_texture: ImageTexture = null

func _start_map_generation():
	if map_generating: return
	
	var terrain = get_node_or_null("/root/Main/TerrainGenerator")
	if not terrain: return
	
	map_generating = true
	map_ready = false
	last_terrain_seed = terrain.noise.seed
	
	print("Player: Starting background map generation...")
	
	# Snapshot data for thread safety (avoid scene tree access in thread)
	var islands_data = terrain.islands.duplicate()
	var palms = terrain.palm_positions.duplicate()
	var rocks = terrain.rock_positions.duplicate()
	var bushes = terrain.bush_positions.duplicate()
	var noise_ref = terrain.noise
	
	# Offload to background thread with bound data
	WorkerThreadPool.add_task(_generate_terrain_image.bind(islands_data, noise_ref, palms, rocks, bushes))

func _generate_terrain_image(islands_data: Array, noise_ref: FastNoiseLite, palms: Array, rocks: Array, bushes: Array):
	"""Thread-safe terrain image generation using snapshot data."""
	var img_size = 512
	var img = Image.create(img_size, img_size, false, Image.FORMAT_RGBA8)
	var world_extent = 550.0
	
	for py in range(img_size):
		for px in range(img_size):
			var world_x = (float(px) / img_size - 0.5) * 2.0 * world_extent
			var world_z = (float(py) / img_size - 0.5) * 2.0 * world_extent
			var h = _get_height_at_thread_safe(world_x, world_z, islands_data, noise_ref)
			
			var color: Color
			if h <= -12.0: color = Color(0.15, 0.25, 0.45)
			elif h <= -5.0:
				var t = (h + 12.0) / 7.0
				color = Color(0.15, 0.25, 0.45).lerp(Color(0.2, 0.35, 0.55), t)
			elif h <= 0.0:
				var t = (h + 5.0) / 5.0
				color = Color(0.2, 0.35, 0.55).lerp(Color(0.35, 0.55, 0.65), t)
			elif h <= 1.5:
				var t = h / 1.5
				color = Color(0.82, 0.75, 0.55).lerp(Color(0.75, 0.7, 0.5), t)
			elif h <= 4.0:
				var t = (h - 1.5) / 2.5
				color = Color(0.35, 0.55, 0.25).lerp(Color(0.28, 0.48, 0.2), t)
			elif h <= 6.5:
				var t = (h - 4.0) / 2.5
				color = Color(0.28, 0.48, 0.2).lerp(Color(0.2, 0.38, 0.15), t)
			else:
				var t = clamp((h - 6.5) / 3.0, 0.0, 1.0)
				color = Color(0.2, 0.38, 0.15).lerp(Color(0.45, 0.42, 0.35), t)
			
			var noise_val = noise_ref.get_noise_2d(world_x * 5.0, world_z * 5.0) * 0.03
			color.r = clamp(color.r + noise_val, 0.0, 1.0)
			color.g = clamp(color.g + noise_val, 0.0, 1.0)
			color.b = clamp(color.b + noise_val * 0.5, 0.0, 1.0)
			
			img.set_pixel(px, py, color)
	
	# Draw Props (Dots)
	for p in palms:
		var map_pos = _world_to_map(Vector2(p.x, p.z), img_size, world_extent)
		_draw_dot(img, map_pos, Color(0.1, 0.4, 0.1), 1)
	
	for r in rocks:
		var map_pos = _world_to_map(Vector2(r.x, r.z), img_size, world_extent)
		_draw_dot(img, map_pos, Color(0.3, 0.3, 0.3), 1)
		
	for b in bushes:
		var map_pos = _world_to_map(Vector2(b.x, b.z), img_size, world_extent)
		_draw_dot(img, map_pos, Color(0.15, 0.3, 0.1), 1)
			
	# Resource creation MUST happen on main thread
	call_deferred("_finalize_map_generation", img)

func _finalize_map_generation(img: Image):
	map_terrain_image = img
	map_terrain_texture = ImageTexture.create_from_image(img)
	map_ready = true
	map_generating = false
	print("Player: Map generation complete")
	
	# Refresh UI if currently showing map
	if equipped_item == "map":
		_render_map_to_viewport()

func _get_height_at_thread_safe(px: float, pz: float, islands_snapshot: Array, noise_ref: FastNoiseLite) -> float:
	var max_h = -5.0 # SEABED_LEVEL
	for island in islands_snapshot:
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
			var h = lerp(base_height, -15.0, pow(norm_dist, 2.0))
			h += noise_ref.get_noise_2d(px, pz) * 2.5
			if h > max_h: max_h = h
			
	if max_h <= -5.0: # SEABED_LEVEL
		# Variantes de dunes pour le fond de l'océan (Phase 2 Polish)
		max_h += noise_ref.get_noise_2d(px * 0.1, pz * 0.1) * 3.5
			
	return snapped(max_h, 0.1)

func _world_to_map(world_pos: Vector2, img_size: int, world_extent: float) -> Vector2i:
	var mx = int((world_pos.x / (2.0 * world_extent) + 0.5) * img_size)
	var mz = int((world_pos.y / (2.0 * world_extent) + 0.5) * img_size)
	return Vector2i(clamp(mx, 0, img_size - 1), clamp(mz, 0, img_size - 1))

func _draw_dot(img: Image, pos: Vector2i, color: Color, size: int):
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			var px = pos.x + x
			var py = pos.y + y
			if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
				img.set_pixel(px, py, color)

func _render_map_to_viewport():
	if not map_viewport: return
	
	# Clear previous content
	for child in map_viewport_container.get_children():
		child.queue_free()
	
	var vp_size = 512
	var world_extent = 550.0
	
	var terrain = get_node_or_null("/root/Main/TerrainGenerator")
	if terrain and terrain.noise.seed != last_terrain_seed:
		_start_map_generation()
		
	if not map_ready:
		var loading_lbl = Label.new()
		loading_lbl.text = "Map generating..."
		loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		loading_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		loading_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		map_viewport_container.add_child(loading_lbl)
		return
	
	# Terrain texture background
	var terrain_rect = TextureRect.new()
	terrain_rect.texture = map_terrain_texture
	terrain_rect.size = Vector2(vp_size, vp_size)
	terrain_rect.stretch_mode = TextureRect.STRETCH_SCALE
	map_viewport_container.add_child(terrain_rect)
	
	# Parchment-style border frame overlay
	var border_w = 12
	var border_color = Color(0.4, 0.3, 0.18, 0.85)
	for edge_data in [
		[Vector2(0, 0), Vector2(vp_size, border_w)],
		[Vector2(0, vp_size - border_w), Vector2(vp_size, border_w)],
		[Vector2(0, 0), Vector2(border_w, vp_size)],
		[Vector2(vp_size - border_w, 0), Vector2(border_w, vp_size)],
	]:
		var edge = ColorRect.new()
		edge.position = edge_data[0]
		edge.size = edge_data[1]
		edge.color = border_color
		map_viewport_container.add_child(edge)
	
	# Get terrain for island labels
	if not terrain: return
	
	var map_scale = float(vp_size) / (world_extent * 2.0)
	var map_center = Vector2(vp_size / 2.0, vp_size / 2.0)
	
	# Island labels
	for idx in range(terrain.islands.size()):
		var isl = terrain.islands[idx]
		var ix = map_center.x + isl.x * map_scale
		var iy = map_center.y + isl.z * map_scale
		var is_main = (idx == 0)
		
		var lbl = Label.new()
		if is_main:
			lbl.text = tr("MAP_MAIN_ISLAND")
		else:
			lbl.text = tr("MAP_ISLAND") + " " + str(idx)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		lbl.position = Vector2(ix - 40, iy + isl.radius * map_scale * 0.3 + 2)
		lbl.size = Vector2(80, 16)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		map_viewport_container.add_child(lbl)
	
	# Compass rose (top-right)
	var north_lbl = Label.new()
	north_lbl.text = tr("DIR_N") + " ▲"
	north_lbl.add_theme_font_size_override("font_size", 14)
	north_lbl.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	north_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	north_lbl.add_theme_constant_override("shadow_offset_x", 1)
	north_lbl.add_theme_constant_override("shadow_offset_y", 1)
	north_lbl.position = Vector2(vp_size - 50, 16)
	map_viewport_container.add_child(north_lbl)
	
	# Force viewport update
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

# --- Item Selection ---

func refill_ammo():
	for key in weapon_instances:
		var w = weapon_instances[key]
		w.current_ammo = w.stats.max_ammo
	print("Player: Ammo refilled.")

func heal(amount: float):
	health = min(100.0, health + amount)
	emit_signal("health_changed", health)
	print("Player: Healed to ", health)

func add_banana(amount: int = 1):
	fruit_count += amount
	print("Player: Picked up banana. Total: ", fruit_count)

func _on_item_selected(item_name: String):
	if item_name != "" and item_name != equipped_item:
		last_equipped_item = item_name # Save for X toggle
	
	_deactivate_current_item()
	equipped_item = item_name
	
	if equipped_item != "":
		if held_items.has(equipped_item):
			held_items[equipped_item].visible = true
		elif weapon_instances.has(equipped_item):
			weapon_instances[equipped_item].visible = true
	
	# Lantern Sync: ensure flame state is correct
	if item_name == "lantern":
		_sync_lantern_flame()
	
	# Map: render content when equipping (but don't raise)
	if item_name == "map":
		_render_map_to_viewport()

func _stow_item():
	if equipped_item == "":
		# Restore previous item
		if last_equipped_item != "":
			_on_item_selected(last_equipped_item)
	else:
		# Stow current item
		_deactivate_current_item()
		equipped_item = ""
		# Hide all held items
		for key in held_items:
			held_items[key].visible = false

func _deactivate_current_item():
	item_raised = false
	scope_vignette_inner = 0.0 # Instant reset to prevent glitch
	if scope_overlay:
		scope_overlay.intensity = 0.0
		scope_overlay.visible = false
	
	for key in held_items:
		held_items[key].visible = false
	if held_items.has("lantern"):
		var flame = held_items["lantern"].get_node_or_null("Flame")
		if flame:
			flame.visible = lantern_on

# --- Weapon Logic ---

func _select_weapon_slot(slot_idx: int):
	if is_swapping: return
	# Only return if already active AND equipped
	if active_slot == slot_idx and equipped_item == weapon_slots[slot_idx]: return
	
	# Cancel current weapon reload if any
	var current_w = weapon_instances.get(weapon_slots[active_slot])
	if current_w: current_w.cancel_reload()
	
	is_swapping = true
	
	# Raise animation: drop weapon first
	var raise_tween = create_tween()
	raise_tween.tween_property(item_container, "position:y", -1.0, 0.1)
	raise_tween.parallel().tween_property(item_container, "rotation_degrees:x", 0.0, 0.1)
	
	_deactivate_current_item()
	
	# 0.3s swap time
	await get_tree().create_timer(WeaponStats.SWAP_TIME).timeout
	
	active_slot = slot_idx
	var w_name = weapon_slots[active_slot]
	_on_item_selected(w_name)
	
	# Raise it back up
	raise_tween = create_tween()
	raise_tween.tween_property(item_container, "position:y", 0.0, 0.15).set_ease(Tween.EASE_OUT)
	
	is_swapping = false
	print("Swapped to ", w_name)
	
	# Auto-reload if persistent state was empty
	var new_w = weapon_instances.get(w_name)
	if new_w and new_w.current_ammo == 0:
		item_raised = false
		_start_reload_with_sound(new_w, 0.4)

var shoot_sound: AudioStreamPlayer
var reload_sound: AudioStreamPlayer

func _try_fire_weapon():
	if is_swapping or _is_menu_open(): return
	# Only block if sprinting AND on floor (SoT style: can fire mid-air)
	if Input.is_action_pressed("sprint") and velocity.length() > 0.1 and is_on_floor(): return
	
	var w_name = weapon_slots[active_slot]
	var w_instance: Weapon = weapon_instances.get(w_name)
	if not w_instance: return
	
	if w_instance.is_reloading: return
	
	# Fire rate check (local to player or weapon? player for now)
	var now = Time.get_ticks_msec() / 1000.0
	if now - weapon_fire_times.get(w_name, 0.0) < w_instance.stats.fire_delay: return
	
	if w_instance.current_ammo <= 0:
		item_raised = false
	if w_instance.current_ammo <= 0:
		item_raised = false
		_start_reload_with_sound(w_instance, 0.4)
		return
	
	# FIRE!
	if w_instance.try_fire():
		# Sound
		if shoot_sound:
			shoot_sound.pitch_scale = randf_range(0.95, 1.05)
			shoot_sound.play()
			
		weapon_fire_times[w_name] = now
		_perform_raycast_shot(w_name, w_instance.stats)
		
		# Auto-reload after shot (SoT style: Immediate, Sound Delayed)
		item_raised = false
		_start_reload_with_sound(w_instance, 0.4)

func _perform_raycast_shot(w_name: String, stats: Dictionary):
	# Center of screen
	var center = get_viewport().get_visible_rect().size / 2
	
	var from = camera.project_ray_origin(center)
	var base_dir = camera.project_ray_normal(center)
	var to = from + base_dir * stats.ray_dist
	
	# SoT Accuracy:
	# - ADS: Perfect accuracy (Raycast straight)
	# - Hipfire: Cone of inaccuracy
	
	if equipped_item == "sniper" or equipped_item == "pistol":
		if not item_raised: # Hipfire
			var s = 0.05 # ~3 degrees spread
			var spread_vec = Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
			to = from + (base_dir + spread_vec).normalized() * stats.ray_dist
		else:
			# ADS: Perfect (default ray)
			pass
	
	if w_name == "blunderbuss":
		for i in range(stats.pellets):
			var spread_vec = Vector3(
				randf_range(-stats.spread, stats.spread),
				randf_range(-stats.spread, stats.spread),
				randf_range(-stats.spread, stats.spread)
			)
			var to_spread = from + (camera.project_ray_normal(center) + spread_vec).normalized() * stats.ray_dist
			_cast_single_bullet(from, to_spread, stats.damage)
	else:
		_cast_single_bullet(from, to, stats.damage)

func _cast_single_bullet(from: Vector3, to: Vector3, damage: float):
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var result = space_state.intersect_ray(query)
	
	if result:
		# Visual feedback: Bullet Tracer
		_spawn_bullet_tracer(from, result.position)
		# Hit debug
		_spawn_hit_debug(result.position)
		
		if result.collider is CharacterBody3D:
			emit_signal("hit_registered")
			if result.collider.has_method("take_damage"):
				result.collider.take_damage.rpc(damage, multiplayer.get_unique_id())
	else:
		# Tracer to max distance if we hit nothing
		_spawn_bullet_tracer(from, to)

func _spawn_bullet_tracer(start_pos: Vector3, end_pos: Vector3):
	var mesh_inst = MeshInstance3D.new()
	var cap = CylinderMesh.new()
	cap.top_radius = 0.015
	cap.bottom_radius = 0.015
	cap.height = 1.0 # Will be scaled
	mesh_inst.mesh = cap
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_inst.material_override = mat
	
	get_tree().root.add_child(mesh_inst)
	
	# Orient towards hit point
	mesh_inst.look_at_from_position(start_pos, end_pos)
	mesh_inst.rotate_object_local(Vector3.RIGHT, PI / 2)
	
	var dist = start_pos.distance_to(end_pos)
	
	# Animation: Slide from start to end
	var tween = create_tween()
	# Size is scaled to 0.5m tracer
	mesh_inst.scale.y = 0.5
	# Move the tracer forward
	tween.tween_property(mesh_inst, "global_position", end_pos, clamp(dist / 500.0, 0.05, 0.3)).from(start_pos)
	tween.tween_callback(mesh_inst.queue_free)

func _spawn_hit_debug(pos: Vector3):
	var mesh = MeshInstance3D.new()
	var sm = SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	mesh.mesh = sm
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0, 0)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.2, 0)
	mesh.material_override = mat
	get_tree().root.add_child(mesh)
	mesh.global_position = pos
	
	# Auto cleanup
	get_tree().create_timer(1.0).timeout.connect(mesh.queue_free)

func get_reload_progress() -> float:
	var w = weapon_instances.get(weapon_slots[active_slot])
	if w: return w.get_reload_progress()
	return 0.0

@rpc("any_peer", "call_local", "reliable")
func take_damage(amount: float, _attacker_id: int):
	if not is_multiplayer_authority(): return
	
	var now = Time.get_ticks_msec() / 1000.0
	
	# 2-tap logic: if hit twice within 0.25s, apply slight bonus or ensure death?
	# User: "Le 2-tap est possible uniquement si les deux tirs atteignent le torse ou la tête dans un intervalle de ≤ 0,25 s entre les impacts."
	# If we assume 100 HP is the threshold, the damage already totals > 100 for Sniper+Pistol (70+50=120).
	# The 0.25s window might be a requirement to actually kill? 
	# Meaning, if > 0.25s, maybe they survive with 1 HP? No, that's weird.
	# Usually "2-tap" means a combo that kills quickly.
	
	# 2-tap logic: if hit twice within 0.25s, ensure kill (e.g. total 120 dmg)
	health -= amount
	
	if now - last_hit_received_time <= WeaponStats.COMBO_WINDOW:
		# Double hit detected. If total damage from last hit + this hit > 100, they die.
		# Or just double the damage for the second hit in the window?
		# Let's say if hit within 0.25s, damage is increased by 20%.
		health -= amount * 0.2
	
	last_hit_received_time = now
	
	# Notify HUD (will be implemented next)
	emit_signal("health_changed", health)
	
	if health <= 0:
		_on_death()

func _on_death():
	print("Player died!")
	health = 100
	global_position = Vector3(0, 5, 0) # Spawn at origin or raft
	# Reset ammo
	for key in weapon_instances:
		var w = weapon_instances[key]
		w.current_ammo = w.stats.max_ammo

signal health_changed(new_health: float)
signal hit_registered()

# --- Input ---

func _unhandled_input(event):
	if not is_multiplayer_authority(): return
	
	var item_wheel = get_node_or_null("/root/Main/ItemWheel")
	if item_wheel and item_wheel.is_open:
		return
	
	if _is_menu_open():
		return
	
	# Weapon Swapping (1 and 2)
	if event.is_action_pressed("weapon_1"): _select_weapon_slot(0)
	if event.is_action_pressed("weapon_2"): _select_weapon_slot(1)
	
	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	# Manual Reload (R)
	if event is InputEventKey and event.keycode == KEY_R and event.pressed:
		var w = weapon_instances.get(weapon_slots[active_slot])
		if w and w.current_ammo < w.stats.max_ammo and not w.is_reloading:
			_start_reload_with_sound(w, 0.0)
		return
	
	# X to stow item (prevent spamming with echo check)
	if event is InputEventKey and event.keycode == KEY_X and event.pressed and not event.is_echo():
		_stow_item()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				# Only capture if we clicked in game world (handled by unhandled_input)
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				return
			# Left click PRESS
			var eq = equipped_item.to_lower()
			if eq in ["pistol", "sniper", "blunderbuss"]:
				_try_fire_weapon()
				return
			if equipped_item == "lantern":
				_toggle_lantern_light()
				return
			if equipped_item == "bucket":
				_bucket_swing()
				return
			# Hold items: map (raise), spyglass (zoom), compass (raise)
			if equipped_item == "map":
				item_raised = true
				_render_map_to_viewport()
				return
			if equipped_item == "spyglass":
				item_raised = true
				_update_scope_overlay()
				return
			if equipped_item == "compass":
				item_raised = true
				return
			if equipped_item == "fruit":
				_use_fruit()
				return
		else:
			# Left click RELEASE
			var eq = equipped_item.to_lower()
			if eq in ["map", "spyglass", "compass"]:
				item_raised = false
				if eq == "spyglass":
					_update_scope_overlay()
				return
	
	# Right click: hold to raise lantern or aim weapon
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			var active_w = weapon_instances.get(weapon_slots[active_slot])
			if active_w and active_w.is_reloading: return # Cannot aim while reloading
			if equipped_item in ["lantern", "pistol", "sniper", "blunderbuss"]:
				item_raised = true
				if equipped_item == "sniper":
					_update_scope_overlay()
		else:
			if equipped_item in ["lantern", "pistol", "sniper", "blunderbuss"]:
				item_raised = false
				if equipped_item == "sniper":
					_update_scope_overlay()
	
	if event is InputEventMouseMotion:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED: return
		
		var sens = mouse_sensitivity
		if item_raised and equipped_item == "spyglass":
			sens *= 0.35
		rotate_y(-event.relative.x * sens)
		camera.rotate_x(-event.relative.y * sens)
		camera.rotation.x = clamp(camera.rotation.x, -PI / 2, PI / 2)
		
	if event.is_action_pressed("interact"):
		try_interact()

func _toggle_lantern_light():
	lantern_on = !lantern_on
	_sync_lantern_flame()

func _sync_lantern_flame():
	if lantern_light:
		lantern_light.light_energy = 4.0 if lantern_on else 0.0
	var lantern_node = held_items.get("lantern")
	if not lantern_node: return
	var flame = lantern_node.get_node_or_null("Flame")
	if flame:
		var gmat = flame.material_override as StandardMaterial3D
		if gmat:
			gmat.emission_energy_multiplier = 2.0 if lantern_on else 0.0
			gmat.albedo_color = Color(1.0, 0.85, 0.4) if lantern_on else Color(0.3, 0.25, 0.15)
			# Explicitly ensure mesh visibility
			flame.visible = true

func _bucket_swing():
	var bucket_node = held_items.get("bucket")
	if not bucket_node: return
	# Scoop animation: dip forward then lift back up
	var tween = create_tween()
	tween.tween_property(bucket_node, "rotation_degrees:x", -60.0, 0.2).set_ease(Tween.EASE_OUT)
	tween.tween_property(bucket_node, "rotation_degrees:x", 15.0, 0.15).set_ease(Tween.EASE_IN)
	tween.tween_property(bucket_node, "rotation_degrees:x", 0.0, 0.25).set_ease(Tween.EASE_OUT)

# --- Raft Interaction ---

var current_raft: RigidBody3D = null
var is_piloting: bool = false
var original_parent: Node = null

func try_interact() -> void:
	if not is_multiplayer_authority(): return

	var from = camera.global_position
	var to = from + camera.project_ray_normal(get_viewport().get_visible_rect().size / 2) * 4.0
	
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	var result = space_state.intersect_ray(query)
	
	if result:
		var target = result.collider
		if target.has_method("interact"):
			target.interact(self)
			return
	
	# Fallback for legacy raft interaction if raycast missed but close
	var raft = get_node_or_null("/root/Main/Raft")
	if raft:
		var dist: float = global_position.distance_to(raft.global_position)
		if dist < 6.0:
			rpc_id(1, "request_interact_raft")

@rpc("any_peer", "call_local", "reliable")
func request_interact_raft():
	if not multiplayer.is_server(): return
	
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft: return
	
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0: sender_id = 1 # Local host
	
	var p_node = get_parent().get_node_or_null(str(sender_id))
	if not p_node:
		# Maybe already on raft?
		p_node = raft.get_node_or_null(str(sender_id))
	
	if not p_node: return

	p_node.toggle_raft_piloting.rpc(raft.get_path())

@rpc("authority", "call_local", "reliable")
func toggle_raft_piloting(raft_path: NodePath):
	var raft = get_node(raft_path)
	is_piloting = !is_piloting
	
	if is_piloting:
		current_raft = raft
		original_parent = get_parent()
		reparent(raft)
		position = Vector3(0, 1.5, 0)
		velocity = Vector3.ZERO
		raft.set_pilot(self)
	else:
		if current_raft and original_parent:
			var gpos = global_position
			var raft_vel = current_raft.linear_velocity
			reparent(original_parent)
			global_position = gpos + Vector3(2, 0, 0)
			velocity = raft_vel
			current_raft.set_pilot(null)
			current_raft = null

# --- Physics ---

func _physics_process(delta):
	if not is_multiplayer_authority(): return
	
	if is_frozen or is_piloting or _is_menu_open():
		if is_frozen: velocity = Vector3.ZERO
		# Allow looking around if only ItemWheel is open? No, SoT locks it.
		_update_item_visuals(delta)
		return

	var speed = WALK_SPEED
	is_moving = false
	
	# Water splash detection
	var in_water = global_position.y < -0.1
	if in_water and not was_in_water:
		if velocity.y < -4.0: # Significant impact
			var net = get_node_or_null("/root/Main/NetworkManager")
			if net:
				net.rpc_spawn_splash.rpc(global_position, 1.0)
	was_in_water = in_water
	
	var is_crouching = Input.is_action_pressed("crouch") and is_on_floor()
	if is_crouching:
		speed = CROUCH_SPEED
		collision_shape.shape.height = move_toward(collision_shape.shape.height, CAPSULE_HEIGHT_CROUCH, delta * 5.0)
		collision_shape.position.y = move_toward(collision_shape.position.y, CAPSULE_HEIGHT_CROUCH / 2.0, delta * 5.0)
		camera.position.y = move_toward(camera.position.y, CAMERA_Y_CROUCH, delta * 5.0)
	else:
		collision_shape.shape.height = move_toward(collision_shape.shape.height, CAPSULE_HEIGHT_NORMAL, delta * 5.0)
		collision_shape.position.y = move_toward(collision_shape.position.y, CAPSULE_HEIGHT_NORMAL / 2.0, delta * 5.0)
		camera.position.y = move_toward(camera.position.y, CAMERA_Y_NORMAL, delta * 5.0)
		if Input.is_action_pressed("sprint"):
			speed = SPRINT_SPEED
	
	if not is_on_floor():
		if global_position.y < WATER_LEVEL:
			speed = SWIM_SPEED
			if Input.is_action_pressed("sprint"):
				speed *= 1.8 # Fast paddle
			velocity.y -= (gravity * 0.1) * delta
			if velocity.y < -2.0: velocity.y = -2.0
			if Input.is_action_pressed("jump"):
				velocity.y = 2.0
		else:
			velocity.y -= gravity * delta
	else:
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

	# Sprint cancel reload
	var w = weapon_instances.get(weapon_slots[active_slot])
	if w and w.is_reloading:
		# Sprint cancels reload (SoT mechanic)
		if Input.is_action_pressed("sprint") and velocity.length() > 2.0 and is_on_floor():
			w.cancel_reload()
			reload_sound.stop()
			print("Player: Reload canceled by sprint")

	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move_dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	var accel = 10.0
	var friction = 10.0
	if not is_on_floor():
		accel = 2.0
		friction = 1.0
	
	if move_dir:
		is_moving = true
		velocity.x = lerp(velocity.x, move_dir.x * speed, delta * accel)
		velocity.z = lerp(velocity.z, move_dir.z * speed, delta * accel)
		
		# Walk Sound
		if is_on_floor() and velocity.length() > 2.0: # Minimum speed threshold
			time_since_last_step += delta
			var interval = 0.5 if speed == WALK_SPEED else 0.35
			if speed == CROUCH_SPEED: interval = 0.6
			
			if time_since_last_step > interval:
				time_since_last_step = 0.0
				if walk_sound and walk_sound.stream:
					walk_sound.pitch_scale = randf_range(0.9, 1.1)
					walk_sound.play()
		elif walk_sound and walk_sound.playing:
			# Stop sound if moving but in air (jumping/falling)
			walk_sound.stop()
	else:
		velocity.x = lerp(velocity.x, 0.0, delta * friction)
		velocity.z = lerp(velocity.z, 0.0, delta * friction)
		time_since_last_step = 0.5 # Reset so next step is immediate
		# Stop sound immediately to prevent "sliding" audio
		if walk_sound and walk_sound.playing:
			walk_sound.stop()

	move_and_slide()
	
	# Head Bob
	if is_moving and is_on_floor():
		t_bob += delta * velocity.length() * float(is_on_floor())
		var bob_amount = BOB_AMP
		if Input.is_action_pressed("sprint") and not Input.is_action_pressed("crouch"):
			bob_amount *= 1.5
		camera.transform.origin.y = camera.position.y + sin(t_bob * BOB_FREQ) * bob_amount
		camera.transform.origin.x = cos(t_bob * BOB_FREQ * 0.5) * bob_amount * 0.5
	else:
		t_bob = 0.0
		camera.transform.origin.y = lerp(camera.transform.origin.y, camera.position.y, delta * 5.0)
		camera.transform.origin.x = lerp(camera.transform.origin.x, 0.0, delta * 5.0)
	
	_update_item_visuals(delta)

func _update_item_visuals(delta):
	# Update visuals for all clients if equipped_item changed
	for key in held_items:
		held_items[key].visible = (equipped_item == key)
	
	for key in weapon_instances:
		weapon_instances[key].visible = (equipped_item == key)
	
	if not is_multiplayer_authority(): return
	
	# FOV
	var target_fov = current_base_fov
	if (item_raised and equipped_item == "spyglass"):
		target_fov = SPYGLASS_FOV
	elif (item_raised and equipped_item == "sniper"):
		target_fov = 40.0 # Sniper zoom (wider than spyglass)
	elif Input.is_action_pressed("sprint") and not Input.is_action_pressed("crouch"):
		target_fov = current_sprint_fov
	
	camera.fov = lerp(camera.fov, target_fov, delta * 8.0)
	
	# Sprint Hide Animation
	var sprint_offset = 0.0
	if Input.is_action_pressed("sprint") and velocity.length() > 0.1 and is_on_floor():
		sprint_offset = -1.0 # Lower weapon completely
	
	# Hand sway
	if equipped_item != "":
		item_sway += delta * velocity.length() * 0.8
		var sway_x = sin(item_sway * 1.5) * 0.003
		var sway_y = sin(item_sway * 3.0) * 0.002
		# Apply sway to base position
		hand_anchor.position.x = 0.35 + sway_x
		hand_anchor.position.y = -0.25 + sway_y + sprint_offset
		hand_anchor.position.z = -0.5
	
	# Spyglass / Sniper raise to eye
	if equipped_item == "spyglass":
		var node = held_items.get(equipped_item)
		if node:
			node.visible = not item_raised
	elif equipped_item == "sniper" or equipped_item == "spyglass":
		var node = held_items.get(equipped_item) if equipped_item == "spyglass" else weapon_instances.get(equipped_item)
		if node:
			node.visible = not item_raised
		
		# Animate scope overlay (Restored for both Spyglass and Sniper)
		if item_raised:
			scope_vignette_inner = lerp(scope_vignette_inner, 1.0, delta * 8.0)
		else:
			scope_vignette_inner = lerp(scope_vignette_inner, 0.0, delta * 12.0)
		
		if scope_overlay:
			scope_overlay.intensity = scope_vignette_inner
			scope_overlay.visible = scope_vignette_inner > 0.01
	
	# Generic Weapon ADS animation (Pistol / Blunder / Sniper)
	var eq = equipped_item.to_lower()
	if item_raised and (eq == "pistol" or eq == "blunderbuss"):
		var w_node = weapon_instances.get(eq)
		if w_node:
			var ads_pos = Vector3(-0.35, 0.1, 0.1)
			w_node.position = w_node.position.lerp(ads_pos, delta * 12.0)
	elif item_raised and eq == "sniper":
		# Sniper doesn't need ADS model lerp because we hide the node and show overlay
		# But we ensure it's at zero for when we exit ADS
		var w_node = weapon_instances.get(eq)
		if w_node: w_node.position = Vector3.ZERO
	elif not item_raised and (eq == "pistol" or eq == "blunderbuss" or eq == "sniper"):
		var w_node = weapon_instances.get(eq)
		if w_node and not w_node.is_reloading:
			w_node.position = w_node.position.lerp(Vector3.ZERO, delta * 12.0)
	
	# Compass raise/lower + needle
	if equipped_item == "compass":
		var holder = held_items["compass"].get_node_or_null("NeedleHolder")
		if holder:
			# The needle should point North (global Z axis)
			# We rotate the holder to counteract the character's global rotation
			holder.global_rotation = Vector3(0, 0, 0)
		
		var target_pos = Vector3(0.015, 0.05, 0.08)
		var target_rot = Vector3(0, 0, 0)
		if item_raised:
			# Rapprochée du visage et mieux orientée
			target_pos = Vector3(0.0, 0.22, 0.28)
			target_rot = Vector3(-25.0, 0, 0)
		
		held_items["compass"].position = lerp(held_items["compass"].position, target_pos, delta * 12.0)
		held_items["compass"].rotation_degrees = lerp(held_items["compass"].rotation_degrees, target_rot, delta * 12.0)
	
	# Map raise/lower animation
	if equipped_item == "map":
		var map_node = held_items["map"]
		# Raised: map held right in front of face, centered
		var target_pos = Vector3(-0.2, 0.15, 0.22) if item_raised else Vector3(0.0, 0.0, 0.0)
		var target_rot_x = -90.0 if item_raised else -40.0
		map_node.position = map_node.position.lerp(target_pos, delta * 8.0)
		map_node.rotation_degrees.x = lerp(map_node.rotation_degrees.x, target_rot_x, delta * 8.0)
		
		# Live update player marker position on map
		if item_raised:
			_update_map_player_marker()
	
	# Lantern raise/lower animation
	if equipped_item == "lantern":
		if lantern_light:
			lantern_light.omni_range = lerp(lantern_light.omni_range, 25.0 if item_raised else 15.0, delta * 5.0)
		var lantern_node = held_items["lantern"]
		# Raised: held up high to illuminate
		# Lowered: at hip level
		var target_pos = Vector3(0.15, 0.2, 0.05) if item_raised else Vector3(0.15, 0.05, 0.0)
		lantern_node.position = lantern_node.position.lerp(target_pos, delta * 8.0)
	
	# Bucket raise/lower animation
	if equipped_item == "bucket":
		var bucket_node = held_items["bucket"]
		var target_pos = Vector3(0.0, 0.1, 0.05) if item_raised else Vector3(0.0, 0.0, 0.0)
		bucket_node.position = bucket_node.position.lerp(target_pos, delta * 8.0)
	
	# Lantern flicker
	if lantern_on and lantern_light:
		lantern_light.light_energy = 4.0 + sin(Time.get_ticks_msec() * 0.012) * 0.4

func _update_map_player_marker():
	if not map_viewport_container: return
	var marker = map_viewport_container.get_node_or_null("PlayerMarker")
	if not marker: return
	
	var vp_size = 512
	# Scale for 2048 world bound (radius 1024)
	var map_scale = float(vp_size - 60) / 1200.0
	var map_center = Vector2(vp_size / 2.0, vp_size / 2.0 + 15)
	var px = map_center.x + global_position.x * map_scale
	var py = map_center.y + global_position.z * map_scale
	marker.position = Vector2(px - 10, py - 16)
	marker.rotation = rotation.y
	
	# Force viewport redraw for marker
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func force_map_update():
	print("Player: Map texture update triggered by generator")
	if map_viewport:
		map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _use_fruit():
	if fruit_count > 0:
		fruit_count -= 1
		
		# AAA Animation: Move banana to "mouth"
		var fruit_item = held_items.get("fruit")
		if fruit_item:
			var tween = create_tween()
			var target_pos = Vector3(0, -0.1, -0.1) # Closer to face
			tween.tween_property(fruit_item, "position", target_pos, 0.4).set_ease(Tween.EASE_OUT)
			tween.tween_property(fruit_item, "rotation_degrees:x", 45.0, 0.4)
			# Drop it back and hide after eating
			tween.tween_interval(0.2)
			tween.tween_property(fruit_item, "position:y", -1.0, 0.3).set_ease(Tween.EASE_IN)
			await tween.finished
			fruit_item.position = Vector3.ZERO # Reset
			fruit_item.rotation_degrees.x = 0
		
		# Heals 40 HP (Sea of Thieves style)
		# Allow eating at 100 HP (satisfaction/waste)
		health = clamp(health + 40.0, 0.0, 100.0)
		
		# Still emit if changed or just to show HUD
		emit_signal("health_changed", health)
		print("Player: Consumed fruit, health is now ", health)
	else:
		print("Player: No fruit left!")

func _is_menu_open() -> bool:
	var pause = get_node_or_null("/root/Main/Manager/CanvasLayer/PauseMenu")
	if pause and pause.visible: return true
	var wheel = get_node_or_null("/root/Main/ItemWheel")
	if wheel and wheel.is_open: return true
	var main_menu = get_node_or_null("/root/Main/NetworkManager/CanvasLayer/MainMenu")
	if main_menu and main_menu.visible: return true
	return false

func _start_reload_with_sound(w: Weapon, delay_audio: float = 0.0):
	if w != weapon_instances.get(equipped_item): return
	# Start MECHANIC immediately (so animation/state feel responsive)
	w.start_reload()
	
	# Play SOUND with optional delay (to avoid clashes)
	if reload_sound:
		if delay_audio > 0.0:
			get_tree().create_timer(delay_audio).timeout.connect(func():
				# Re-check equipping before playing sound
				if w == weapon_instances.get(equipped_item) and w.is_reloading:
					reload_sound.pitch_scale = randf_range(0.95, 1.05)
					reload_sound.play()
			)
		else:
			reload_sound.pitch_scale = randf_range(0.95, 1.05)
			reload_sound.play()

func _setup_audio():
	walk_sound = _create_audio_player("res://assets/sounds/player/walk.mp3", -10.0)
	shoot_sound = _create_audio_player("res://assets/sounds/player/shoot.mp3", -5.0)
	reload_sound = _create_audio_player("res://assets/sounds/player/reload.mp3", -5.0)

func _create_audio_player(path: String, volume_db: float) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = volume_db
	p.bus = "SFX"
	add_child(p)
	return p
