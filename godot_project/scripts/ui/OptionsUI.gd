extends Control

# Panels
@onready var gameplay_panel = %GameplaySettings
@onready var controls_panel = %ControlsSettings
@onready var audio_panel = %AudioSettings

# Gameplay Settings
@onready var lang_option = $BackgroundPanel/ContentArea/GameplaySettings/Grid/LangOption
@onready var fov_slider = $BackgroundPanel/ContentArea/GameplaySettings/Grid/HBoxFOV/FOVSlider
@onready var fov_value_label = $BackgroundPanel/ContentArea/GameplaySettings/Grid/HBoxFOV/FOVValue
@onready var sens_slider = $BackgroundPanel/ContentArea/GameplaySettings/Grid/HBoxSens/SensSlider
@onready var sens_value_label = $BackgroundPanel/ContentArea/GameplaySettings/Grid/HBoxSens/SensValue

# Controls Settings
@onready var keybinds_container = $BackgroundPanel/ContentArea/ControlsSettings/KeybindsScroll/KeybindsContainer

# Audio Settings
@onready var master_slider = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxMaster/MasterSlider
@onready var master_value = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxMaster/MasterValue
@onready var music_slider = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxMusic/MusicSlider
@onready var music_value = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxMusic/MusicValue
@onready var sfx_slider = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxSFX/SFXSlider
@onready var sfx_value = $BackgroundPanel/ContentArea/AudioSettings/Grid/HBoxSFX/SFXValue

var waiting_for_input_action: String = ""
var waiting_button: Button = null
var settings_manager: Node = null

# Language map: ID -> Code
var languages = {
	0: "en",
	1: "fr",
	2: "es"
}

func _ready():
	settings_manager = get_node_or_null("/root/SettingsManager")
	
	_setup_language_options()
	
	# Settings Connections
	lang_option.item_selected.connect(_on_lang_selected)
	fov_slider.value_changed.connect(_on_fov_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	
	master_slider.value_changed.connect(_on_volume_changed.bind("Master", master_value))
	music_slider.value_changed.connect(_on_volume_changed.bind("Music", music_value))
	sfx_slider.value_changed.connect(_on_volume_changed.bind("SFX", sfx_value))
	
	# Default State
	show_panel("Gameplay")
	
	# Initialization
	if settings_manager:
		_load_current_settings()
		_create_keybinds()

func _setup_language_options():
	lang_option.clear()
	lang_option.add_item("English", 0)
	lang_option.add_item("Français", 1)
	lang_option.add_item("Español", 2)

# Called by Parent Menu (Main/Pause)
func show_panel(panel_name: String):
	gameplay_panel.visible = (panel_name == "Gameplay")
	controls_panel.visible = (panel_name == "Controls")
	audio_panel.visible = (panel_name == "Audio")

func _load_current_settings():
	if not settings_manager: return
	
	# Gameplay
	var current_lang = settings_manager.language
	for id in languages:
		if languages[id] == current_lang:
			lang_option.selected = id
			break
			
	fov_slider.value = settings_manager.fov
	fov_value_label.text = str(settings_manager.fov)
	
	sens_slider.value = settings_manager.mouse_sensitivity
	sens_value_label.text = str(settings_manager.mouse_sensitivity)
	
	# Audio
	master_slider.value = settings_manager.master_volume
	master_value.text = "%d%%" % (settings_manager.master_volume * 100)
	
	music_slider.value = settings_manager.music_volume
	music_value.text = "%d%%" % (settings_manager.music_volume * 100)
	
	sfx_slider.value = settings_manager.sfx_volume
	sfx_value.text = "%d%%" % (settings_manager.sfx_volume * 100)

func _on_lang_selected(index):
	var code = languages.get(index, "en")
	if settings_manager:
		settings_manager.set_language(code)
		# Refresh keybind text in case of translation changes?
		# Re-create keybinds to update labels
		_create_keybinds()

func _on_fov_changed(value):
	fov_value_label.text = str(value)
	if settings_manager:
		settings_manager.set_fov(value)

func _on_sens_changed(value):
	sens_value_label.text = str(value)
	if settings_manager:
		settings_manager.set_sensitivity(value)

func _on_volume_changed(value, bus_name, label_node):
	label_node.text = "%d%%" % (value * 100)
	if settings_manager:
		settings_manager.set_volume(bus_name, value)

func _create_keybinds():
	# Clear existing
	for child in keybinds_container.get_children():
		child.queue_free()
		
	if not settings_manager: return
		
	for action in settings_manager.configurable_actions:
		var hbox = HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override("separation", 20)
		
		# Action Label
		var label = Label.new()
		label.text = tr("INPUT_" + action.to_upper())
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(label)
		
		# Bind Button
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(250, 45) # Larger button
		btn.toggle_mode = true
		btn.text = _get_key_text(action)
		btn.pressed.connect(_on_keybind_btn_pressed.bind(btn, action))
		hbox.add_child(btn)
		
		keybinds_container.add_child(hbox)

func _get_key_text(action_name: String) -> String:
	var events = InputMap.action_get_events(action_name)
	if events.size() > 0:
		var event = events[0]
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
		elif event is InputEventMouseButton:
			return "Mouse Btn " + str(event.button_index)
	return "None"

func _on_keybind_btn_pressed(btn: Button, action: String):
	if waiting_button:
		waiting_button.button_pressed = false
		waiting_button.text = _get_key_text(waiting_for_input_action)
	
	if btn.button_pressed:
		waiting_button = btn
		waiting_for_input_action = action
		btn.text = "Press any key..."
		set_process_input(true)
	else:
		waiting_button = null
		waiting_for_input_action = ""
		set_process_input(false)

func _input(event):
	if waiting_for_input_action != "" and waiting_button:
		if event is InputEventKey or event is InputEventMouseButton:
			if event.is_pressed():
				_remap_action(waiting_for_input_action, event)
				get_viewport().set_input_as_handled()

func _remap_action(action: String, event: InputEvent):
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)
	
	waiting_button.text = _get_key_text(action)
	waiting_button.button_pressed = false
	waiting_button = null
	waiting_for_input_action = ""
	
	if settings_manager:
		settings_manager.save_settings()
