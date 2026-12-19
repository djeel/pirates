extends RefCounted
## Design system Pirates : source unique des tokens et des etats UI.
## Identite d'origine conservee : sidebar sombre, accent cyan, barre
## d'accent a gauche, HUD sante et munitions. Rendu sobre et epure :
## encre marine, filets fins, aucun violet dans le chrome, aucun
## etat exprime par modulate. Tout passe par ces tokens.

# --- Tokens couleur ---
const INK := Color(0.028, 0.055, 0.085, 0.94)        # panneaux, sidebar
const PANEL := Color(0.045, 0.085, 0.13, 0.90)
const CARD := Color(0.065, 0.115, 0.17, 0.86)
const CARD_HOVER := Color(0.09, 0.155, 0.22, 0.92)
const HUD_PILL := Color(0.028, 0.055, 0.085, 0.78)   # lisible sur ciel clair
const HUD_PILL_SOFT := Color(0.028, 0.055, 0.085, 0.62)
const DIM := Color(0.008, 0.02, 0.04, 0.48)
const LINE := Color(0.62, 0.78, 0.86, 0.28)
const LINE_STRONG := Color(0.62, 0.78, 0.86, 0.5)
const CYAN := Color(0.32, 0.86, 0.88)                 # accent d'origine adouci
const CYAN_SOFT := Color(0.32, 0.86, 0.88, 0.16)
const CYAN_MID := Color(0.32, 0.86, 0.88, 0.32)
const PRIMARY := Color(0.055, 0.30, 0.37, 0.97)
const PRIMARY_HOVER := Color(0.075, 0.39, 0.47, 0.98)
const PRIMARY_PRESSED := Color(0.04, 0.22, 0.28, 0.98)
const CREAM := Color(0.965, 0.945, 0.885)
const MUTED := Color(0.76, 0.83, 0.88)
const FAINT := Color(0.62, 0.70, 0.76)
const GOLD := Color(0.84, 0.69, 0.42)                 # filet discret, jamais fond
const GOLD_SOFT := Color(0.84, 0.69, 0.42, 0.45)
const SAND := Color(0.97, 0.90, 0.74)                  # objectif, sable
const GREEN := Color(0.38, 0.85, 0.60)
const AMBER := Color(0.95, 0.72, 0.32)
const RED := Color(0.92, 0.38, 0.32)
const SHADOW := Color(0.0, 0.0, 0.0, 0.85)
const TRANSPARENT := Color(0, 0, 0, 0)

# --- Tokens forme et rythme (grille 4 px) ---
const RADIUS := 8
const RADIUS_SM := 6
const RADIUS_PILL := 999
const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 16
const SPACE_LG := 24
const SPACE_XL := 40
const SIDEBAR_W := 340
const TOUCH_MIN := 56

# --- Tokens texte ---
const TEXT_TITLE := 38
const TEXT_H1 := 28
const TEXT_H2 := 22
const TEXT_BODY := 18
const TEXT_SMALL := 15
const TEXT_CAPTION := 13

static var _grabber_cache := {}

static func style(bg: Color, radius := RADIUS, border := LINE,
		border_w := 1, pad_x := 20, pad_y := 14) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(radius)
	st.border_color = border
	st.set_border_width_all(border_w)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st

static func panel_style(bg := INK, radius := 10) -> StyleBoxFlat:
	var st := style(bg, radius, LINE, 1, SPACE_LG, SPACE_LG)
	st.shadow_color = Color(0, 0, 0, 0.4)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 3)
	return st

static func card_style() -> StyleBoxFlat:
	return style(CARD, RADIUS, LINE, 1, SPACE_LG, SPACE_MD)

static func pill_style(bg := HUD_PILL, border := LINE) -> StyleBoxFlat:
	return style(bg, RADIUS_PILL, border, 1, 16, 7)

static func sidebar_style() -> StyleBoxFlat:
	var st := style(INK, 0, LINE, 0, SPACE_LG, SPACE_XL)
	st.border_width_right = 1
	st.border_color = LINE
	return st

static func focus_style(radius := RADIUS_SM, pad_x := 20, pad_y := 12) -> StyleBoxFlat:
	# Anneau de focus visible au clavier, sans decaler le contenu.
	var st := style(TRANSPARENT, radius, CYAN, 2, pad_x, pad_y)
	st.expand_margin_left = 2
	st.expand_margin_right = 2
	st.expand_margin_top = 2
	st.expand_margin_bottom = 2
	return st

static func shadowed(lab: Label) -> Label:
	lab.add_theme_color_override("font_shadow_color", SHADOW)
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 2)
	lab.add_theme_constant_override("shadow_outline_size", 4)
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	lab.add_theme_constant_override("outline_size", 4)
	return lab

static func label(parent: Node, text: String, size := TEXT_BODY,
		col := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = align
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", col)
	parent.add_child(lab)
	return lab

static func hud_label(parent: Node, text := "", size := TEXT_BODY,
		col := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT,
		pill := true) -> Label:
	# Pastille encre + ombre : lisible sur ciel clair comme sur mer sombre.
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = align
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", col)
	if pill:
		lab.add_theme_stylebox_override("normal", pill_style())
	shadowed(lab)
	parent.add_child(lab)
	return lab

static func separator(parent: Node, col := GOLD_SOFT) -> HSeparator:
	var sep := HSeparator.new()
	var st := StyleBoxLine.new()
	st.color = col
	st.thickness = 1
	sep.add_theme_stylebox_override("separator", st)
	parent.add_child(sep)
	return sep

static func _button_states(btn: Button, normal: StyleBoxFlat,
		hover: StyleBoxFlat, pressed: StyleBoxFlat,
		font := CREAM, font_hover := Color.WHITE,
		font_pressed := CREAM) -> void:
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus_style(
		normal.corner_radius_top_left,
		int(normal.content_margin_left), int(normal.content_margin_top)))
	var dis := normal.duplicate() as StyleBoxFlat
	dis.bg_color = Color(dis.bg_color, dis.bg_color.a * 0.45)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", font)
	btn.add_theme_color_override("font_hover_color", font_hover)
	btn.add_theme_color_override("font_pressed_color", font_pressed)
	btn.add_theme_color_override("font_focus_color", font_hover)
	btn.add_theme_color_override("font_disabled_color", FAINT)
	btn.add_theme_color_override("font_hover_pressed_color", font_pressed)

static func apply_button(btn: Button, variant := "primary") -> Button:
	btn.set_meta("ds_variant", variant)
	match variant:
		"primary":
			_button_states(btn,
				style(PRIMARY, RADIUS_SM, Color(CYAN, 0.55), 1, 20, 12),
				style(PRIMARY_HOVER, RADIUS_SM, CYAN, 1, 20, 12),
				style(PRIMARY_PRESSED, RADIUS_SM, CYAN, 1, 20, 12))
		"secondary":
			_button_states(btn,
				style(CARD, RADIUS_SM, LINE, 1, 20, 12),
				style(CARD_HOVER, RADIUS_SM, Color(CYAN, 0.7), 1, 20, 12),
				style(CYAN_SOFT, RADIUS_SM, CYAN, 1, 20, 12))
		"ghost":
			_button_states(btn,
				style(TRANSPARENT, RADIUS_SM, TRANSPARENT, 1, 20, 12),
				style(CYAN_SOFT, RADIUS_SM, TRANSPARENT, 1, 20, 12),
				style(CYAN_MID, RADIUS_SM, TRANSPARENT, 1, 20, 12),
				MUTED, CREAM, CREAM)
		"option":
			# Selection = fond cyan teinte + bord cyan + coche (texte),
			# jamais un simple modulate.
			_button_states(btn,
				style(CARD, RADIUS_SM, LINE, 1, 14, 10),
				style(CARD_HOVER, RADIUS_SM, Color(CYAN, 0.7), 1, 14, 10),
				style(Color(0.10, 0.34, 0.40, 0.97), RADIUS_SM, CYAN, 1, 14, 10),
				MUTED, CREAM, CREAM)
		"nav":
			# Barre d'accent gauche d'origine : 4 px, cyan quand actif.
			var n := style(TRANSPARENT, 0, TRANSPARENT, 0, 20, 12)
			n.border_width_left = 4
			n.border_color = TRANSPARENT
			var h := style(CYAN_SOFT, 0, TRANSPARENT, 0, 20, 12)
			h.border_width_left = 4
			h.border_color = Color(CYAN, 0.45)
			var p := style(CYAN_MID, 0, TRANSPARENT, 0, 20, 12)
			p.border_width_left = 4
			p.border_color = CYAN
			_button_states(btn, n, h, p, MUTED, CREAM, CREAM)
			# Focus nav : meme barre, fond leger, pas d'anneau complet.
			var f := style(CYAN_SOFT, 0, TRANSPARENT, 0, 20, 12)
			f.border_width_left = 4
			f.border_color = CYAN
			btn.add_theme_stylebox_override("focus", f)
		"touch":
			_button_states(btn,
				style(HUD_PILL, 18, LINE_STRONG, 1, 8, 8),
				style(HUD_PILL, 18, LINE_STRONG, 1, 8, 8),
				style(Color(0.10, 0.34, 0.40, 0.92), 18, CYAN, 2, 8, 8))
			btn.focus_mode = Control.FOCUS_NONE
	return btn

static func button(parent: Node, text: String, action: Callable,
		variant := "primary", size := 21) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 52)
	btn.add_theme_font_size_override("font_size", size)
	apply_button(btn, variant)
	if action.is_valid():
		btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

static func nav_button(parent: Node, text: String,
		action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(0, 54)
	btn.add_theme_font_size_override("font_size", 23)
	apply_button(btn, "nav")
	if action.is_valid():
		btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

static func set_selected(btn: Button, selected: bool) -> void:
	# Etat selected explicite, sans modulate, coche pour les options.
	btn.set_pressed_no_signal(selected)
	var base := String(btn.get_meta("ds_base_text", btn.text))
	btn.set_meta("ds_base_text", base)
	if String(btn.get_meta("ds_variant", "")) == "option":
		btn.text = ("✓ " + base) if selected else base
	btn.modulate = Color.WHITE

static func line_edit(parent: Node, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(0, 50)
	edit.add_theme_font_size_override("font_size", TEXT_BODY)
	edit.add_theme_color_override("font_color", CREAM)
	edit.add_theme_color_override("font_placeholder_color", FAINT)
	edit.add_theme_color_override("font_selected_color", INK)
	edit.add_theme_color_override("selection_color", CYAN)
	edit.add_theme_color_override("caret_color", CYAN)
	edit.add_theme_stylebox_override("normal",
		style(PANEL, RADIUS_SM, LINE, 1, 14, 10))
	edit.add_theme_stylebox_override("focus",
		style(PANEL, RADIUS_SM, CYAN, 2, 14, 10))
	edit.add_theme_stylebox_override("read_only",
		style(CARD, RADIUS_SM, LINE, 1, 14, 10))
	parent.add_child(edit)
	return edit

static func _grabber(col: Color, radius := 11) -> Texture2D:
	var key := "%s_%d" % [col.to_html(), radius]
	if _grabber_cache.has(key):
		return _grabber_cache[key]
	var d := radius * 2 + 2
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	for y in d:
		for x in d:
			var dist := Vector2(x - radius - 1, y - radius - 1).length()
			var a := clampf(float(radius) + 0.5 - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(col, a))
	var tex := ImageTexture.create_from_image(img)
	_grabber_cache[key] = tex
	return tex

static func slider(parent: Node, title: String, min_v: float,
		max_v: float, step: float, value: float,
		format: Callable) -> Array:
	# Ligne complete : libelle, valeur affichee a droite, piste stylisee.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", SPACE_SM)
	parent.add_child(head)
	var lab := label(head, title, TEXT_BODY, MUTED)
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val := label(head, String(format.call(value)), TEXT_BODY, CYAN,
		HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(84, 0)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 36)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var track := style(Color(1, 1, 1, 0.14), RADIUS_PILL, TRANSPARENT, 0, 0, 3)
	var fill := style(CYAN, RADIUS_PILL, TRANSPARENT, 0, 0, 3)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight",
		style(Color.WHITE, RADIUS_PILL, TRANSPARENT, 0, 0, 3))
	s.add_theme_icon_override("grabber", _grabber(CREAM))
	s.add_theme_icon_override("grabber_highlight", _grabber(CYAN))
	s.add_theme_stylebox_override("focus", focus_style(RADIUS_SM, 4, 4))
	s.value_changed.connect(func(v: float) -> void:
		val.text = String(format.call(v)))
	parent.add_child(s)
	return [s, val]

static func progress(bar: ProgressBar, fill_col: Color) -> void:
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background",
		style(HUD_PILL, RADIUS_PILL, LINE, 1, 0, 0))
	bar.add_theme_stylebox_override("fill",
		style(fill_col, RADIUS_PILL, TRANSPARENT, 0, 0, 0))

# HUD epure : rien de permanent, tout apparait en contexte puis
# s'efface. Entree rapide pour ne pas rater l'info, sortie lente
# pour ne pas clignoter. Alpha par seconde.
const HUD_FADE_IN := 5.0
const HUD_FADE_OUT := 1.6

static func fade_toward(current: float, target: float,
		dt: float) -> float:
	var rate := HUD_FADE_IN if target > current else HUD_FADE_OUT
	return move_toward(current, target, rate * dt)

static func health_color(hp: float) -> Color:
	if hp > 55.0:
		return GREEN
	if hp > 28.0:
		return AMBER
	return RED

static func key_pill(parent: Node, text: String) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.custom_minimum_size = Vector2(118, 30)
	lab.add_theme_font_size_override("font_size", TEXT_SMALL)
	lab.add_theme_color_override("font_color", CREAM)
	lab.add_theme_stylebox_override("normal",
		style(PANEL, RADIUS_SM, LINE_STRONG, 1, 10, 5))
	parent.add_child(lab)
	return lab

static func luminance(c: Color) -> float:
	var f := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)

static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

static func over(bg: Color, fg: Color) -> Color:
	# Compose fg (avec alpha) sur bg opaque, pour mesurer un contraste reel.
	return Color(
		fg.r * fg.a + bg.r * (1.0 - fg.a),
		fg.g * fg.a + bg.g * (1.0 - fg.a),
		fg.b * fg.a + bg.b * (1.0 - fg.a), 1.0)

static func place(ctrl: Control, preset: int, pos: Vector2,
		size: Vector2) -> Control:
	# Ancres + offsets explicites. Control.position double-compte
	# l'ancre (offset = position - ancre * taille parent), ce qui
	# envoyait HUD et boutons tactiles hors ecran.
	ctrl.set_anchors_preset(preset)
	ctrl.offset_left = pos.x
	ctrl.offset_top = pos.y
	ctrl.offset_right = pos.x + size.x
	ctrl.offset_bottom = pos.y + size.y
	ctrl.custom_minimum_size = size
	return ctrl
