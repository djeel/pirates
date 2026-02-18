extends Control

@onready var content_views = {
	"Play": $Layout/ContentArea/Content/PlayView,
	"Options": $Layout/ContentArea/Content/OptionsUI
}
@onready var welcome_msg = $Layout/ContentArea/Content/WelcomeMsg

@onready var play_btn = $Layout/Sidebar/VBox/NavButtons/PlayBtn
@onready var options_btn = $Layout/Sidebar/VBox/NavButtons/OptionsBtn
@onready var quit_btn = $Layout/Sidebar/VBox/NavButtons/QuitBtn

# Play View Inputs
@onready var host_seed_input = $Layout/ContentArea/Content/PlayView/HBox/HostPanel/SeedInput
@onready var start_host_btn = $Layout/ContentArea/Content/PlayView/HBox/HostPanel/StartHostBtn
@onready var join_address_input = $Layout/ContentArea/Content/PlayView/HBox/JoinPanel/AddressInput
@onready var join_btn = $Layout/ContentArea/Content/PlayView/HBox/JoinPanel/JoinBtn

@onready var loading_overlay = $LoadingOverlay

var network_manager

func _ready():
	network_manager = get_node("/root/Main/NetworkManager")
	
	# Nav Connections
	play_btn.pressed.connect(_show_view.bind("Play"))
	options_btn.pressed.connect(_show_view.bind("Options"))
	quit_btn.pressed.connect(func(): get_tree().quit())
	
	# Action Connections
	start_host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	join_address_input.text_submitted.connect(_on_join_submitted)
	
	# Default State
	_show_view("Play") # Start on Play view by default

func _show_view(view_name: String):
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
