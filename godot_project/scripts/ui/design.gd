extends RefCounted
## Design system Pirates, refonte du 19 decembre 2026.
## References : docs/UI-REFERENCES.md (Sea of Thieves, HUD minimum
## viable, Xbox Accessibility Guidelines 101 et 102).
## Direction : chaud caraibes sobre. Teck sombre, sable, corail en
## action principale, lagon en accent secondaire rare. Aucun etat
## exprime par modulate, contrastes verifies par ui_smoke.

# --- Tokens couleur : teck, sable, corail, lagon ---
const INK := Color(0.086, 0.055, 0.035, 0.96)        # teck tres sombre
const PANEL := Color(0.125, 0.082, 0.051, 0.94)
const CARD := Color(0.165, 0.110, 0.067, 0.92)
const CARD_HOVER := Color(0.216, 0.149, 0.090, 0.96)
const HUD_PILL := Color(0.086, 0.055, 0.035, 0.72)   # lisible sur ciel clair
const HUD_PILL_SOFT := Color(0.086, 0.055, 0.035, 0.52)
const DIM := Color(0.043, 0.027, 0.016, 0.52)
const LINE := Color(0.93, 0.80, 0.60, 0.30)
const LINE_STRONG := Color(0.93, 0.80, 0.60, 0.55)
const CORAL := Color(0.96, 0.55, 0.32)                # action principale
const CORAL_HOVER := Color(1.0, 0.64, 0.40)
const CORAL_PRESSED := Color(0.85, 0.44, 0.24)
const CORAL_SOFT := Color(0.96, 0.55, 0.32, 0.18)
const CORAL_MID := Color(0.96, 0.55, 0.32, 0.34)
const LAGOON := Color(0.42, 0.82, 0.76)               # accent secondaire rare
const CYAN := LAGOON                                  # alias historique HUD et roue
const CYAN_SOFT := Color(0.42, 0.82, 0.76, 0.16)
const CYAN_MID := Color(0.42, 0.82, 0.76, 0.32)
const PRIMARY := CORAL
const PRIMARY_HOVER := CORAL_HOVER
const PRIMARY_PRESSED := CORAL_PRESSED
const CREAM := Color(0.984, 0.933, 0.827)             # sable clair
const MUTED := Color(0.878, 0.788, 0.659)
const FAINT := Color(0.761, 0.659, 0.518)
const GOLD := Color(0.918, 0.737, 0.427)              # filet discret, jamais fond
const GOLD_SOFT := Color(0.918, 0.737, 0.427, 0.45)
const SAND := Color(0.984, 0.886, 0.655)              # objectif, sable
const GREEN := Color(0.47, 0.85, 0.55)
const AMBER := Color(0.97, 0.72, 0.32)
const RED := Color(0.95, 0.42, 0.34)
const SHADOW := Color(0.0, 0.0, 0.0, 0.85)
const TRANSPARENT := Color(0, 0, 0, 0)

# --- Tokens forme et rythme (grille 4 px) ---
const RADIUS := 14
const RADIUS_SM := 10
const RADIUS_PILL := 999
const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 16
const SPACE_LG := 24
const SPACE_XL := 40
const CONTENT_MAX_W := 1180
const TOUCH_MIN := 56

# --- Tokens texte ---
const TEXT_TITLE := 40
const TEXT_H1 := 28
const TEXT_H2 := 22
const TEXT_BODY := 18
const TEXT_SMALL := 16
const TEXT_CAPTION := 14

static var _grabber_cache := {}
static var _font_cache := {}

static func font(weight := 400) -> Font:
	# Sans systeme, graisse reelle si dispo, sinon embolden leger.
	# Aucune police embarquee : le web garde ses fontes locales.
	if _font_cache.has(weight):
		return _font_cache[weight]
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Inter", "Roboto", "Segoe UI",
		"Helvetica Neue", "Arial", "Sans-Serif"])
	sys.font_weight = weight
	sys.generate_mipmaps = true
	_font_cache[weight] = sys
	return sys

static func weight_for(size: int) -> int:
	if size >= 28:
		return 700
	if size >= 20:
		return 600
	return 400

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

static func panel_style(bg := INK, radius := 18) -> StyleBoxFlat:
	var st := style(bg, radius, LINE, 1, SPACE_LG, SPACE_LG)
	st.shadow_color = Color(0, 0, 0, 0.45)
	st.shadow_size = 14
	st.shadow_offset = Vector2(0, 3)
	return st

static func card_style() -> StyleBoxFlat:
	return style(CARD, RADIUS, LINE, 1, SPACE_LG, 20)

static func pill_style(bg := HUD_PILL, border := LINE) -> StyleBoxFlat:
	return style(bg, RADIUS_PILL, border, 1, 16, 7)

static func header_style() -> StyleBoxFlat:
	# En-tete d'ecran : aucun fond, le titre vit sur la scene voilee.
	return style(TRANSPARENT, 0, TRANSPARENT, 0, 0, 0)

static func focus_style(radius := RADIUS_SM, pad_x := 20, pad_y := 12) -> StyleBoxFlat:
	# Anneau de focus sable 3 px, visible au clavier, sans decaler.
	var st := style(TRANSPARENT, radius, CREAM, 3, pad_x, pad_y)
	st.expand_margin_left = 3
	st.expand_margin_right = 3
	st.expand_margin_top = 3
	st.expand_margin_bottom = 3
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
	lab.add_theme_font_override("font", font(weight_for(size)))
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", col)
	lab.add_theme_constant_override("line_spacing", 4)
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
	lab.add_theme_font_override("font", font(600 if size >= 17 else 400))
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
	# Disabled lisible : fond attenue, bordure pointillee impossible
	# en StyleBoxFlat, donc bordure faible et texte FAINT a 3:1 mini.
	dis.bg_color = Color(PANEL, 0.55)
	dis.border_color = Color(LINE, 0.35)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", font)
	btn.add_theme_color_override("font_hover_color", font_hover)
	btn.add_theme_color_override("font_pressed_color", font_pressed)
	btn.add_theme_color_override("font_focus_color", font_hover)
	btn.add_theme_color_override("font_disabled_color", FAINT)
	btn.add_theme_color_override("font_hover_pressed_color", font_pressed)

static func apply_button(btn: Button, variant := "primary") -> Button:
	btn.set_meta("ds_variant", variant)
	btn.clip_text = false
	match variant:
		"primary":
			# Corail plein, texte teck : contraste fort, action evidente.
			_button_states(btn,
				style(PRIMARY, RADIUS_SM, CORAL_PRESSED, 1, 22, 13),
				style(PRIMARY_HOVER, RADIUS_SM, CREAM, 1, 22, 13),
				style(PRIMARY_PRESSED, RADIUS_SM, INK, 1, 22, 13),
				INK, INK, CREAM)
		"secondary":
			_button_states(btn,
				style(CARD, RADIUS_SM, LINE_STRONG, 1, 22, 13),
				style(CARD_HOVER, RADIUS_SM, CORAL, 1, 22, 13),
				style(CORAL_SOFT, RADIUS_SM, CORAL, 2, 22, 13))
		"ghost":
			_button_states(btn,
				style(TRANSPARENT, RADIUS_SM, TRANSPARENT, 1, 22, 13),
				style(CORAL_SOFT, RADIUS_SM, TRANSPARENT, 1, 22, 13),
				style(CORAL_MID, RADIUS_SM, CORAL, 1, 22, 13),
				MUTED, CREAM, CREAM)
		"option":
			# Selection = fond sable, texte teck, coche. Jamais un modulate.
			_button_states(btn,
				style(CARD, RADIUS_SM, LINE, 1, 14, 11),
				style(CARD_HOVER, RADIUS_SM, CORAL, 1, 14, 11),
				style(CREAM, RADIUS_SM, GOLD, 2, 14, 11),
				MUTED, CREAM, INK)
		"nav":
			# Onglet horizontal : soulignement corail 4 px quand actif,
			# fond chaud au survol, anneau sable au focus clavier.
			var n := style(TRANSPARENT, RADIUS_SM, TRANSPARENT, 0, 18, 12)
			n.border_width_bottom = 4
			n.border_color = TRANSPARENT
			var h := style(CORAL_SOFT, RADIUS_SM, TRANSPARENT, 0, 18, 12)
			h.border_width_bottom = 4
			h.border_color = Color(CORAL, 0.55)
			var p := style(Color(CORAL, 0.30), RADIUS_SM, TRANSPARENT, 0, 18, 12)
			p.border_width_bottom = 4
			p.border_color = CORAL
			_button_states(btn, n, h, p, MUTED, CREAM, CREAM)
			var f := style(CORAL_SOFT, RADIUS_SM, CREAM, 3, 18, 12)
			f.expand_margin_left = 3
			f.expand_margin_right = 3
			f.expand_margin_top = 3
			f.expand_margin_bottom = 3
			btn.add_theme_stylebox_override("focus", f)
		"touch":
			_button_states(btn,
				style(HUD_PILL, 20, LINE_STRONG, 1, 8, 8),
				style(HUD_PILL, 20, LINE_STRONG, 1, 8, 8),
				style(Color(CORAL, 0.92), 20, CREAM, 2, 8, 8),
				CREAM, CREAM, INK)
			btn.focus_mode = Control.FOCUS_NONE
	return btn

static func button(parent: Node, text: String, action: Callable,
		variant := "primary", size := 21) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 50)
	btn.add_theme_font_override("font", font(600))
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
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(0, 50)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_override("font", font(600))
	btn.add_theme_font_size_override("font_size", 20)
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
	edit.add_theme_color_override("selection_color", CORAL)
	edit.add_theme_color_override("caret_color", CORAL)
	edit.add_theme_stylebox_override("normal",
		style(PANEL, RADIUS_SM, LINE, 1, 14, 10))
	edit.add_theme_stylebox_override("focus",
		style(PANEL, RADIUS_SM, CORAL, 2, 14, 10))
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
	var val := label(head, String(format.call(value)), TEXT_BODY, SAND,
		HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(84, 0)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 32)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var track := style(Color(1, 1, 1, 0.14), RADIUS_PILL, TRANSPARENT, 0, 0, 3)
	var fill := style(CORAL, RADIUS_PILL, TRANSPARENT, 0, 0, 3)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight",
		style(Color.WHITE, RADIUS_PILL, TRANSPARENT, 0, 0, 3))
	s.add_theme_icon_override("grabber", _grabber(CREAM))
	s.add_theme_icon_override("grabber_highlight", _grabber(CORAL))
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
