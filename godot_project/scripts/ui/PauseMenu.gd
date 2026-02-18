extends Control

# Nav Containers
@onready var pause_nav = $Layout/Sidebar/VBox/PauseNav
@onready var options_nav = $Layout/Sidebar/VBox/OptionsNav

# Pause Nav Buttons
@onready var resume_btn = $Layout/Sidebar/VBox/PauseNav/ResumeBtn
@onready var options_btn = $Layout/Sidebar/VBox/PauseNav/OptionsBtn
@onready var disconnect_btn = $Layout/Sidebar/VBox/PauseNav/DisconnectBtn
@onready var quit_btn = $Layout/Sidebar/VBox/PauseNav/QuitBtn

# Options Nav Buttons
@onready var opt_gameplay_btn = $Layout/Sidebar/VBox/OptionsNav/GameplayBtn
@onready var opt_controls_btn = $Layout/Sidebar/VBox/OptionsNav/ControlsBtn
@onready var opt_audio_btn = $Layout/Sidebar/VBox/OptionsNav/AudioBtn
@onready var opt_back_btn = $Layout/Sidebar/VBox/OptionsNav/BackBtn

@onready var status_msg = $Layout/ContentArea/StatusMsg
@onready var options_ui = $Layout/ContentArea/OptionsUI

var network_manager

func _ready():
	visible = false
	network_manager = get_node("/root/Main/NetworkManager")
	
	# Pause Connections
	resume_btn.pressed.connect(_on_resume_pressed)
	options_btn.pressed.connect(_on_options_pressed)
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	quit_btn.pressed.connect(func(): get_tree().quit())
	
	# UI Sounds
	var ui_sounds = get_node_or_null("/root/UISoundManager")
	if ui_sounds:
		ui_sounds.auto_attach_buttons(self)
	
	# Options Connections
	opt_gameplay_btn.pressed.connect(_on_opt_category_pressed.bind("Gameplay", opt_gameplay_btn))
	opt_controls_btn.pressed.connect(_on_opt_category_pressed.bind("Controls", opt_controls_btn))
	opt_audio_btn.pressed.connect(_on_opt_category_pressed.bind("Audio", opt_audio_btn))
	opt_back_btn.pressed.connect(_on_opt_back_pressed)
	
	_show_pause_nav()

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		if visible:
			# If options are open, back to pause nav
			if options_nav.visible:
				_on_opt_back_pressed()
			else:
				_on_resume_pressed()
		else:
			# Check if we can pause
			var main_menu = get_node_or_null("/root/Main/NetworkManager/CanvasLayer/MainMenu")
			if main_menu and main_menu.visible:
				return
				
			if get_tree().current_scene.name == "Main" or multiplayer.has_multiplayer_peer():
				show_menu()

func show_menu():
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_pause_nav()

func _show_pause_nav():
	pause_nav.visible = true
	options_nav.visible = false
	options_ui.visible = false
	status_msg.visible = true
	
	resume_btn.grab_focus()

func _on_resume_pressed():
	visible = false
	if multiplayer.has_multiplayer_peer():
		# Delay capture slightly to allow UI events (click release) to process
		get_tree().create_timer(0.05).timeout.connect(func():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		)

func _on_options_pressed():
	pause_nav.visible = false
	options_nav.visible = true
	status_msg.visible = false
	options_ui.visible = true
	
	# Default category
	_on_opt_category_pressed("Gameplay", opt_gameplay_btn)
	opt_gameplay_btn.grab_focus()

func _on_opt_category_pressed(category: String, btn: Button):
	options_ui.show_panel(category)
	
	opt_gameplay_btn.set_pressed_no_signal(btn == opt_gameplay_btn)
	opt_controls_btn.set_pressed_no_signal(btn == opt_controls_btn)
	opt_audio_btn.set_pressed_no_signal(btn == opt_audio_btn)

func _on_opt_back_pressed():
	_show_pause_nav()

func _on_disconnect_pressed():
	# Do not call _on_resume_pressed() to avoid queuing the mouse capture!
	visible = false
	network_manager._disconnect_game()
