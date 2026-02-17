extends CanvasLayer
## Pirate-themed radial item wheel
## Hold Tab to open, move mouse to select, release to equip
## Warm parchment/wood colors, compass rose center, rope borders

signal item_selected(item_name: String)

var items: Array[Dictionary] = [
	{"name": "spyglass", "tr_key": "ITEM_SPYGLASS", "texture": null, "color": Color(0.55, 0.75, 0.95)},
	{"name": "compass", "tr_key": "ITEM_COMPASS", "texture": null, "color": Color(0.85, 0.65, 0.2)},
	{"name": "lantern", "tr_key": "ITEM_LANTERN", "texture": null, "color": Color(0.95, 0.7, 0.2)},
	{"name": "map", "tr_key": "ITEM_MAP", "texture": null, "color": Color(0.6, 0.75, 0.4)},
	{"name": "bucket", "tr_key": "ITEM_BUCKET", "texture": null, "color": Color(0.6, 0.6, 0.7)},
]

var is_open: bool = false
var hovered_index: int = -1
var current_item: String = ""

var wheel_draw: Control
var center: Vector2
var anim_progress: float = 0.0

# Modern AAA Minimalist geometry (Massive)
const INNER_RADIUS = 130.0
const OUTER_RADIUS = 320.0
const GAP_ANGLE = 0.1
const ARC_SEGMENTS = 64

# Premium Colors
const BG_DARK = Color(0.02, 0.05, 0.1, 0.6)
const ACCENT_GOLD = Color(0.95, 0.8, 0.4)
const ACCENT_GOLD_LOW = Color(0.95, 0.8, 0.4, 0.3)
const TEXT_WHITE = Color(0.95, 0.95, 0.95)
const TEXT_DIM = Color(0.95, 0.95, 0.95, 0.5)

var icon_labels: Array[TextureRect] = []
var name_labels: Array[Label] = []
var selected_label: Label
var hint_label: Label
var current_item_label: Label
var hover_transition: float = 0.0 # Smooth transition for hovered slice
var last_hovered: int = -1

func _ready():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Load textures with low-level methods for maximum reliability
	var paths = [
		"res://assets/icons/spyglass.png",
		"res://assets/icons/compass.png",
		"res://assets/icons/lantern.png",
		"res://assets/icons/map.png",
		"res://assets/icons/bucket.png"
	]
	for i in range(paths.size()):
		var path = paths[i]
		if FileAccess.file_exists(path):
			var img = Image.load_from_file(path)
			if img:
				var tex = ImageTexture.create_from_image(img)
				items[i].texture = tex
				print("ItemWheel: Robustly loaded icon for ", items[i].name)
		else:
			push_error("ItemWheel: Icon file missing: " + path)
	
	_create_ui()
	_hide_wheel()

func _create_ui():
	wheel_draw = Control.new()
	wheel_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	wheel_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_draw.connect("draw", _on_wheel_draw)
	add_child(wheel_draw)
	
	for i in range(items.size()):
		var icon = TextureRect.new()
		icon.texture = items[i].texture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(120, 120)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.pivot_offset = Vector2(60, 60)
		icon.name = "Icon_" + str(i)
		wheel_draw.add_child(icon)
		icon_labels.append(icon)
		
		# Remove name labels or hide them (minimalist)
		var name_lbl = Label.new()
		name_lbl.visible = false
		wheel_draw.add_child(name_lbl)
		name_labels.append(name_lbl)
	
	# Selected item name (center)
	selected_label = Label.new()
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
		var mid_angle = - PI / 2.0 + i * sector + sector / 2.0
		var is_hovered = (i == hovered_index)
		var is_equipped = (items[i].name == current_item)
		
		# Individual segment angles
		var start_angle = - PI / 2.0 + i * sector + GAP_ANGLE / 2.0
		var end_angle = - PI / 2.0 + (i + 1) * sector - GAP_ANGLE / 2.0
		
		# Animate hovered scale
		var h_anim = 1.1 if is_hovered else 1.0
		var seg_outer = outer_r * h_anim
		var seg_inner = inner_r
		
		# Accent Highlights
		if is_hovered:
			# Slice fill with subtle glow
			_draw_arc_segment(center, seg_inner, seg_outer, start_angle, end_angle, Color(ACCENT_GOLD.r, ACCENT_GOLD.g, ACCENT_GOLD.b, 0.2))
			_draw_arc_line(center, seg_outer, start_angle, end_angle, ACCENT_GOLD, 3.0)
		elif is_equipped:
			_draw_arc_line(center, seg_inner + 4, start_angle, end_angle, ACCENT_GOLD_LOW, 2.0)
		
		# Radial separaters (very thin)
		var p1_in = center + Vector2(cos(start_angle - GAP_ANGLE / 2), sin(start_angle - GAP_ANGLE / 2)) * inner_r
		var p1_out = center + Vector2(cos(start_angle - GAP_ANGLE / 2), sin(start_angle - GAP_ANGLE / 2)) * outer_r
		wheel_draw.draw_line(p1_in, p1_out, Color(1, 1, 1, 0.05), 1.0)
		
		# Icon position
		var icon_dist = (seg_inner + seg_outer) / 2.0
		var icon_pos = center + Vector2(cos(mid_angle), sin(mid_angle)) * icon_dist
		var icon = icon_labels[i]
		icon.position = icon_pos - icon.size / 2.0
		# Always ensure icon is visible during animation
		icon.modulate = Color(1, 1, 1, anim_progress * (1.0 if is_hovered else 0.8))
		icon.scale = Vector2.ONE * (1.15 if is_hovered else 0.85)
		icon.visible = true
		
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
		hovered_index = int(angle / sect) % num
	wheel_draw.queue_redraw()

func _select_and_close():
	if not is_open: return
	if hovered_index >= 0:
		var selected = items[hovered_index].name
		current_item = "" if current_item == selected else selected
		item_selected.emit(current_item)
	_hide_wheel()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _hide_wheel():
	is_open = false
	wheel_draw.visible = false
	hovered_index = -1
	for lbl in icon_labels:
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
