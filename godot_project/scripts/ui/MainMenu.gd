extends Control

@onready var main_page = $MainPage
@onready var join_page = $JoinPage
@onready var host_page = $HostPage
@onready var loading_overlay = $LoadingOverlay

@onready var host_btn = $MainPage/HostButton
@onready var join_btn = $MainPage/JoinButton
@onready var Options_btn = $MainPage/OptionsButton
@onready var quit_btn = $MainPage/QuitButton

# Host Page
@onready var seed_input = $HostPage/VBox/SeedInput
@onready var start_btn = $HostPage/VBox/StartButton
@onready var back_host_btn = $HostPage/VBox/BackFromHost

# Join Page
@onready var address_input = $JoinPage/VBox/AddressInput
@onready var confirm_join_btn = $JoinPage/VBox/ConfirmJoin
@onready var back_join_btn = $JoinPage/VBox/BackFromJoin

@onready var Options_ui = $OptionsUI

@onready var ip_label = $IPLabel
var copy_ip_btn: Button
var status_label: Label

var network_manager
var mouse_parallax: Vector2 = Vector2.ZERO
var sidebar_width_ratio: float = 0.35

func _get_modern_font(_size: int) -> Font:
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Sans-Serif", "Inter", "Roboto", "Segoe UI"])
	font.generate_mipmaps = true
	return font

func _ready():
	network_manager = get_node("/root/Main/NetworkManager")
	network_manager.network_status_changed.connect(_on_network_status_changed)
	
	# Main Page
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_nav_pressed)
	Options_btn.pressed.connect(_on_Options_nav_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)
	
	# Host Page
	start_btn.pressed.connect(_on_start_pressed)
	back_host_btn.pressed.connect(_show_main_page)
	
	# Join Page
	confirm_join_btn.pressed.connect(_on_confirm_join_pressed)
	back_join_btn.pressed.connect(_show_main_page)
	address_input.text_submitted.connect(_on_address_submitted)
	
	# Options Page (handled internally by OptionsUI)
	Options_ui.close_requested.connect(_show_main_page)
	
	network_manager.upnp_completed.connect(_on_upnp_completed)
	
	_create_copy_button()
	_setup_cinematic_layout()
	_show_main_page()

func _setup_cinematic_layout():
	# 1. Background Blur & Parallax Root
	# 2. Re-layout MainPage (Sidebar)
	main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Hide legacy container contents to let procedural UI breathe
	for child in main_page.get_children():
		if child is VBoxContainer or child is Label:
			child.visible = false
	
	# Remove legacy orange title if it exists
	var legacy_title = get_node_or_null("Title")
	if legacy_title: legacy_title.queue_free()

	# Titles removed as per user request (Minimalist Mode)
	
	# Reposition Buttons
	var btns = [host_btn, join_btn, Options_btn, quit_btn]
	for i in range(btns.size()):
		var btn = btns[i]
		if not btn: continue
		btn.size = Vector2(350, 60)
		btn.position = Vector2(80, 320 + i * 85)
		# Clear parent containers to allow free positioning
		if btn.get_parent() != main_page:
			btn.reparent(main_page)
	
	# Style Input Pages as side panels too
	host_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	join_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	# Force transparent background for these panels to avoid "Strange Box"
	var sb_empty = StyleBoxEmpty.new()
	host_page.add_theme_stylebox_override("panel", sb_empty)
	join_page.add_theme_stylebox_override("panel", sb_empty)
	
	# Hide legacy titles in sub-pages
	for p in [host_page, join_page]:
		var v = p.get_node_or_null("VBox")
		if v:
			v.position = Vector2(80, 240)
			v.alignment = BoxContainer.ALIGNMENT_BEGIN
			for child in v.get_children():
				if child is Label: child.visible = false # Hide "Join crew" labels
	
	_apply_extreme_styling()

func _draw():
	# Procedural Sidebar Drawing
	var win_size = get_viewport_rect().size
	var w = win_size.x * sidebar_width_ratio
	
	# Layer 1: Dark Glass
	var pts = PackedVector2Array([
		Vector2(0, 0),
		Vector2(w, 0),
		Vector2(w - 150, win_size.y),
		Vector2(0, win_size.y)
	])
	# Dark background removed as per user request
	# draw_polygon(pts, PackedColorArray([Color(0.02, 0.04, 0.08, 0.85)]))
	
	# Layer 2: Accent Line
	# Removed
	
	# Layer 3: Subtle Gradient Overlay
	# Removed

func _process(_delta):
	# Parallax removed as per user request
	queue_redraw()

func _setup_background_blur():
	pass # Blur removed
func _animate_entrance():
	modulate.a = 0
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.8).set_ease(Tween.EASE_OUT)

func _apply_extreme_styling():
	var buttons = [host_btn, join_btn, Options_btn, quit_btn, start_btn, confirm_join_btn, back_host_btn, back_join_btn]
	
	# AAA Minimalist Style
	var sb_normal = StyleBoxEmpty.new()
	sb_normal.content_margin_left = 0
	
	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(1, 1, 1, 0.02)
	sb_hover.border_width_left = 4
	sb_hover.border_color = Color(0.2, 0.9, 0.9, 0.8)
	sb_hover.content_margin_left = 15
	
	# Minimalist Button Styling (New Design)
	for btn in buttons:
		if not btn: continue
		
		# Reset any previous styles
		btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		btn.alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_override("font", _get_modern_font(24)) # Slightly larger
		btn.add_theme_font_size_override("font_size", 24)
		btn.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 0.8))
		btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
		btn.add_theme_color_override("font_pressed_color", Color(0.2, 0.9, 0.9, 1))
		
		# Create a visual indicator (Left Bar)
		var indicator = ColorRect.new()
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicator.color = Color(0.2, 0.9, 0.9, 1) # Cyan Accent
		indicator.custom_minimum_size = Vector2(4, 30)
		indicator.size = Vector2(4, 30)
		indicator.position = Vector2(-15, 15) # Offset to left
		indicator.scale = Vector2(1, 0) # Start invisible (height 0)
		indicator.pivot_offset = Vector2(0, 15) # Scale from center vertical
		btn.add_child(indicator)
		
		# Connecting signals for new animation
		btn.mouse_entered.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(btn, "modulate", Color(1, 1, 1, 1), 0.1)
			t.tween_property(indicator, "scale:y", 1.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		)
		
		btn.mouse_exited.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(btn, "modulate", Color(0.8, 0.8, 0.8, 1), 0.2)
			t.tween_property(indicator, "scale:y", 0.0, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		)
		
	# LineEdit Styling (AAA Glassmorphism)
	var line_edits = [seed_input, address_input]
	var sb_le = StyleBoxFlat.new()
	sb_le.bg_color = Color(0, 0, 0, 0.4)
	sb_le.border_width_bottom = 2
	sb_le.border_color = Color(0.2, 0.9, 0.9, 0.5)
	sb_le.set_content_margin_all(10)
	
	for le in line_edits:
		if not le: continue
		le.add_theme_stylebox_override("normal", sb_le)
		le.add_theme_stylebox_override("focus", sb_le)
		le.add_theme_font_override("font", _get_modern_font(18))
		le.add_theme_font_size_override("font_size", 18)
		le.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))

func _create_copy_button():
	copy_ip_btn = Button.new()
	copy_ip_btn.text = "COPY"
	copy_ip_btn.visible = false
	add_child(copy_ip_btn)
	copy_ip_btn.pressed.connect(_on_copy_ip_pressed)
	
	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	add_child(status_label)

func _on_network_status_changed(msg):
	if status_label:
		status_label.text = msg
		status_label.visible = true
		status_label.anchors_preset = Control.PRESET_TOP_RIGHT
		status_label.position = ip_label.position + Vector2(0, 60)

func _on_copy_ip_pressed():
	if not ip_label: return
	var ip = ip_label.text.split(": ")[-1]
	DisplayServer.clipboard_set(ip)
	copy_ip_btn.text = tr("MENU_COPIED")
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(copy_ip_btn):
		copy_ip_btn.text = tr("MENU_COPY")

func _input(event):
	if event.is_action_pressed("ui_cancel") and visible:
		if join_page.visible or host_page.visible or Options_ui.visible:
			_show_main_page()
			get_viewport().set_input_as_handled()

func _show_main_page():
	main_page.visible = true
	join_page.visible = false
	host_page.visible = false
	Options_ui.visible = false

func _show_options():
	Options_ui.visible = true
	main_page.visible = false
	# Hide main titles to prevent bleed-through
	for child in get_children():
		if child is Label and child.text == "Pirates":
			child.visible = false

func _on_options_close():
	Options_ui.visible = false
	main_page.visible = true
	# Restore main titles
	for child in get_children():
		if child is Label and child.text == "Pirates":
			child.visible = true

func _on_join_nav_pressed():
	main_page.visible = false
	join_page.visible = true
	address_input.grab_focus()

func _on_Options_nav_pressed():
	_show_options()

func _on_upnp_completed(ip):
	ip_label.text = tr("MENU_EXTERNAL_IP") + ": " + str(ip)
	ip_label.visible = true
	if copy_ip_btn:
		copy_ip_btn.visible = true
		copy_ip_btn.anchors_preset = Control.PRESET_TOP_RIGHT
		copy_ip_btn.position = ip_label.position + Vector2(0, 30)
		copy_ip_btn.size = Vector2(80, 25)
	if address_input: address_input.text = str(ip)

func _on_host_pressed():
	main_page.visible = false
	host_page.visible = true
	seed_input.grab_focus()

func _on_start_pressed():
	network_manager.host_game()

func _on_confirm_join_pressed():
	_on_address_submitted(address_input.text)

func _on_address_submitted(text):
	network_manager.join_game(text)

func _on_quit_pressed():
	get_tree().quit()

func show_loading(visible_state: bool):
	if loading_overlay:
		loading_overlay.visible = visible_state

func get_seed_input() -> String:
	if seed_input:
		return seed_input.text
	return ""
