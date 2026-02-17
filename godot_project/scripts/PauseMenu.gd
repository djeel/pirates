extends Control

@onready var main_panel = $Panel
@onready var options_page = $OptionsPage

@onready var resume_btn = $Panel/VBox/ResumeButton
@onready var disconnect_btn = $Panel/VBox/DisconnectButton
@onready var settings_btn = $Panel/VBox/SettingsButton

# Options UI
@onready var fov_slider = $OptionsPage/VBox/FOVSlider
@onready var sens_slider = $OptionsPage/VBox/SensSlider
@onready var close_options_btn = $OptionsPage/VBox/CloseOptions

var network_manager

func _ready():
	network_manager = get_node("/root/Main/NetworkManager")
	
	resume_btn.pressed.connect(_on_resume_pressed)
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	
	close_options_btn.pressed.connect(_show_main_panel)
	
	visible = false

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		if visible:
			_on_resume_pressed()
		else:
			# Only show if in-game (connected)
			if multiplayer.has_multiplayer_peer():
				show_menu()

func show_menu():
	_show_main_panel()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false # Don't actually pause network game, just show menu

func _show_main_panel():
	main_panel.visible = true
	options_page.visible = false

func _on_resume_pressed():
	visible = false
	if multiplayer.has_multiplayer_peer():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_disconnect_pressed():
	visible = false
	network_manager._disconnect_game()

func _on_settings_pressed():
	main_panel.visible = false
	options_page.visible = true
