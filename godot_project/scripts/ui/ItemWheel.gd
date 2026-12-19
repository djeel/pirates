extends CanvasLayer
## Roue d'objets d'origine : Tab maintenu, souris pour choisir,
## relacher pour equiper. Au tactile : bouton OBJETS, toucher un
## secteur pour equiper. Tokens du design system, contraste renforce,
## rayon responsive selon la plus petite dimension de l'ecran.

const DS := preload("res://scripts/ui/design.gd")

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

const INNER_RADIUS = 100.0
const OUTER_RADIUS = 250.0
const GAP_ANGLE = 0.035
const ARC_SEGMENTS = 64
const FR_NAMES := {"spyglass": "Longue-vue", "compass": "Boussole",
	"lantern": "Lanterne", "map": "Carte", "bucket": "Seau",
	"fruit": "Banane"}

var icon_labels: Array[Control] = []
var name_labels: Array[Label] = []
var selected_label: Label
var hint_label: Label
var current_item_label: Label
var hover_transition: float = 0.0 # Smooth transition for hovered slice
var last_hovered: int = -1
var touch_open: bool = false
var hover_sound_count: int = 0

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
	blur.color = DS.DIM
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
		name_lbl.text = FR_NAMES.get(items[i].name, items[i].name)
		name_lbl.add_theme_font_size_override("font_size", 18)
		name_lbl.add_theme_color_override("font_color", DS.CREAM)
		DS.shadowed(name_lbl)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.size = Vector2(140, 24)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wheel_draw.add_child(name_lbl)
		name_labels.append(name_lbl)
	
	# Selected item name (center)
	selected_label = Label.new()
	selected_label.add_theme_font_override("font", _get_modern_font(20))
	selected_label.add_theme_font_size_override("font_size", 20)
	selected_label.add_theme_color_override("font_color", DS.SAND)
	DS.shadowed(selected_label)
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.size = Vector2(250, 30)
	selected_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_label.name = "SelectedLabel"
	wheel_draw.add_child(selected_label)
	
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 14)
	hint_label.add_theme_color_override("font_color", DS.MUTED)
	DS.shadowed(hint_label)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.size = Vector2(250, 20)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.name = "HintLabel"
	wheel_draw.add_child(hint_label)
	
	# Current equipped (always visible, bottom-right)
	current_item_label = Label.new()
	current_item_label.add_theme_font_size_override("font_size", 18)
	current_item_label.add_theme_color_override("font_color", DS.MUTED)
	DS.shadowed(current_item_label)
	current_item_label.visible = false
	current_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	current_item_label.anchors_preset = Control.PRESET_BOTTOM_RIGHT
	current_item_label.position = Vector2(-250, -45)
	current_item_label.size = Vector2(230, 25)
	current_item_label.name = "CurrentItemLabel"
	add_child(current_item_label)

# --- Drawing ---

func wheel_radii(vp: Vector2) -> Vector2:
	# Responsive : jamais plus grand que l'ecran, jamais illisible.
	var outer := clampf(minf(vp.x, vp.y) * 0.36, 138.0, OUTER_RADIUS)
	return Vector2(outer * 0.44, outer)

func _on_wheel_draw():
	if not is_open: return
	var vp = get_viewport().get_visible_rect().size
	center = vp / 2.0
	var num = items.size()
	var sector = TAU / num
	var radii := wheel_radii(vp)
	var scale_f = ease(anim_progress, 0.25)
	var inner_r = radii.x * scale_f
	var outer_r = radii.y * scale_f
	var font_scale := clampf(radii.y / OUTER_RADIUS, 0.72, 1.0)
	# Anneau teck opaque : contraste garanti sur ciel clair.
	_draw_arc_segment(center, inner_r, outer_r, -PI, PI,
		Color(DS.INK, 0.88), 128)
	_draw_arc_line(center, outer_r, -PI, PI, DS.LINE_STRONG, 1.5)
	_draw_arc_line(center, inner_r, -PI, PI, DS.LINE, 1.0)
	for i in range(num):
		var is_hovered = (i == hovered_index)
		var is_equipped = (items[i].name == current_item)
		var iris_rot = (1.0 - anim_progress) * PI * 0.5
		var mid_angle = - PI / 2.0 + i * sector + sector / 2.0 + iris_rot
		var start_angle = - PI / 2.0 + i * sector + GAP_ANGLE / 2.0 + iris_rot
		var end_angle = - PI / 2.0 + (i + 1) * sector - GAP_ANGLE / 2.0 + iris_rot
		var is_available = true
		var player = get_tree().get_first_node_in_group("player")
		if items[i].name == "fruit" and player and player.fruit_count <= 0:
			is_available = false
		var seg_inner = lerp(0.0, inner_r, anim_progress)
		var seg_outer = lerp(0.0, outer_r * (1.04 if is_hovered else 1.0),
			anim_progress)
		if is_hovered and is_available:
			_draw_arc_segment(center, seg_inner, seg_outer, start_angle,
				end_angle, Color(DS.CORAL, 0.38))
			_draw_arc_line(center, seg_outer, start_angle, end_angle,
				DS.CORAL, 3.5)
		elif not is_available:
			_draw_arc_segment(center, seg_inner, seg_outer, start_angle,
				end_angle, Color(0, 0, 0, 0.35))
		var icon_dist = (seg_inner + seg_outer) / 2.0
		var icon_pos = center + Vector2(cos(mid_angle), sin(mid_angle)) * icon_dist
		var icon = icon_labels[i]
		icon.visible = false
		# Icones dessinees en primitives : les emoji rendent en tofu
		# sur Linux et une partie du web, le nom reste la reference.
		if anim_progress > 0.1:
			var icol := DS.CORAL_HOVER if is_hovered else DS.CREAM
			if not is_available:
				icol = Color(icol, 0.35)
			_draw_item_icon(String(items[i].name),
				icon_pos + Vector2(0, -14 * font_scale),
				17.0 * font_scale * (1.15 if is_hovered else 1.0), icol)
		var name_lbl = name_labels[i]
		name_lbl.add_theme_font_size_override("font_size",
			int((20 if is_hovered else 17) * font_scale))
		name_lbl.add_theme_color_override("font_color",
			DS.CORAL_HOVER if is_hovered else DS.CREAM)
		name_lbl.position = icon_pos + Vector2(-70, 26 * font_scale)
		name_lbl.modulate.a = anim_progress * (1.0 if is_available else 0.4)
		name_lbl.visible = anim_progress > 0.1
		if is_equipped:
			_draw_arc_line(center, seg_inner + 3, start_angle, end_angle,
				DS.GOLD, 3.0)
	# Centre : disque teck, nom du choix et geste pour equiper.
	wheel_draw.draw_circle(center, inner_r * 0.96, Color(DS.INK, 0.96))
	wheel_draw.draw_arc(center, inner_r * 0.96, 0, TAU, 64, DS.GOLD_SOFT, 1.5)
	var rose_r = inner_r * 0.62
	for j in range(4):
		var a = - PI / 2.0 + j * PI / 2.0
		var p1 = center + Vector2(cos(a), sin(a)) * rose_r
		var p2 = center + Vector2(cos(a + PI), sin(a + PI)) * rose_r
		wheel_draw.draw_line(p1, p2, Color(DS.GOLD, 0.18), 1.0)
	selected_label.size = Vector2(inner_r * 1.8, 30)
	selected_label.position = center + Vector2(-inner_r * 0.9, -24)
	selected_label.add_theme_font_size_override("font_size",
		int(21 * font_scale))
	hint_label.size = Vector2(inner_r * 1.8, 22)
	hint_label.position = center + Vector2(-inner_r * 0.9, 8)
	hint_label.add_theme_font_size_override("font_size",
		int(maxf(14.0, 15.0 * font_scale)))
	if hovered_index >= 0:
		selected_label.text = FR_NAMES.get(items[hovered_index].name, "")
	else:
		selected_label.text = "Objets"
	hint_label.text = "Toucher un secteur" if touch_open \
		else "Relâcher Tab pour équiper"

func _draw_item_icon(kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := 2.4
	match kind:
		"spyglass":
			wheel_draw.draw_line(c + Vector2(-r, r * 0.7),
				c + Vector2(r * 0.7, -r * 0.7), col, w + 2.0)
			wheel_draw.draw_circle(c + Vector2(r * 0.85, -r * 0.85), r * 0.34, col)
		"compass":
			wheel_draw.draw_arc(c, r, 0, TAU, 40, col, w)
			wheel_draw.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r * 0.75), c + Vector2(r * 0.28, 0),
				c + Vector2(0, r * 0.75), c + Vector2(-r * 0.28, 0)]), col)
		"lantern":
			wheel_draw.draw_rect(Rect2(c - Vector2(r * 0.55, r * 0.8),
				Vector2(r * 1.1, r * 1.6)), col, false, w)
			wheel_draw.draw_circle(c, r * 0.34, DS.GOLD)
			wheel_draw.draw_line(c + Vector2(-r * 0.55, -r * 0.8),
				c + Vector2(r * 0.55, -r * 0.8), col, w + 1.0)
		"map":
			wheel_draw.draw_rect(Rect2(c - Vector2(r, r * 0.7),
				Vector2(r * 2, r * 1.4)), col, false, w)
			wheel_draw.draw_line(c + Vector2(-r * 0.33, -r * 0.7),
				c + Vector2(-r * 0.33, r * 0.7), col, 1.4)
			wheel_draw.draw_line(c + Vector2(r * 0.33, -r * 0.7),
				c + Vector2(r * 0.33, r * 0.7), col, 1.4)
			wheel_draw.draw_circle(c + Vector2(r * 0.45, -r * 0.25), 2.6, DS.RED)
		"bucket":
			wheel_draw.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-r * 0.8, -r * 0.5), c + Vector2(r * 0.8, -r * 0.5),
				c + Vector2(r * 0.58, r * 0.85), c + Vector2(-r * 0.58, r * 0.85)]),
				Color(col, 0.28))
			wheel_draw.draw_polyline(PackedVector2Array([
				c + Vector2(-r * 0.8, -r * 0.5), c + Vector2(r * 0.8, -r * 0.5),
				c + Vector2(r * 0.58, r * 0.85), c + Vector2(-r * 0.58, r * 0.85),
				c + Vector2(-r * 0.8, -r * 0.5)]), col, w)
			wheel_draw.draw_arc(c + Vector2(0, -r * 0.5), r * 0.8, PI, TAU, 24, col, 1.6)
		"fruit":
			wheel_draw.draw_arc(c + Vector2(-r * 0.2, -r * 0.35), r * 0.95,
				deg_to_rad(15), deg_to_rad(155), 28, DS.GOLD, w + 2.4)
			wheel_draw.draw_arc(c + Vector2(-r * 0.2, -r * 0.62), r * 0.95,
				deg_to_rad(25), deg_to_rad(145), 28, col, 1.6)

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
		touch_open = false
		_show_wheel()
	elif event.is_action_released("item_wheel"):
		if not touch_open:
			_select_and_close()
	if is_open and event is InputEventMouseMotion and not touch_open:
		_update_hover(event.position)
	if is_open and touch_open and event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_update_hover(t.position)
			if hovered_index >= 0:
				_select_and_close()
			else:
				_hide_wheel()
	if is_open and touch_open and event is InputEventScreenDrag:
		_update_hover((event as InputEventScreenDrag).position)

func toggle_touch() -> void:
	if is_open:
		_hide_wheel()
		return
	if _is_menu_open():
		return
	touch_open = true
	_show_wheel()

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
	if not touch_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var viewport_size = get_viewport().get_visible_rect().size
	center = viewport_size / 2.0
	if not touch_open:
		Input.warp_mouse(center)
	hovered_index = -1
	last_hovered = -1

func _update_hover(mouse_pos: Vector2 = Vector2(-1, -1)):
	if mouse_pos.x < 0.0:
		mouse_pos = get_viewport().get_mouse_position()
	var delta_vec = mouse_pos - center
	var dist = delta_vec.length()
	var previous := hovered_index
	var next := -1
	if dist > 35.0:
		var angle = fmod(delta_vec.angle() + TAU + PI / 2.0, TAU)
		var num = items.size()
		var sect = TAU / num
		next = int(angle / sect) % num
	hovered_index = next
	if next != previous and next >= 0:
		hover_sound_count += 1
		_play_ui_sound(false)
	last_hovered = next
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
			pass  # bananes epuisees : secteur grise, pas de selection
	
	_hide_wheel()
	if not touch_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	touch_open = false

func _hide_wheel():
	is_open = false
	# touch_open reste lu par l'appelant pendant la fermeture.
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
	
	current_item_label.text = ""
	current_item_label.visible = false

func _set_current_item(val):
	current_item = val
	if current_item_label:
		current_item_label.text = ""
		current_item_label.visible = false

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
