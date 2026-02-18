extends Control

@onready var resume_btn = $Layout/Sidebar/VBox/NavButtons/ResumeBtn
@onready var options_btn = $Layout/Sidebar/VBox/NavButtons/OptionsBtn
@onready var disconnect_btn = $Layout/Sidebar/VBox/NavButtons/DisconnectBtn
@onready var quit_btn = $Layout/Sidebar/VBox/NavButtons/QuitBtn

@onready var status_msg = $Layout/ContentArea/StatusMsg
@onready var options_ui = $Layout/ContentArea/OptionsUI

var network_manager

func _ready():
	visible = false
	network_manager = get_node("/root/Main/NetworkManager")
	
	resume_btn.pressed.connect(_on_resume_pressed)
	options_btn.pressed.connect(_on_options_pressed)
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	quit_btn.pressed.connect(func(): get_tree().quit())
	
	if options_ui:
		options_ui.close_requested.connect(_on_options_close)

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		if visible:
			# If options are open, close them first
			if options_ui.visible:
				_on_options_close()
			else:
				_on_resume_pressed()
		else:
			# Check if we can pause
			# prevent pausing if Main Menu is visible
			var main_menu = get_node_or_null("/root/Main/NetworkManager/CanvasLayer/MainMenu")
			if main_menu and main_menu.visible:
				return
				
			if get_tree().current_scene.name == "Main" or multiplayer.has_multiplayer_peer():
				show_menu()

func show_menu():
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Only pause local tree if not networking or if we want to stop physics locally
	# Usually in MP we don't pause the tree, but let's follow user preference:
	# get_tree().paused = true 
	
	_on_options_close() # Reset view

func _on_resume_pressed():
	visible = false
	if multiplayer.has_multiplayer_peer():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# get_tree().paused = false

func _on_options_pressed():
	status_msg.visible = false
	options_ui.visible = true

func _on_options_close():
	options_ui.visible = false
	status_msg.visible = true

func _on_disconnect_pressed():
	_on_resume_pressed()
	network_manager._disconnect_game()
