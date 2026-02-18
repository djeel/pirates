extends Control

@onready var content_views = {
	"Play": $Layout/ContentArea/Content/PlayView,
	"Options": $Layout/ContentArea/Content/OptionsUI
}
@onready var welcome_msg = $Layout/ContentArea/Content/WelcomeMsg

# Sidebar Navs
@onready var main_nav = $Layout/Sidebar/VBox/MainNav
@onready var options_nav = $Layout/Sidebar/VBox/OptionsNav

# Main Nav Buttons
@onready var play_btn = $Layout/Sidebar/VBox/MainNav/PlayBtn
@onready var options_btn = $Layout/Sidebar/VBox/MainNav/OptionsBtn
@onready var quit_btn = $Layout/Sidebar/VBox/MainNav/QuitBtn

# Options Nav Buttons
@onready var opt_gameplay_btn = $Layout/Sidebar/VBox/OptionsNav/GameplayBtn
@onready var opt_controls_btn = $Layout/Sidebar/VBox/OptionsNav/ControlsBtn
@onready var opt_audio_btn = $Layout/Sidebar/VBox/OptionsNav/AudioBtn
@onready var opt_back_btn = $Layout/Sidebar/VBox/OptionsNav/BackBtn

# Play View Inputs (Paths updated due to restyle)
@onready var host_seed_input = $Layout/ContentArea/Content/PlayView/HBox/HostPanel/Margin/VBox/SeedInput
@onready var start_host_btn = $Layout/ContentArea/Content/PlayView/HBox/HostPanel/Margin/VBox/StartHostBtn
@onready var join_address_input = $Layout/ContentArea/Content/PlayView/HBox/JoinPanel/Margin/VBox/AddressInput
@onready var join_btn = $Layout/ContentArea/Content/PlayView/HBox/JoinPanel/Margin/VBox/JoinBtn

@onready var loading_overlay = $LoadingOverlay

var network_manager

func _ready():
	network_manager = get_node("/root/Main/NetworkManager")
	
	# Main Nav Connections
	play_btn.pressed.connect(_on_play_pressed)
	options_btn.pressed.connect(_on_options_pressed)
	quit_btn.pressed.connect(func(): get_tree().quit())
	
	# UI Sounds
	var ui_sounds = get_node_or_null("/root/UISoundManager")
	if ui_sounds:
		ui_sounds.auto_attach_buttons(self)
	
	# Options Nav Connections
	opt_gameplay_btn.pressed.connect(_on_opt_category_pressed.bind("Gameplay", opt_gameplay_btn))
	opt_controls_btn.pressed.connect(_on_opt_category_pressed.bind("Controls", opt_controls_btn))
	opt_audio_btn.pressed.connect(_on_opt_category_pressed.bind("Audio", opt_audio_btn))
	opt_back_btn.pressed.connect(_on_opt_back_pressed)
	
	# Action Connections
	start_host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	join_address_input.text_submitted.connect(_on_join_submitted)
	
	# Default State
	_show_main_nav()
	_on_play_pressed() # Default view

func _show_main_nav():
	main_nav.visible = true
	options_nav.visible = false
	
	# Update active state of button based on view? 
	# For now just ensure sidebar state is correct.

func _on_play_pressed():
	_show_main_nav()
	_set_content_view("Play")
	# Highlight Play button?
	play_btn.grab_focus()

func _on_options_pressed():
	# Switch Sidebar to Options Mode
	main_nav.visible = false
	options_nav.visible = true
	
	# Show Options Content
	_set_content_view("Options")
	
	# Default category
	_on_opt_category_pressed("Gameplay", opt_gameplay_btn)
	opt_gameplay_btn.grab_focus()

func _on_opt_category_pressed(category: String, btn: Button):
	# Update Options Content
	content_views["Options"].show_panel(category)
	
	# Update Button States
	opt_gameplay_btn.set_pressed_no_signal(btn == opt_gameplay_btn)
	opt_controls_btn.set_pressed_no_signal(btn == opt_controls_btn)
	opt_audio_btn.set_pressed_no_signal(btn == opt_audio_btn)

func _on_opt_back_pressed():
	# Return to Main Nav
	_show_main_nav()
	# Go back to Welcome or Play? Let's go to Play default
	_on_play_pressed()

func _set_content_view(view_name: String):
	welcome_msg.visible = false
	for k in content_views:
		content_views[k].visible = (k == view_name)

func _on_host_pressed():
	network_manager.host_game()
	
func _on_join_pressed():
	_on_join_submitted(join_address_input.text)

func _on_join_submitted(text):
	if text.strip_edges().is_empty():
		return
	network_manager.join_game(text)

func show_loading(visible_state: bool):
	if loading_overlay:
		loading_overlay.visible = visible_state

func get_seed_input() -> String:
	if host_seed_input:
		return host_seed_input.text
	return ""

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		# If options are open, back to main nav
		if options_nav.visible:
			_on_opt_back_pressed()
