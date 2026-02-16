extends CanvasLayer
## HUD — Minimal display: coords, time, interaction prompts

@onready var player: CharacterBody3D = null
@onready var day_night: Node3D = null

# Info
var coord_label: Label
var time_label: Label
var interaction_label: Label
var seed_label: Label

const INTERACT_DISTANCE = 6.0

func _ready():
	await get_tree().process_frame
	player = get_node_or_null("/root/Main/Player")
	day_night = get_node_or_null("/root/Main/DayNightCycle")
	_create_ui()

func _create_ui():
	_create_bottom_info()
	_create_seed_display()

# --- Bottom info (subtle, minimal) ---

func _create_bottom_info():
	# Coordinates (bottom-left, very subtle)
	coord_label = Label.new()
	coord_label.add_theme_font_size_override("font_size", 13)
	coord_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	coord_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	coord_label.add_theme_constant_override("shadow_offset_x", 1)
	coord_label.add_theme_constant_override("shadow_offset_y", 1)
	coord_label.position = Vector2(20, -35)
	coord_label.anchors_preset = Control.PRESET_BOTTOM_LEFT
	coord_label.size = Vector2(150, 20)
	coord_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coord_label)
	
	# Time (bottom-left, below coords)
	time_label = Label.new()
	time_label.add_theme_font_size_override("font_size", 13)
	time_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	time_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	time_label.add_theme_constant_override("shadow_offset_x", 1)
	time_label.add_theme_constant_override("shadow_offset_y", 1)
	time_label.position = Vector2(20, -18)
	time_label.anchors_preset = Control.PRESET_BOTTOM_LEFT
	time_label.size = Vector2(200, 20)
	time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(time_label)
	
	# Interaction prompt (bottom center, clean)
	interaction_label = Label.new()
	interaction_label.add_theme_font_size_override("font_size", 18)
	interaction_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	interaction_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	interaction_label.add_theme_constant_override("shadow_offset_x", 1)
	interaction_label.add_theme_constant_override("shadow_offset_y", 1)
	interaction_label.anchors_preset = Control.PRESET_CENTER_BOTTOM
	interaction_label.position = Vector2(-150, -65)
	interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_label.custom_minimum_size = Vector2(300, 30)
	interaction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(interaction_label)

func _create_seed_display():
	seed_label = Label.new()
	seed_label.add_theme_font_size_override("font_size", 12)
	seed_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.2))
	seed_label.anchors_preset = Control.PRESET_TOP_RIGHT
	seed_label.position = Vector2(-220, 8)
	seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	seed_label.size = Vector2(200, 18)
	seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(seed_label)

func _process(_delta):
	if not player:
		player = get_node_or_null("/root/Main/Player")
		if not player: return
	
	_update_coords()
	_update_time()
	_update_interaction()
	_update_seed()

func _update_coords():
	var pos = player.global_position
	coord_label.text = str(int(pos.x)) + ", " + str(int(pos.z))

func _update_time():
	if not day_night:
		day_night = get_node_or_null("/root/Main/DayNightCycle")
		if not day_night: return
	
	var t = day_night.time_of_day
	var hours = int(t * 24.0)
	var minutes = int(fmod(t * 24.0 * 60.0, 60.0))
	
	var period = ""
	if t < 0.25 or t > 0.85:
		period = "🌙 " + tr("TIME_NIGHT")
	elif t < 0.35:
		period = "🌅 " + tr("TIME_DAWN")
	elif t < 0.65:
		period = "☀️ " + tr("TIME_DAY")
	elif t < 0.75:
		period = "🌇 " + tr("TIME_DUSK")
	else:
		period = "🌙 " + tr("TIME_NIGHT")
	
	time_label.text = period + "  " + str(hours).pad_zeros(2) + ":" + str(minutes).pad_zeros(2)

func _update_interaction():
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft:
		interaction_label.text = ""
		return
	
	var dist = player.global_position.distance_to(raft.global_position)
	
	if player.is_piloting:
		interaction_label.text = tr("INTERACT_DISMOUNT_RAFT")
		interaction_label.modulate = Color(1, 1, 0.8, 0.9)
	elif dist <= INTERACT_DISTANCE:
		interaction_label.text = tr("INTERACT_MOUNT_RAFT")
		interaction_label.modulate = Color(1, 1, 1, 0.85)
	else:
		interaction_label.text = ""

func _update_seed():
	var terrain = get_node_or_null("/root/Main/TerrainGenerator")
	if terrain and terrain.noise:
		seed_label.text = "Seed: " + str(terrain.noise.seed) + "  " + tr("SEED_REGENERATE")
