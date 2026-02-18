extends CanvasLayer
## HUD — Minimal display: coords, time, interaction prompts

@onready var player: CharacterBody3D = null
@onready var day_night: Node3D = null

# Info
var coord_label: Label
var time_label: Label
var interaction_label: Label
var seed_label: Label

var health_bar: ProgressBar
var ammo_label: Label
var hitmarker: Control
var reload_bar: ProgressBar

const INTERACT_DISTANCE = 6.0

func _ready():
	layer = 128
	await get_tree().process_frame
	player = get_node_or_null("/root/Main/Player")
	print("HUD: Player found? ", player != null)
	if player:
		if not player.health_changed.is_connected(_on_player_health_changed):
			player.health_changed.connect(_on_player_health_changed)
		if player.has_signal("hit_registered") and not player.hit_registered.is_connected(_on_hit_registered):
			player.hit_registered.connect(_on_hit_registered)
	day_night = get_node_or_null("/root/Main/DayNightCycle")
	_create_ui()
	visible = true

func _create_ui():
	_create_bottom_info()
	_create_seed_display()
	_create_health_and_ammo()

# --- Bottom info (subtle, minimal) ---

func _create_bottom_info():
	# Coordinates (bottom-left, very subtle)
	coord_label = Label.new()
	coord_label.add_theme_font_size_override("font_size", 10)
	coord_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	coord_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	coord_label.add_theme_constant_override("shadow_offset_x", 1)
	coord_label.add_theme_constant_override("shadow_offset_y", 1)
	coord_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	coord_label.position.y -= 28 # Offset from bottom
	add_child(coord_label)
	
	# Time (bottom-left, below coords)
	time_label = Label.new()
	time_label.add_theme_font_size_override("font_size", 10)
	time_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	time_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	time_label.add_theme_constant_override("shadow_offset_x", 1)
	time_label.add_theme_constant_override("shadow_offset_y", 1)
	time_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	time_label.position.y -= 15 # Offset from bottom
	add_child(time_label)
	
	# Interaction prompt (bottom center, clean)
	interaction_label = Label.new()
	interaction_label.add_theme_font_size_override("font_size", 14)
	interaction_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	interaction_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	interaction_label.add_theme_constant_override("shadow_offset_x", 1)
	interaction_label.add_theme_constant_override("shadow_offset_y", 1)
	interaction_label.anchors_preset = Control.PRESET_CENTER_BOTTOM
	interaction_label.position = Vector2(-120, -52)
	interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_label.custom_minimum_size = Vector2(240, 24)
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

func _create_health_and_ammo():
	# Health Bar (Bottom Left)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(300, 24)
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 60)
	health_bar.size = Vector2(300, 24)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.9, 0.1, 0.1, 1.0) # Solid Red
	sb.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("fill", sb)
	
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.1, 0.1, 0.8) # Dark background
	bg.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("background", bg)
	
	health_bar.visible = true
	add_child(health_bar)
	
	var h_label = Label.new()
	h_label.text = "HEALTH"
	h_label.add_theme_font_size_override("font_size", 12)
	h_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 60)
	h_label.position.y -= 25
	add_child(h_label)
	ammo_label = Label.new()
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 40)
	ammo_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 24)
	ammo_label.add_theme_color_override("font_color", Color(1, 0.9, 0.6, 1.0))
	add_child(ammo_label)
	
	# Hitmarker (Center)
	hitmarker = Control.new()
	hitmarker.anchors_preset = Control.PRESET_CENTER
	hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitmarker.modulate.a = 0.0
	var h_script = GDScript.new()
	h_script.source_code = """
extends Control
func _draw():
	var color = Color(1.0, 1.0, 1.0, 1.0)
	var thickness = 2.0
	var size = 10.0
	draw_line(Vector2(-size, -size), Vector2(size, size), color, thickness)
	draw_line(Vector2(-size, size), Vector2(size, -size), color, thickness)
"""
	hitmarker.set_script(h_script)
	add_child(hitmarker)
	
	# Reload Progress Bar (Center)
	reload_bar = ProgressBar.new()
	reload_bar.custom_minimum_size = Vector2(200, 16)
	reload_bar.anchors_preset = Control.PRESET_CENTER
	reload_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	reload_bar.position.y += 80
	reload_bar.show_percentage = false
	reload_bar.visible = false
	
	var rsb = StyleBoxFlat.new()
	rsb.bg_color = Color(1, 0.8, 0, 1) # Gold reload
	rsb.set_corner_radius_all(2)
	reload_bar.add_theme_stylebox_override("fill", rsb)
	add_child(reload_bar)
	
	var r_label = Label.new()
	r_label.text = "RELOADING..."
	r_label.name = "ReloadLabel"
	r_label.add_theme_font_size_override("font_size", 14)
	r_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	r_label.position.y += 100
	r_label.visible = false
	add_child(r_label)

func _update_reload_progress():
	var w = null
	if player:
		var slot_name = player.weapon_slots[player.active_slot]
		w = player.weapon_instances.get(slot_name)
	
	if w and w.is_reloading:
		if not reload_bar.visible: print("HUD: Showing reload bar for ", w.weapon_name)
		reload_bar.visible = true
		get_node("ReloadLabel").visible = true
		reload_bar.value = w.get_reload_progress() * 100.0
	else:
		if reload_bar.visible: print("HUD: Hiding reload bar")
		reload_bar.visible = false
		get_node("ReloadLabel").visible = false

func _process(delta):
	if not player:
		player = get_node_or_null("/root/Main/Player")
		if not player: return
	
	_update_coords()
	_update_time()
	_update_interaction()
	_update_seed()
	_update_health_and_ammo(delta)
	_update_reload_progress()

func _update_health_and_ammo(_delta):
	if not player: return
	
	# Update values
	health_bar.value = player.health
	
	var w_name = player.weapon_slots[player.active_slot]
	var w_instance = player.weapon_instances.get(w_name)
	
	if w_instance:
		ammo_label.text = str(w_instance.current_ammo) + " / ∞"
		ammo_label.visible = true
	else:
		ammo_label.visible = false
	
	# Always visible
	visible = true
	health_bar.visible = true

func _on_player_health_changed(new_health: float):
	if health_bar:
		health_bar.value = new_health

func _on_hit_registered():
	hitmarker.modulate.a = 1.0
	var tween = create_tween()
	tween.tween_property(hitmarker, "modulate:a", 0.0, 0.25).set_delay(0.05)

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
