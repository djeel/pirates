extends CanvasLayer
## HUD — Compass, coordinates, time, interaction indicator

@onready var player: CharacterBody3D = null
@onready var day_night: Node3D = null

# Labels
var coord_label: Label
var compass_label: Label
var time_label: Label
var interaction_label: Label
var seed_label: Label

const INTERACT_DISTANCE = 6.0

func _ready():
	# Wait one frame for scene to be ready
	await get_tree().process_frame
	
	player = get_node_or_null("/root/Main/Player")
	day_night = get_node_or_null("/root/Main/DayNightCycle")
	
	_create_ui()

func _create_ui():
	# Container for top-left info
	var top_left = VBoxContainer.new()
	top_left.position = Vector2(20, 20)
	top_left.add_theme_constant_override("separation", 4)
	add_child(top_left)
	
	# Compass
	compass_label = _make_label("N")
	compass_label.add_theme_font_size_override("font_size", 28)
	top_left.add_child(compass_label)
	
	# Coordinates
	coord_label = _make_label("0, 0")
	coord_label.add_theme_font_size_override("font_size", 16)
	top_left.add_child(coord_label)
	
	# Time of day
	time_label = _make_label("")
	time_label.add_theme_font_size_override("font_size", 16)
	top_left.add_child(time_label)
	
	# Seed display (top-right)
	seed_label = _make_label("")
	seed_label.add_theme_font_size_override("font_size", 14)
	seed_label.modulate = Color(1, 1, 1, 0.4)
	seed_label.anchors_preset = Control.PRESET_TOP_RIGHT
	seed_label.position = Vector2(-200, 20)
	seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(seed_label)
	
	# Interaction indicator (bottom center)
	interaction_label = _make_label("")
	interaction_label.add_theme_font_size_override("font_size", 20)
	interaction_label.anchors_preset = Control.PRESET_CENTER_BOTTOM
	interaction_label.position = Vector2(-150, -80)
	interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_label.custom_minimum_size = Vector2(300, 30)
	add_child(interaction_label)

func _make_label(text: String) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label

func _process(_delta):
	if not player:
		player = get_node_or_null("/root/Main/Player")
		if not player: return
	
	_update_compass()
	_update_coords()
	_update_time()
	_update_interaction()
	_update_seed()

func _update_compass():
	# Player rotation in degrees (Y axis)
	var angle_deg = fmod(rad_to_deg(-player.rotation.y) + 360.0, 360.0)
	
	var direction = ""
	if angle_deg >= 337.5 or angle_deg < 22.5:
		direction = "N"
	elif angle_deg < 67.5:
		direction = "NE"
	elif angle_deg < 112.5:
		direction = "E"
	elif angle_deg < 157.5:
		direction = "SE"
	elif angle_deg < 202.5:
		direction = "S"
	elif angle_deg < 247.5:
		direction = "SO"
	elif angle_deg < 292.5:
		direction = "O"
	else:
		direction = "NO"
	
	compass_label.text = "🧭 " + direction + "  " + str(int(angle_deg)) + "°"

func _update_coords():
	var pos = player.global_position
	coord_label.text = "📍 " + str(int(pos.x)) + ", " + str(int(pos.z))

func _update_time():
	if not day_night:
		day_night = get_node_or_null("/root/Main/DayNightCycle")
		if not day_night: return
	
	var t = day_night.time_of_day
	var hours = int(t * 24.0)
	var minutes = int(fmod(t * 24.0 * 60.0, 60.0))
	
	var period = ""
	if t < 0.25 or t > 0.85:
		period = "🌙 Nuit"
	elif t < 0.35:
		period = "🌅 Aube"
	elif t < 0.65:
		period = "☀️ Jour"
	elif t < 0.75:
		period = "🌇 Crépuscule"
	else:
		period = "🌙 Nuit"
	
	time_label.text = period + "  " + str(hours).pad_zeros(2) + ":" + str(minutes).pad_zeros(2)

func _update_interaction():
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft:
		interaction_label.text = ""
		return
	
	var dist = player.global_position.distance_to(raft.global_position)
	
	if player.is_piloting:
		interaction_label.text = "[E] Descendre du radeau"
		interaction_label.modulate = Color(1, 1, 0.7, 0.9)
	elif dist <= INTERACT_DISTANCE:
		interaction_label.text = "[E] Monter sur le radeau"
		interaction_label.modulate = Color(1, 1, 1, 0.9)
	else:
		interaction_label.text = ""

func _update_seed():
	var terrain = get_node_or_null("/root/Main/TerrainGenerator")
	if terrain and terrain.noise:
		seed_label.text = "Seed: " + str(terrain.noise.seed) + "  [N] Régénérer"
