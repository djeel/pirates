extends CharacterBody3D

# Settings
const WALK_SPEED = 5.0
const SPRINT_SPEED = 9.0
const CROUCH_SPEED = 2.5
const SWIM_SPEED = 3.5
const JUMP_VELOCITY = 6.5
const GRAVITY_MULTIPLIER = 1.5

# Head Bob
const BOB_FREQ = 2.0
const BOB_AMP = 0.08
var t_bob = 0.0

# FOV
const BASE_FOV = 75.0
const SPRINT_FOV = 85.0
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

var gravity = ProjectSettings.get_setting("physics/3d/default_gravity") * GRAVITY_MULTIPLIER

# --- Item System ---
var equipped_item: String = ""
var item_raised: bool = false # Universal raise state (right click)
var lantern_on: bool = false
var lantern_light: OmniLight3D = null

# 3D held items (children of camera)
var held_items: Dictionary = {} # name -> Node3D
var hand_anchor: Node3D
var item_sway: float = 0.0

# Map SubViewport
var map_viewport: SubViewport
var map_viewport_container: Control

# Spyglass scope overlay
var scope_canvas: CanvasLayer
var scope_overlay: Control
var scope_vignette_inner: float = 0.0 # Animated # Root container inside viewport

func _ready():
	call_deferred("_capture_mouse")
	_setup_hand_anchor()
	_create_held_items()
	_create_scope_overlay()
	
	await get_tree().process_frame
	var item_wheel = get_node_or_null("/root/Main/ItemWheel")
	if item_wheel:
		item_wheel.item_selected.connect(_on_item_selected)

func _capture_mouse():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# --- 3D Item Setup ---

func _setup_hand_anchor():
	hand_anchor = Node3D.new()
	hand_anchor.name = "HandAnchor"
	hand_anchor.position = Vector3(0.35, -0.25, -0.5)
	camera.add_child(hand_anchor)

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
	hand_anchor.add_child(spyglass)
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
	
	var needle_mesh = BoxMesh.new()
	needle_mesh.size = Vector3(0.005, 0.008, 0.045)
	var needle_mat = StandardMaterial3D.new()
	needle_mat.albedo_color = Color(0.85, 0.12, 0.1)
	var needle_inst = MeshInstance3D.new()
	needle_inst.mesh = needle_mesh
	needle_inst.material_override = needle_mat
	needle_inst.position.y = 0.02
	needle_inst.name = "Needle"
	compass.add_child(needle_inst)
	
	var needle_s = BoxMesh.new()
	needle_s.size = Vector3(0.005, 0.008, 0.035)
	var needle_s_mat = StandardMaterial3D.new()
	needle_s_mat.albedo_color = Color(0.2, 0.2, 0.5)
	var needle_s_inst = MeshInstance3D.new()
	needle_s_inst.mesh = needle_s
	needle_s_inst.material_override = needle_s_mat
	needle_s_inst.position = Vector3(0, 0.02, -0.04)
	needle_s_inst.name = "NeedleS"
	compass.add_child(needle_s_inst)
	
	compass.rotation_degrees = Vector3(-30, 0, 5)
	compass.position = Vector3(0.0, 0.05, 0.08)
	compass.scale = Vector3(1.3, 1.3, 1.3)
	compass.visible = false
	hand_anchor.add_child(compass)
	held_items["compass"] = compass
	
	# --- LANTERN ---
	var lantern = Node3D.new()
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
	lantern_light.omni_range = 15.0
	lantern_light.omni_attenuation = 1.2
	lantern_light.shadow_enabled = true
	lantern_light.name = "LanternLight"
	lantern.add_child(lantern_light)
	
	lantern.scale = Vector3(2.0, 2.0, 2.0)
	lantern.position = Vector3(0.2, 0.05, 0.0) # Shifted right
	lantern.visible = false
	hand_anchor.add_child(lantern)
	held_items["lantern"] = lantern
	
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
	hand_anchor.add_child(bucket)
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
	map_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_viewport_container.size = Vector2(512, 512)
	map_viewport.add_child(map_viewport_container)
	
	# Plane mesh textured with the SubViewport
	var map_mesh = PlaneMesh.new()
	map_mesh.size = Vector2(0.35, 0.25)
	
	var map_mat = StandardMaterial3D.new()
	map_mat.albedo_texture = map_viewport.get_texture()
	map_mat.roughness = 0.95
	map_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	var map_inst = MeshInstance3D.new()
	map_inst.mesh = map_mesh
	map_inst.material_override = map_mat
	map_inst.rotation_degrees = Vector3(180, 0, 0) # Flip so textured face points toward camera
	map_inst.name = "MapMesh"
	map_obj.add_child(map_inst)
	
	# Rolled edges (wooden dowels)
	var roll = CylinderMesh.new()
	roll.top_radius = 0.006
	roll.bottom_radius = 0.006
	roll.height = 0.25
	var roll_mat = StandardMaterial3D.new()
	roll_mat.albedo_color = Color(0.55, 0.4, 0.22)
	roll_mat.roughness = 0.8
	
	var roll_l = MeshInstance3D.new()
	roll_l.mesh = roll
	roll_l.material_override = roll_mat
	roll_l.position = Vector3(-0.175, 0.0, 0)
	map_inst.add_child(roll_l)
	
	var roll_r = MeshInstance3D.new()
	roll_r.mesh = roll
	roll_r.material_override = roll_mat
	roll_r.position = Vector3(0.175, 0.0, 0)
	map_inst.add_child(roll_r)
	
	map_obj.position = Vector3(-0.2, 0.05, 0.0)
	map_obj.rotation_degrees = Vector3(-40, 0, 5)
	map_obj.visible = false
	hand_anchor.add_child(map_obj)
	held_items["map"] = map_obj

func _create_scope_overlay():
	scope_canvas = CanvasLayer.new()
	scope_canvas.name = "ScopeCanvas"
	scope_canvas.layer = 5
	add_child(scope_canvas)
	
	# Custom drawn scope overlay
	var ScopeOverlayScript = preload("res://scripts/ScopeOverlay.gd")
	var scope_draw = ScopeOverlayScript.new()
	scope_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_draw.visible = false
	scope_draw.name = "ScopeOverlay"
	scope_canvas.add_child(scope_draw)
	scope_overlay = scope_draw

func _update_scope_overlay():
	if scope_overlay:
		scope_overlay.visible = (item_raised and equipped_item == "spyglass")
		if not (item_raised and equipped_item == "spyglass"):
			scope_vignette_inner = 0.0

# --- Map rendering into SubViewport ---

func _render_map_to_viewport():
	if not map_viewport: return
	
	# Clear previous content
	for child in map_viewport_container.get_children():
		child.queue_free()
	
	var vp_size = 512
	
	# Parchment background (aged paper)
	var bg = ColorRect.new()
	bg.size = Vector2(vp_size, vp_size)
	bg.color = Color(0.82, 0.74, 0.58)
	map_viewport_container.add_child(bg)
	
	# Aged paper texture effect (layered color rects for worn look)
	var stain1 = ColorRect.new()
	stain1.size = Vector2(180, 140)
	stain1.position = Vector2(20, 300)
	stain1.color = Color(0.75, 0.67, 0.5, 0.4)
	map_viewport_container.add_child(stain1)
	var stain2 = ColorRect.new()
	stain2.size = Vector2(120, 90)
	stain2.position = Vector2(350, 50)
	stain2.color = Color(0.78, 0.7, 0.52, 0.3)
	map_viewport_container.add_child(stain2)
	
	# Burnt/dark border (thicker, more authentic)
	var border_w = 14
	var border_color = Color(0.45, 0.35, 0.2)
	var inner_color = Color(0.55, 0.45, 0.28, 0.5)
	# Outer dark border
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
	# Inner lighter border
	for edge_data in [
		[Vector2(border_w, border_w), Vector2(vp_size - border_w * 2, 6)],
		[Vector2(border_w, vp_size - border_w - 6), Vector2(vp_size - border_w * 2, 6)],
		[Vector2(border_w, border_w), Vector2(6, vp_size - border_w * 2)],
		[Vector2(vp_size - border_w - 6, border_w), Vector2(6, vp_size - border_w * 2)],
	]:
		var edge = ColorRect.new()
		edge.position = edge_data[0]
		edge.size = edge_data[1]
		edge.color = inner_color
		map_viewport_container.add_child(edge)
	
	# Title (hand-drawn style)
	var title = Label.new()
	title.text = "⚓ " + tr("MAP_TITLE") + " ⚓"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.25, 0.15, 0.05))
	title.add_theme_color_override("font_shadow_color", Color(0.6, 0.5, 0.35, 0.3))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(vp_size, 35)
	title.position = Vector2(0, 22)
	map_viewport_container.add_child(title)
	
	# Decorative line under title
	var title_line = ColorRect.new()
	title_line.size = Vector2(vp_size - 80, 2)
	title_line.position = Vector2(40, 55)
	title_line.color = Color(0.4, 0.3, 0.18, 0.6)
	map_viewport_container.add_child(title_line)
	
	# Get islands
	var terrain = get_node_or_null("/root/Main/TerrainGenerator")
	if not terrain: return
	
	var map_scale = float(vp_size - 80) / 600.0
	var map_center = Vector2(vp_size / 2.0, vp_size / 2.0 + 20)
	
	# Water area with subtle blue tint
	var water_bg = ColorRect.new()
	water_bg.size = Vector2(vp_size - 50, vp_size - 90)
	water_bg.position = Vector2(25, 65)
	water_bg.color = Color(0.6, 0.68, 0.72, 0.15)
	map_viewport_container.add_child(water_bg)
	
	# Draw islands as circles with coastlines
	for idx in range(terrain.islands.size()):
		var isl = terrain.islands[idx]
		var ix = map_center.x + isl.x * map_scale
		var iy = map_center.y + isl.z * map_scale
		
		var dot_size = max(isl.radius * map_scale * 0.7, 16.0)
		var is_main = (idx == 0)
		
		# Sandy coastline ring (outer)
		var coast = ColorRect.new()
		coast.size = Vector2(dot_size + 6, dot_size + 6)
		coast.position = Vector2(ix - (dot_size + 6) / 2.0, iy - (dot_size + 6) / 2.0)
		coast.color = Color(0.72, 0.65, 0.45, 0.6)
		map_viewport_container.add_child(coast)
		
		# Island fill (green for land)
		var dot = ColorRect.new()
		dot.size = Vector2(dot_size, dot_size)
		dot.position = Vector2(ix - dot_size / 2.0, iy - dot_size / 2.0)
		if is_main:
			dot.color = Color(0.35, 0.5, 0.28) # Darker green for main island
		else:
			dot.color = Color(0.45, 0.58, 0.35)
		map_viewport_container.add_child(dot)
		
		# Mountain/tree symbol on main island
		if is_main:
			var mountain = Label.new()
			mountain.text = "🌴"
			mountain.add_theme_font_size_override("font_size", 12)
			mountain.position = Vector2(ix - 8, iy - 10)
			map_viewport_container.add_child(mountain)
		
		# Island label (ink style)
		var lbl = Label.new()
		if is_main:
			lbl.text = tr("MAP_MAIN_ISLAND")
		else:
			lbl.text = tr("MAP_ISLAND") + " " + str(idx)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.2, 0.12, 0.05))
		lbl.position = Vector2(ix - 40, iy + dot_size / 2.0 + 3)
		lbl.size = Vector2(80, 18)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		map_viewport_container.add_child(lbl)
	
	# Player marker (red triangle with ink style)
	var px = map_center.x + global_position.x * map_scale
	var py = map_center.y + global_position.z * map_scale
	var marker = Label.new()
	marker.text = "▲"
	marker.add_theme_font_size_override("font_size", 22)
	marker.add_theme_color_override("font_color", Color(0.8, 0.15, 0.05))
	marker.add_theme_color_override("font_shadow_color", Color(0.3, 0.05, 0.0, 0.5))
	marker.add_theme_constant_override("shadow_offset_x", 1)
	marker.add_theme_constant_override("shadow_offset_y", 1)
	marker.position = Vector2(px - 10, py - 14)
	marker.size = Vector2(20, 22)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.pivot_offset = Vector2(10, 11)
	marker.rotation = rotation.y
	marker.name = "PlayerMarker"
	map_viewport_container.add_child(marker)
	
	# Compass rose (top-right corner)
	var rose_x = vp_size - 60
	var rose_y = 25
	var north_lbl = Label.new()
	north_lbl.text = tr("DIR_N")
	north_lbl.add_theme_font_size_override("font_size", 16)
	north_lbl.add_theme_color_override("font_color", Color(0.3, 0.18, 0.08))
	north_lbl.position = Vector2(rose_x - 4, rose_y)
	north_lbl.size = Vector2(20, 18)
	map_viewport_container.add_child(north_lbl)
	var rose_arrow = Label.new()
	rose_arrow.text = "✦"
	rose_arrow.add_theme_font_size_override("font_size", 26)
	rose_arrow.add_theme_color_override("font_color", Color(0.5, 0.35, 0.15, 0.7))
	rose_arrow.position = Vector2(rose_x - 10, rose_y + 14)
	map_viewport_container.add_child(rose_arrow)
	
	# Force viewport update
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

# --- Item Selection ---

func _on_item_selected(item_name: String):
	_deactivate_current_item()
	equipped_item = item_name
	
	# Show the 3D model
	for key in held_items:
		held_items[key].visible = (key == item_name)
	
	# Map: render content when equipping (but don't raise)
	if item_name == "map":
		_render_map_to_viewport()

func _deactivate_current_item():
	item_raised = false
	_update_scope_overlay() # Ensure scope overlay is hidden
	for key in held_items:
		held_items[key].visible = false
	if held_items.has("lantern"):
		var flame = held_items["lantern"].get_node_or_null("Flame")
		if flame:
			flame.visible = lantern_on

# --- Input ---

func _input(event):
	var item_wheel = get_node_or_null("/root/Main/ItemWheel")
	if item_wheel and item_wheel.is_open:
		return
	
	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				return
			# Left click PRESS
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
		else:
			# Left click RELEASE
			if equipped_item in ["map", "spyglass", "compass"]:
				item_raised = false
				if equipped_item == "spyglass":
					_update_scope_overlay()
				return
	
	# Right click: hold to raise lantern
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if equipped_item == "lantern":
				item_raised = true
		else:
			if equipped_item == "lantern":
				item_raised = false
	
	if event is InputEventMouseMotion:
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
	if lantern_light:
		lantern_light.light_energy = 4.0 if lantern_on else 0.0
	var flame = held_items["lantern"].get_node_or_null("Flame")
	if flame:
		var gmat = flame.material_override as StandardMaterial3D
		if gmat:
			gmat.emission_energy_multiplier = 2.0 if lantern_on else 0.0
			gmat.albedo_color = Color(1.0, 0.85, 0.4) if lantern_on else Color(0.3, 0.25, 0.15)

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
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft: return
	var dist: float = global_position.distance_to(raft.global_position)
	if dist > 6.0: return
	
	is_piloting = !is_piloting
	
	if is_piloting:
		current_raft = raft
		original_parent = get_parent()
		original_parent.remove_child(self)
		raft.add_child(self)
		position = Vector3(0, 1.5, 0)
		velocity = Vector3.ZERO
		raft.set_pilot(self)
	else:
		if current_raft and original_parent:
			var gpos = global_position
			var raft_vel = current_raft.linear_velocity
			current_raft.remove_child(self)
			original_parent.add_child(self)
			global_position = gpos + Vector3(2, 0, 0)
			velocity = raft_vel
			current_raft.set_pilot(null)
			current_raft = null

# --- Physics ---

func _physics_process(delta):
	if is_piloting:
		_update_item_visuals(delta)
		return

	var speed = WALK_SPEED
	var is_moving = false
	
	if Input.is_action_pressed("crouch"):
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
			velocity.y -= (gravity * 0.1) * delta
			if velocity.y < -2.0: velocity.y = -2.0
			if Input.is_action_pressed("jump"):
				velocity.y = 2.0
		else:
			velocity.y -= gravity * delta
	else:
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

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
	else:
		velocity.x = lerp(velocity.x, 0.0, delta * friction)
		velocity.z = lerp(velocity.z, 0.0, delta * friction)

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
	# FOV
	var target_fov = BASE_FOV
	if (item_raised and equipped_item == "spyglass"):
		target_fov = SPYGLASS_FOV
	elif Input.is_action_pressed("sprint") and not Input.is_action_pressed("crouch"):
		target_fov = SPRINT_FOV
	camera.fov = lerp(camera.fov, target_fov, delta * 8.0)
	
	# Hand sway
	if equipped_item != "":
		item_sway += delta * velocity.length() * 0.8
		var sway_x = sin(item_sway * 1.5) * 0.003
		var sway_y = sin(item_sway * 3.0) * 0.002
		hand_anchor.position.x = 0.35 + sway_x
		hand_anchor.position.y = -0.25 + sway_y
	
	# Spyglass raise to eye
	if equipped_item == "spyglass":
		var spy = held_items["spyglass"]
		# Hide 3D model when scope is active (so tube doesn't block view)
		spy.visible = not item_raised
		# Animate scope overlay
		if item_raised:
			scope_vignette_inner = lerp(scope_vignette_inner, 1.0, delta * 6.0)
		else:
			scope_vignette_inner = lerp(scope_vignette_inner, 0.0, delta * 8.0)
		if scope_overlay:
			scope_overlay.intensity = scope_vignette_inner
	
	# Compass raise/lower + needle
	if equipped_item == "compass":
		var compass_node = held_items["compass"]
		# Raised: closer to face for reading
		var target_pos = Vector3(0.0, 0.15, 0.1) if item_raised else Vector3(0.0, 0.08, 0.05)
		var target_rot_x = -65.0 if item_raised else -55.0
		compass_node.position = compass_node.position.lerp(target_pos, delta * 8.0)
		compass_node.rotation_degrees.x = lerp(compass_node.rotation_degrees.x, target_rot_x, delta * 8.0)
		var needle = compass_node.get_node_or_null("Needle")
		var needle_s = compass_node.get_node_or_null("NeedleS")
		if needle:
			needle.rotation.y = - rotation.y
		if needle_s:
			needle_s.rotation.y = - rotation.y
	
	# Map raise/lower animation
	if equipped_item == "map":
		var map_node = held_items["map"]
		# Raised: map held up close to face for reading
		# Lowered: map at rest more to the right
		var target_pos = Vector3(-0.15, 0.22, 0.15) if item_raised else Vector3(0.05, 0.0, 0.0)
		var target_rot_x = -75.0 if item_raised else -40.0
		map_node.position = map_node.position.lerp(target_pos, delta * 8.0)
		map_node.rotation_degrees.x = lerp(map_node.rotation_degrees.x, target_rot_x, delta * 8.0)
		
		# Live update player marker position on map
		if item_raised:
			_update_map_player_marker()
	
	# Lantern raise/lower animation
	if equipped_item == "lantern":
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
	var map_scale = float(vp_size - 60) / 600.0
	var map_center = Vector2(vp_size / 2.0, vp_size / 2.0 + 15)
	var px = map_center.x + global_position.x * map_scale
	var py = map_center.y + global_position.z * map_scale
	marker.position = Vector2(px - 10, py - 16)
	marker.rotation = rotation.y
	
	# Force viewport redraw for marker
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
