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

func _ready():
	settings_manager = get_node("/root/SettingsManager")
	
	# Connect existing UI
	back_btn.pressed.connect(func(): emit_signal("close_requested"))
	fov_slider.value_changed.connect(_on_fov_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	
	# Init values
	if settings_manager:
		fov_slider.value = settings_manager.fov
		fov_value_label.text = str(int(settings_manager.fov))
		sens_slider.value = settings_manager.mouse_sensitivity
		sens_value_label.text = "%.3f" % settings_manager.mouse_sensitivity
		
		_create_keybinds()
		_create_audio_tab()

func _create_keybinds():
	# Clear existing
	for child in keybinds_container.get_children():
		child.queue_free()
		
	if not settings_manager: return
		
	for action in settings_manager.configurable_actions:
		var hbox = HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override("separation", 20)
		
		var label = Label.new()
		# Format action name: "move_forward" -> "Move Forward"
		label.text = action.replace("_", " ").capitalize()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 18)
		hbox.add_child(label)
		
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(200, 40)
		btn.toggle_mode = true
		btn.text = _get_key_text(action)
		btn.add_theme_font_size_override("font_size", 16)
		btn.pressed.connect(_on_keybind_btn_pressed.bind(btn, action))
		hbox.add_child(btn)
		
		keybinds_container.add_child(hbox)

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
	label.text = bus_name + " Volume"
	label.add_theme_font_size_override("font_size", 16)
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
			return "Mouse Button " + str(events[0].button_index)
	return "Unbound"

func _on_keybind_btn_pressed(btn: Button, action: String):
	if waiting_button != null:
		# Cancel previous wait
		waiting_button.set_pressed_no_signal(false)
		waiting_button.text = _get_key_text(waiting_for_input_action)
	
	waiting_button = btn
	waiting_for_input_action = action
	btn.text = "PRESS ANY KEY..."
	set_process_input(true)

func _input(event):
	if waiting_button == null: return
	
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		# Remap
		InputMap.action_erase_events(waiting_for_input_action)
		InputMap.action_add_event(waiting_for_input_action, event)
		
		# Update UI
		waiting_button.text = _get_event_text(event)
		waiting_button.set_pressed_no_signal(false)
		
		# Save
		if settings_manager:
			settings_manager.save_settings()
		
		# Reset
		waiting_button = null
		waiting_for_input_action = ""
		get_viewport().set_input_as_handled()

func _get_event_text(event: InputEvent) -> String:
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode)
	elif event is InputEventMouseButton:
		return "Mouse Button " + str(event.button_index)
	return "???"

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
