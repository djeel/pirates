extends Control

signal close_requested

@onready var fov_slider = $VBox/TabContainer/Gameplay/Margin/Grid/HBoxFOV/FOVSlider
@onready var fov_value_label = $VBox/TabContainer/Gameplay/Margin/Grid/HBoxFOV/FOVValue
@onready var sens_slider = $VBox/TabContainer/Gameplay/Margin/Grid/HBoxSens/SensSlider
@onready var sens_value_label = $VBox/TabContainer/Gameplay/Margin/Grid/HBoxSens/SensValue
@onready var keybinds_container = $VBox/TabContainer/Controls/Margin/KeybindsScroll/KeybindsContainer
@onready var back_btn = $VBox/CloseOptions

var waiting_for_input_action: String = ""
var waiting_button: Button = null
var settings_manager: Node = null
var mouse_parallax: Vector2 = Vector2.ZERO
var sidebar_width_ratio: float = 0.35

func _get_modern_font(_size: int) -> Font:
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Sans-Serif", "Inter", "Roboto", "Segoe UI"])
	font.generate_mipmaps = true
	return font

func _ready():
	settings_manager = get_node("/root/SettingsManager")
	
	back_btn.pressed.connect(func(): emit_signal("close_requested"))
	fov_slider.value_changed.connect(_on_fov_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	
	if settings_manager:
		fov_slider.value = settings_manager.fov
		fov_value_label.text = str(int(settings_manager.fov))
		sens_slider.value = settings_manager.mouse_sensitivity
		sens_value_label.text = "%.3f" % settings_manager.mouse_sensitivity
		
		_create_keybinds()
		_create_audio_tab()
		_add_fullscreen_toggle()
	
	_setup_extreme_layout()

func _setup_extreme_layout():
	var vbox = $VBox
	vbox.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	vbox.offset_left = 80
	vbox.offset_right = 530 # 80 + 450
	vbox.offset_top = 50
	vbox.offset_bottom = -50
	
	# Title removed (Minimalist)
	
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

func _apply_extreme_styling():
	var tabs = $VBox/TabContainer
	if tabs:
		var sb_panel = StyleBoxFlat.new()
		sb_panel.bg_color = Color(1, 1, 1, 0.01)
		sb_panel.border_width_top = 1
		sb_panel.border_color = Color(1, 1, 1, 0.05)
		tabs.add_theme_stylebox_override("panel", sb_panel)
		tabs.add_theme_font_override("font", _get_modern_font(16))
		
	# Style Back Button
	var sb_back = StyleBoxFlat.new()
	sb_back.bg_color = Color(1, 1, 1, 0.02)
	sb_back.border_width_left = 3
	sb_back.border_color = Color(0.2, 0.9, 0.9, 0.5)
	sb_back.content_margin_left = 15
	back_btn.add_theme_stylebox_override("normal", sb_back)
	back_btn.alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT

func _add_fullscreen_toggle():
	var grid = $VBox/TabContainer/Gameplay/Margin/Grid
	if not grid: return
	
	var label = Label.new()
	label.text = tr("OPT_FULLSCREEN")
	label.add_theme_font_override("font", _get_modern_font(16))
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	grid.add_child(label)
	
	var check = CheckBox.new()
	check.text = tr("OPT_ENABLED")
	check.button_pressed = settings_manager.fullscreen
	check.toggled.connect(func(enabled):
		settings_manager.set_fullscreen(enabled)
		settings_manager.save_settings()
	)
	grid.add_child(check)

func _create_keybinds():
	for child in keybinds_container.get_children():
		child.queue_free()
		
	if not settings_manager: return
		
	for action in settings_manager.configurable_actions:
		var hbox = HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override("separation", 20)
		
		var label = Label.new()
		label.text = tr("INPUT_" + action.to_upper())
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		hbox.add_child(label)
		
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(200, 35)
		btn.toggle_mode = true
		btn.text = _get_key_text(action)
		btn.add_theme_font_size_override("font_size", 14)
		
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.05)
		sb.border_width_bottom = 1
		sb.border_color = Color(1, 1, 1, 0.1)
		btn.add_theme_stylebox_override("normal", sb)
		
		btn.pressed.connect(_on_keybind_btn_pressed.bind(btn, action))
		hbox.add_child(btn)
		
		keybinds_container.add_child(hbox)
		
	# Reset Button
	var reset_hbox = HBoxContainer.new()
	reset_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	reset_hbox.add_theme_constant_override("margin_top", 20)
	keybinds_container.add_child(reset_hbox)
	
	var reset_btn = Button.new()
	reset_btn.text = tr("OPT_RESET_DEFAULT")
	reset_btn.custom_minimum_size = Vector2(250, 45)
	
	var sb_reset = StyleBoxFlat.new()
	sb_reset.bg_color = Color(0.8, 0.2, 0.2, 0.2)
	sb_reset.border_width_bottom = 2
	sb_reset.border_color = Color(0.8, 0.2, 0.2, 0.4)
	reset_btn.add_theme_stylebox_override("normal", sb_reset)
	
	reset_btn.pressed.connect(func():
		if settings_manager:
			settings_manager.reset_keybinds()
			_create_keybinds() # Refresh list
	)
	reset_hbox.add_child(reset_btn)

func _create_audio_tab():
	var tab_container = $VBox/TabContainer
	if not tab_container: return
	
	var audio_vbox = VBoxContainer.new()
	audio_vbox.name = "Audio"
	audio_vbox.add_theme_constant_override("separation", 25)
	tab_container.add_child(audio_vbox)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 40)
	audio_vbox.add_child(margin)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 30)
	margin.add_child(grid)
	
	_add_volume_slider(grid, "Master", settings_manager.master_volume)
	_add_volume_slider(grid, "Music", settings_manager.music_volume)
	_add_volume_slider(grid, "SFX", settings_manager.sfx_volume)

func _add_volume_slider(grid: GridContainer, bus_name: String, initial_val: float):
	var label = Label.new()
	label.text = tr("OPT_VOL_" + bus_name.to_upper())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	grid.add_child(label)
	
	var hbox = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 15)
	grid.add_child(hbox)
	
	var slider = HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = initial_val
	hbox.add_child(slider)
	
	var val_label = Label.new()
	val_label.custom_minimum_size = Vector2(40, 0)
	val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_label.text = str(int(initial_val * 100)) + "%"
	val_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	hbox.add_child(val_label)
	
	slider.value_changed.connect(func(val):
		val_label.text = str(int(val * 100)) + "%"
		if settings_manager:
			settings_manager.set_volume(bus_name, val)
			settings_manager.save_settings()
	)

func _get_key_text(action: String) -> String:
	var events = InputMap.action_get_events(action)
	if events.size() > 0:
		if events[0] is InputEventKey:
			return OS.get_keycode_string(events[0].physical_keycode)
		elif events[0] is InputEventMouseButton:
			return "M" + str(events[0].button_index)
	return "--"

func _on_keybind_btn_pressed(btn: Button, action: String):
	if waiting_button != null:
		waiting_button.set_pressed_no_signal(false)
		waiting_button.text = _get_key_text(waiting_for_input_action)
	
	waiting_button = btn
	waiting_for_input_action = action
	btn.text = tr("OPT_WAITING")
	set_process_input(true)

func _input(event):
	if waiting_button == null: return
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		InputMap.action_erase_events(waiting_for_input_action)
		InputMap.action_add_event(waiting_for_input_action, event)
		waiting_button.text = _get_event_text(event)
		waiting_button.set_pressed_no_signal(false)
		if settings_manager: settings_manager.save_settings()
		waiting_button = null
		waiting_for_input_action = ""
		get_viewport().set_input_as_handled()

func _get_event_text(event: InputEvent) -> String:
	if event is InputEventKey: return OS.get_keycode_string(event.physical_keycode)
	elif event is InputEventMouseButton: return "M" + str(event.button_index)
	return "??"

func _on_fov_changed(val):
	fov_value_label.text = str(int(val))
	if settings_manager:
		settings_manager.set_fov(val)
		settings_manager.save_settings()

func _on_sens_changed(val):
	sens_value_label.text = "%.3f" % val
	if settings_manager:
		settings_manager.set_sensitivity(val)
		settings_manager.save_settings()
