extends Control

@onready var main_panel = $VBox
@onready var Options_ui = $OptionsUI

@onready var resume_btn = $VBox/ResumeButton
@onready var disconnect_btn = $VBox/DisconnectButton
@onready var settings_btn = $VBox/SettingsButton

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
	
	resume_btn.pressed.connect(_on_resume_pressed)
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	
	Options_ui.close_requested.connect(_show_main_panel)
	
	_setup_extreme_layout()
	visible = false

func _setup_extreme_layout():
	# Title removed (Minimalist)
	var btns = [resume_btn, settings_btn, disconnect_btn]
	for i in range(btns.size()):
		var btn = btns[i]
		if not btn: continue
		btn.size = Vector2(300, 50)
		btn.position = Vector2(80, 320 + i * 85)
		if btn.get_parent() != main_panel:
			btn.reparent(main_panel)
	
	_apply_extreme_styling()

func _draw():
	if not visible: return
	var win_size = get_viewport_rect().size
	var w = win_size.x * sidebar_width_ratio
	var pts = PackedVector2Array([
		Vector2(0, 0),
		Vector2(w, 0),
		Vector2(w - 150, win_size.y),
		Vector2(0, win_size.y)
	])
	# Dark background removed

func _process(_delta):
	if visible:
		queue_redraw()

func _setup_background_blur():
	pass # Blur removed

func _apply_extreme_styling():
	var buttons = [resume_btn, disconnect_btn, settings_btn]
	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(1, 1, 1, 0.02)
	sb_hover.border_width_left = 4
	sb_hover.border_color = Color(0.2, 0.9, 0.9, 0.8)
	sb_hover.content_margin_left = 15
	
	for btn in buttons:
		if not btn: continue
		# Reset styles
		btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		btn.alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_override("font", _get_modern_font(24))
		btn.add_theme_font_size_override("font_size", 24)
		btn.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 0.8))
		btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
		
		# Indicator
		var indicator = ColorRect.new()
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicator.color = Color(0.2, 0.9, 0.9, 1)
		indicator.size = Vector2(4, 30)
		indicator.position = Vector2(-15, 10) # Offset
		indicator.scale = Vector2(1, 0)
		indicator.pivot_offset = Vector2(0, 15)
		btn.add_child(indicator)
		
		btn.mouse_entered.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(btn, "modulate", Color(1, 1, 1, 1), 0.1)
			t.tween_property(indicator, "scale:y", 1.0, 0.15).set_trans(Tween.TRANS_BACK)
		)
		btn.mouse_exited.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(btn, "modulate", Color(0.8, 0.8, 0.8, 1), 0.2)
			t.tween_property(indicator, "scale:y", 0.0, 0.15)
		)

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		if visible:
			_on_resume_pressed()
		else:
			var main_menu = get_node_or_null("/root/Main/NetworkManager/CanvasLayer/MainMenu")
			if main_menu and main_menu.visible:
				return
			if multiplayer.has_multiplayer_peer():
				show_menu()

func show_menu():
	_show_main_panel()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false

func _show_main_panel():
	main_panel.visible = true
	Options_ui.visible = false

func _on_resume_pressed():
	visible = false
	if multiplayer.has_multiplayer_peer():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_disconnect_pressed():
	visible = false
	network_manager._disconnect_game()

func _on_settings_pressed():
	main_panel.visible = false
	Options_ui.visible = true
