extends CanvasLayer
## Pirate-themed radial item wheel
## Hold Tab to open, move mouse to select, release to equip
## Warm parchment/wood colors, compass rose center, rope borders

signal item_selected(item_name: String)

var items: Array[Dictionary] = [
	{"name": "spyglass", "tr_key": "ITEM_SPYGLASS", "icon": "🔭", "color": Color(0.55, 0.75, 0.95)},
	{"name": "compass", "tr_key": "ITEM_COMPASS", "icon": "🧭", "color": Color(0.85, 0.65, 0.2)},
	{"name": "lantern", "tr_key": "ITEM_LANTERN", "icon": "🏮", "color": Color(0.95, 0.7, 0.2)},
	{"name": "map", "tr_key": "ITEM_MAP", "icon": "🗺️", "color": Color(0.6, 0.75, 0.4)},
	{"name": "bucket", "tr_key": "ITEM_BUCKET", "icon": "🪣", "color": Color(0.6, 0.6, 0.7)},
]

var is_open: bool = false
var hovered_index: int = -1
var current_item: String = ""

var wheel_draw: Control
var center: Vector2
var anim_progress: float = 0.0

# Pirate wheel geometry
const INNER_RADIUS = 55.0
const OUTER_RADIUS = 150.0
const GAP_ANGLE = 0.05
const ARC_SEGMENTS = 48

# Colors
const PARCHMENT = Color(0.76, 0.65, 0.48, 0.85)
const PARCHMENT_HOVER = Color(0.88, 0.78, 0.58, 0.92)
const WOOD_DARK = Color(0.35, 0.22, 0.1)
const WOOD_LIGHT = Color(0.55, 0.38, 0.18)
const GOLD = Color(0.85, 0.7, 0.25)
const ROPE = Color(0.6, 0.5, 0.3, 0.7)

var icon_labels: Array[Label] = []
var name_labels: Array[Label] = []
var selected_label: Label
var hint_label: Label
var current_item_label: Label

func _ready():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_ui()
	_hide_wheel()

func _create_ui():
	wheel_draw = Control.new()
	wheel_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	wheel_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_draw.connect("draw", _on_wheel_draw)
	add_child(wheel_draw)
	
	for i in range(items.size()):
		var icon = Label.new()
		icon.text = items[i].icon
		icon.add_theme_font_size_override("font_size", 34)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.size = Vector2(50, 50)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.name = "Icon_" + str(i)
		wheel_draw.add_child(icon)
		icon_labels.append(icon)
		
		var name_lbl = Label.new()
		name_lbl.text = tr(items[i].tr_key)
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", WOOD_DARK)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.size = Vector2(80, 16)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.name = "Name_" + str(i)
		wheel_draw.add_child(name_lbl)
		name_labels.append(name_lbl)
	
	# Selected item name (center)
	selected_label = Label.new()
	selected_label.add_theme_font_size_override("font_size", 16)
	selected_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	selected_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	selected_label.add_theme_constant_override("shadow_offset_x", 1)
	selected_label.add_theme_constant_override("shadow_offset_y", 1)
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.size = Vector2(120, 22)
	selected_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_label.name = "SelectedLabel"
	wheel_draw.add_child(selected_label)
	
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color(0.8, 0.7, 0.55, 0.6))
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.size = Vector2(140, 14)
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
	var scale_f = ease(anim_progress, 0.2)
	var inner_r = INNER_RADIUS * scale_f
	var outer_r = OUTER_RADIUS * scale_f
	
	# Background dim (darker, more atmospheric)
	wheel_draw.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.5 * anim_progress))
	
	# Draw each segment
	for i in range(num):
		var start_angle = - PI / 2.0 + i * sector + GAP_ANGLE / 2.0
		var end_angle = - PI / 2.0 + (i + 1) * sector - GAP_ANGLE / 2.0
		var is_hovered = (i == hovered_index)
		var is_equipped = (items[i].name == current_item)
		
		# Segment expansion on hover
		var seg_outer = outer_r + (15.0 if is_hovered else 0.0)
		var seg_inner = inner_r - (4.0 if is_hovered else 0.0)
		
		# Parchment fill
		var fill_color: Color
		if is_hovered:
			fill_color = PARCHMENT_HOVER
		elif is_equipped:
			fill_color = Color(PARCHMENT.r * 1.1, PARCHMENT.g * 1.1, PARCHMENT.b * 0.9, 0.7)
		else:
			fill_color = PARCHMENT
		
		_draw_arc_segment(center, seg_inner, seg_outer, start_angle, end_angle, fill_color)
		
		# Wood border (outer)
		var border_color = GOLD if is_hovered else WOOD_LIGHT
		var border_w = 2.5 if is_hovered else 1.5
		_draw_arc_line(center, seg_outer, start_angle, end_angle, border_color, border_w)
		_draw_arc_line(center, seg_inner, start_angle, end_angle, WOOD_DARK * 0.7, 1.0)
		
		# Radial edges (rope-like)
		var p1_in = center + Vector2(cos(start_angle), sin(start_angle)) * seg_inner
		var p1_out = center + Vector2(cos(start_angle), sin(start_angle)) * seg_outer
		var p2_in = center + Vector2(cos(end_angle), sin(end_angle)) * seg_inner
		var p2_out = center + Vector2(cos(end_angle), sin(end_angle)) * seg_outer
		wheel_draw.draw_line(p1_in, p1_out, ROPE, 1.5)
		wheel_draw.draw_line(p2_in, p2_out, ROPE, 1.5)
		
		# Hover glow (colored line on outer edge)
		if is_hovered:
			_draw_arc_line(center, seg_outer - 4, start_angle + 0.02, end_angle - 0.02,
				Color(items[i].color.r, items[i].color.g, items[i].color.b, 0.4), 3.0)
		
		# Position icon at center of segment
		var mid_a = (start_angle + end_angle) / 2.0
		var icon_dist = (seg_inner + seg_outer) / 2.0 - 5.0
		var icon_pos = center + Vector2(cos(mid_a), sin(mid_a)) * icon_dist
		icon_labels[i].position = icon_pos - icon_labels[i].size / 2.0
		icon_labels[i].modulate.a = anim_progress
		icon_labels[i].add_theme_font_size_override("font_size", 40 if is_hovered else 34)
		
		# Equipped indicator (small gold dot inside)
		if is_equipped and not is_hovered:
			var dot_p = center + Vector2(cos(mid_a), sin(mid_a)) * (seg_inner + 10.0)
			wheel_draw.draw_circle(dot_p, 4.0, GOLD)
			wheel_draw.draw_arc(dot_p, 4.0, 0, TAU, 12, WOOD_DARK, 1.0)
		
		# Position name label (outside arc)
		var name_dist = seg_outer + 14.0
		var name_pos = center + Vector2(cos(mid_a), sin(mid_a)) * name_dist
		name_labels[i].position = name_pos - name_labels[i].size / 2.0
		name_labels[i].modulate.a = anim_progress * (1.0 if is_hovered else 0.5)
		name_labels[i].add_theme_color_override("font_color", GOLD if is_hovered else WOOD_DARK)
	
	# Center: dark wood circle with compass rose
	wheel_draw.draw_circle(center, inner_r, Color(0.18, 0.12, 0.06, 0.9))
	# Outer ring of center
	wheel_draw.draw_arc(center, inner_r, 0, TAU, 64, GOLD * 0.6, 2.0)
	# Inner decorative ring
	wheel_draw.draw_arc(center, inner_r * 0.7, 0, TAU, 32, WOOD_LIGHT * 0.5, 1.0)
	
	# Compass rose (simple 4-point star)
	var rose_r = inner_r * 0.45
	var rose_color = GOLD * 0.8
	rose_color.a = 0.6
	# N/S/E/W points
	for j in range(4):
		var a = - PI / 2.0 + j * PI / 2.0
		var tip = center + Vector2(cos(a), sin(a)) * rose_r
		var left = center + Vector2(cos(a - 0.4), sin(a - 0.4)) * (rose_r * 0.3)
		var right = center + Vector2(cos(a + 0.4), sin(a + 0.4)) * (rose_r * 0.3)
		wheel_draw.draw_polygon(PackedVector2Array([tip, left, center, right]),
			PackedColorArray([rose_color]))
	# Smaller intercardinal points
	var rose_r2 = rose_r * 0.6
	var rose_c2 = WOOD_LIGHT * 0.5
	rose_c2.a = 0.4
	for j in range(4):
		var a = - PI / 4.0 + j * PI / 2.0
		var tip = center + Vector2(cos(a), sin(a)) * rose_r2
		var left = center + Vector2(cos(a - 0.3), sin(a - 0.3)) * (rose_r2 * 0.25)
		var right = center + Vector2(cos(a + 0.3), sin(a + 0.3)) * (rose_r2 * 0.25)
		wheel_draw.draw_polygon(PackedVector2Array([tip, left, center, right]),
			PackedColorArray([rose_c2]))
	
	# Center dot
	wheel_draw.draw_circle(center, 4, GOLD)
	
	# Selected label
	if hovered_index >= 0:
		selected_label.text = tr(items[hovered_index].tr_key)
		selected_label.position = center - selected_label.size / 2.0 + Vector2(0, -6)
		selected_label.modulate.a = anim_progress
		hint_label.text = tr("WHEEL_RELEASE_TO_EQUIP")
		hint_label.position = center - hint_label.size / 2.0 + Vector2(0, 10)
		hint_label.modulate.a = anim_progress
	else:
		selected_label.text = ""
		hint_label.text = ""

func _draw_arc_segment(c: Vector2, r_in: float, r_out: float, a_start: float, a_end: float, color: Color):
	var points: PackedVector2Array = []
	var step = (a_end - a_start) / ARC_SEGMENTS
	for j in range(ARC_SEGMENTS + 1):
		var a = a_start + j * step
		points.append(c + Vector2(cos(a), sin(a)) * r_out)
	for j in range(ARC_SEGMENTS, -1, -1):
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
		lbl.modulate.a = 0
	for lbl in name_labels:
		lbl.modulate.a = 0
	selected_label.text = ""
	hint_label.text = ""

func _process(delta):
	if is_open:
		if anim_progress < 1.0:
			anim_progress = min(anim_progress + delta * 7.0, 1.0)
		wheel_draw.queue_redraw()
	
	if current_item != "":
		for item in items:
			if item.name == current_item:
				current_item_label.text = item.icon + " " + tr(item.tr_key)
				break
	else:
		current_item_label.text = ""
