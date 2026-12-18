extends CanvasLayer
## Pirate-themed radial item wheel
## Hold Tab to open, move mouse to select, release to equip
## Warm parchment/wood colors, compass rose center, rope borders

signal item_selected(item_name: String)

var items: Array[Dictionary] = [
	{"name": "spyglass", "tr_key": "ITEM_SPYGLASS", "emoji": "🔭", "color": Color(0.55, 0.75, 0.95)},
	{"name": "compass", "tr_key": "ITEM_COMPASS", "emoji": "🧭", "color": Color(0.85, 0.65, 0.2)},
	{"name": "lantern", "tr_key": "ITEM_LANTERN", "emoji": "🏮", "color": Color(0.95, 0.7, 0.2)},
	{"name": "map", "tr_key": "ITEM_MAP", "emoji": "🗺️", "color": Color(0.6, 0.75, 0.4)},
	{"name": "bucket", "tr_key": "ITEM_BUCKET", "emoji": "🪣", "color": Color(0.6, 0.6, 0.7)},
	{"name": "fruit", "tr_key": "ITEM_BANANA", "emoji": "🍌", "color": Color(1.0, 0.9, 0.2)},
]

var is_open: bool = false
var hovered_index: int = -1
var current_item: String = ""

func _get_modern_font(_size: int) -> Font:
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Sans-Serif", "Inter", "Roboto", "Segoe UI"])
	font.generate_mipmaps = true
	return font

var wheel_draw: Control
var center: Vector2
var anim_progress: float = 0.0

# Modern AAA Minimalist geometry (Massive)
const INNER_RADIUS = 100.0
const OUTER_RADIUS = 250.0
const GAP_ANGLE = 0.1
const ARC_SEGMENTS = 64

# Premium Colors
const BG_DARK = Color(0.02, 0.05, 0.1, 0.6)
const ACCENT_GOLD = Color(0.95, 0.8, 0.4)
const ACCENT_GOLD_LOW = Color(0.95, 0.8, 0.4, 0.3)
const TEXT_WHITE = Color(0.95, 0.95, 0.95)
const TEXT_DIM = Color(0.95, 0.95, 0.95, 0.5)

var icon_labels: Array[Control] = []
var name_labels: Array[Label] = []
var selected_label: Label
var hint_label: Label
var current_item_label: Label
var hover_transition: float = 0.0 # Smooth transition for hovered slice
var last_hovered: int = -1

func _ready():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Asset-free mode: using emojis until icons are fixed
	_setup_background_blur()
	_create_ui()
	_hide_wheel()

func _setup_background_blur():
	var blur = ColorRect.new()
	blur.name = "BackgroundBlur"
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.color = Color(0, 0, 0, 0.3)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blur)
	move_child(blur, 0)
	blur.visible = false

func _create_ui():
	wheel_draw = Control.new()
	wheel_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	wheel_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_draw.connect("draw", _on_wheel_draw)
	add_child(wheel_draw)
	
	for i in range(items.size()):
		var icon = Label.new()
		icon.text = items[i].emoji
		icon.add_theme_font_size_override("font_size", 50)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.size = Vector2(100, 100)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.pivot_offset = Vector2(50, 50)
		icon.name = "Icon_" + str(i)
		wheel_draw.add_child(icon)
		icon_labels.append(icon)
		
		# Noms en français sous les icônes : les emoji ne rendent pas
		# partout (web, Linux sans police emoji), le nom reste lisible.
		var name_lbl = Label.new()
		var fr_names = {"spyglass": "Longue-vue", "compass": "Boussole",
			"lantern": "Lanterne", "map": "Carte", "bucket": "Seau",
			"fruit": "Banane"}
		name_lbl.text = fr_names.get(items[i].name, items[i].name)
		name_lbl.add_theme_font_size_override("font_size", 17)
		name_lbl.add_theme_color_override("font_color", TEXT_WHITE)
		name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		name_lbl.add_theme_constant_override("shadow_offset_x", 1)
		name_lbl.add_theme_constant_override("shadow_offset_y", 1)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.size = Vector2(140, 24)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wheel_draw.add_child(name_lbl)
		name_labels.append(name_lbl)
	
	# Selected item name (center)
	selected_label = Label.new()
	selected_label.add_theme_font_override("font", _get_modern_font(20))
	selected_label.add_theme_font_size_override("font_size", 20)
	selected_label.add_theme_color_override("font_color", ACCENT_GOLD)
	selected_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	selected_label.add_theme_constant_override("shadow_offset_x", 1)
	selected_label.add_theme_constant_override("shadow_offset_y", 1)
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.size = Vector2(250, 30)
	selected_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_label.name = "SelectedLabel"
	wheel_draw.add_child(selected_label)
	
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", TEXT_DIM)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.size = Vector2(250, 20)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.name = "HintLabel"
	wheel_draw.add_child(hint_label)
	
	# Current equipped (always visible, bottom-right)
	current_item_label = Label.new()
	current_item_label.add_theme_font_size_override("font_size", 18)
	current_item_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	current_item_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	current_item_label.add_theme_constant_override("shadow_offset_x", 1)
	current_item_label.add_theme_constant_override("shadow_offset_y", 1)
	current_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	current_item_label.anchors_preset = Control.PRESET_BOTTOM_RIGHT
	current_item_label.position = Vector2(-250, -45)
	current_item_label.size = Vector2(230, 25)
	current_item_label.name = "CurrentItemLabel"
	add_child(current_item_label)

# --- Drawing ---

func _on_wheel_draw():
	if not is_open: return
	
	var vp = get_viewport().get_visible_rect().size
	center = vp / 2.0
	var num = items.size()
	var sector = TAU / num
	var scale_f = ease(anim_progress, 0.25)
	var inner_r = INNER_RADIUS * scale_f
	var outer_r = OUTER_RADIUS * scale_f
	
	# Removed Background dimming as per user request
	
	# Draw background ring (even more subtle)
	_draw_arc_segment(center, inner_r, outer_r, -PI, PI, Color(0, 0, 0, 0.2), 128)
	
	# Draw each segment
	for i in range(num):
		var is_hovered = (i == hovered_index)
		var is_equipped = (items[i].name == current_item)
		# AAA Motion: Shutter/Iris rotation
		var iris_rot = (1.0 - anim_progress) * PI * 0.5
		var mid_angle = - PI / 2.0 + i * sector + sector / 2.0 + iris_rot
		
		# Individual segment angles
		var start_angle = - PI / 2.0 + i * sector + GAP_ANGLE / 2.0 + iris_rot
		var end_angle = - PI / 2.0 + (i + 1) * sector - GAP_ANGLE / 2.0 + iris_rot
		
		# Availability check for Banana
		var is_available = true
		var player = get_tree().get_first_node_in_group("player")
		if items[i].name == "fruit" and player and player.fruit_count <= 0:
			is_available = false
		
		# Shutter scale (slices fly in from center)
		var seg_inner = lerp(0.0, inner_r, anim_progress)
		var seg_outer = lerp(0.0, outer_r * (1.1 if is_hovered else 1.0), anim_progress)
		
		# Accent Highlights
		if is_hovered and is_available:
			_draw_arc_segment(center, seg_inner, seg_outer, start_angle, end_angle, Color(0.2, 0.9, 0.9, 0.15))
			_draw_arc_line(center, seg_outer, start_angle, end_angle, Color(0.2, 0.9, 0.9, 0.8), 2.0)
		elif not is_available:
			_draw_arc_segment(center, seg_inner, seg_outer, start_angle, end_angle, Color(1, 1, 1, 0.02))
		
		# Icon position
		var icon_dist = (seg_inner + seg_outer) / 2.0
		var icon_pos = center + Vector2(cos(mid_angle), sin(mid_angle)) * icon_dist
		var icon = icon_labels[i]
		icon.position = icon_pos - icon.size / 2.0
		icon.modulate.a = anim_progress * (1.0 if is_available else 0.3)
		icon.scale = Vector2.ONE * (anim_progress * (1.2 if is_hovered else 0.9))
		icon.visible = anim_progress > 0.1
		var name_lbl = name_labels[i]
		name_lbl.position = icon_pos + Vector2(-70, 34)
		name_lbl.modulate.a = anim_progress * (1.0 if is_available else 0.3)
		name_lbl.visible = anim_progress > 0.1
		
		# No dot indicator, we use the icon scale and inner ring line
		if is_equipped:
			_draw_arc_line(center, seg_inner - 2, start_angle, end_angle, ACCENT_GOLD, 1.5)
			
	# Center elements
	wheel_draw.draw_circle(center, inner_r * 0.95, Color(0, 0, 0, 0.15))
	wheel_draw.draw_arc(center, inner_r * 0.98, 0, TAU, 64, ACCENT_GOLD_LOW, 0.5)
	
	# Minimalist Compass Rose (even thinner)
	var rose_r = inner_r * 0.3
	for j in range(4):
		var a = - PI / 2.0 + j * PI / 2.0
		var p1 = center + Vector2(cos(a), sin(a)) * rose_r
		var p2 = center + Vector2(cos(a + PI), sin(a + PI)) * rose_r
		wheel_draw.draw_line(p1, p2, ACCENT_GOLD_LOW, 0.5)
	wheel_draw.draw_circle(center, 1.5, ACCENT_GOLD)

	# No text as per user request
	selected_label.text = ""
	hint_label.text = ""

func _draw_arc_segment(c: Vector2, r_in: float, r_out: float, a_start: float, a_end: float, color: Color, quality: int = ARC_SEGMENTS):
	var points: PackedVector2Array = []
	var step = (a_end - a_start) / quality
	for j in range(quality + 1):
		var a = a_start + j * step
		points.append(c + Vector2(cos(a), sin(a)) * r_out)
	for j in range(quality, -1, -1):
		var a = a_start + j * step
		points.append(c + Vector2(cos(a), sin(a)) * r_in)
	if points.size() >= 3:
		wheel_draw.draw_polygon(points, PackedColorArray([color]))

func _draw_arc_line(c: Vector2, r: float, a_start: float, a_end: float, color: Color, width: float):
	var step = (a_end - a_start) / ARC_SEGMENTS
	for j in range(ARC_SEGMENTS):
		var a1 = a_start + j * step
		var a2 = a_start + (j + 1) * step
		wheel_draw.draw_line(c + Vector2(cos(a1), sin(a1)) * r, c + Vector2(cos(a2), sin(a2)) * r, color, width)

# --- Input ---

func _input(event):
	if event.is_action_pressed("item_wheel"):
		if _is_menu_open(): return
		_show_wheel()
	elif event.is_action_released("item_wheel"):
		_select_and_close()
	if is_open and event is InputEventMouseMotion:
		_update_hover()

func _show_wheel():
	if is_open: return
	is_open = true
	anim_progress = 0.0
	wheel_draw.visible = true
	_play_ui_sound(true)
	var blur = get_node_or_null("BackgroundBlur")
	if blur: blur.visible = true
	
	for icon in icon_labels:
		icon.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var viewport_size = get_viewport().get_visible_rect().size
	center = viewport_size / 2.0
	Input.warp_mouse(center)

func _update_hover():
	var mouse_pos = get_viewport().get_mouse_position()
	var delta_vec = mouse_pos - center
	var dist = delta_vec.length()
	hovered_index = -1
	if dist > 35.0:
		var angle = fmod(delta_vec.angle() + TAU + PI / 2.0, TAU)
		var num = items.size()
		var sect = TAU / num
		var new_index = int(angle / sect) % num
		
		if new_index != hovered_index:
			hovered_index = new_index
			_play_ui_sound(false)
	wheel_draw.queue_redraw()

func _select_and_close():
	if not is_open: return
	if hovered_index >= 0:
		var itm = items[hovered_index]
		var player = get_tree().get_first_node_in_group("player")
		
		# Forbid selecting empty bananas
		var can_select = true
		if itm.name == "fruit" and player and player.fruit_count <= 0:
			can_select = false
			
		if can_select:
			var selected = itm.name
			current_item = "" if current_item == selected else selected
			item_selected.emit(current_item)
			_play_ui_sound(true)
		else:
			print("ItemWheel: Banana slot is empty!")
	
	_hide_wheel()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _hide_wheel():
	is_open = false
	wheel_draw.visible = false
	var blur = get_node_or_null("BackgroundBlur")
	if blur: blur.visible = false
	hovered_index = -1
	for lbl in icon_labels:
		lbl.visible = false
	for lbl in name_labels:
		lbl.visible = false
	selected_label.text = ""
	hint_label.text = ""

func _process(delta):
	if is_open:
		if anim_progress < 1.0:
			anim_progress = min(anim_progress + delta * 7.0, 1.0)
		wheel_draw.queue_redraw()
	
	# No text as per user request
	current_item_label.text = ""

func _set_current_item(val):
	current_item = val
	if current_item_label:
		current_item_label.text = "" # No text as per user request

func _is_menu_open() -> bool:
	# Adaptation solo CTF : pas de roue hors partie.
	var ctf = get_tree().current_scene
	if ctf and "game_state" in ctf and ctf.game_state != "playing":
		return true
	var nm = get_node_or_null("/root/Main/NetworkManager")
	if nm:
		var mm = nm.get_node_or_null("CanvasLayer/MainMenu")
		if mm and mm.visible: return true
		var pm = nm.get_node_or_null("CanvasLayer/PauseMenu")
		if pm and pm.visible: return true
	return false

func _play_ui_sound(click: bool):
	var s = get_node_or_null("/root/UISoundManager")
	if s:
		if click: s.play_open()
		else: s.play_switch()
