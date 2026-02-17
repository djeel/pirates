extends Control

@onready var main_page = $MainPage
@onready var join_page = $JoinPage
@onready var host_page = $HostPage
@onready var options_page = $OptionsPage
@onready var loading_overlay = $LoadingOverlay

@onready var host_btn = $MainPage/HostButton
@onready var join_btn = $MainPage/JoinButton
@onready var options_btn = $MainPage/OptionsButton
@onready var quit_btn = $MainPage/QuitButton

# Host Page
@onready var seed_input = $HostPage/VBox/SeedInput
@onready var start_btn = $HostPage/VBox/StartButton
@onready var back_host_btn = $HostPage/VBox/BackFromHost

# Join Page
@onready var address_input = $JoinPage/VBox/AddressInput
@onready var confirm_join_btn = $JoinPage/VBox/ConfirmJoin
@onready var back_join_btn = $JoinPage/VBox/BackFromJoin

# Options Page
@onready var fov_slider = $OptionsPage/VBox/FOVSlider
@onready var sens_slider = $OptionsPage/VBox/SensSlider
@onready var close_options_btn = $OptionsPage/VBox/CloseOptions

@onready var ip_label = $IPLabel

var network_manager

func _ready():
	network_manager = get_node("/root/Main/NetworkManager")
	
	# Main Page
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_nav_pressed)
	options_btn.pressed.connect(_on_options_nav_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)
	
	# Host Page
	start_btn.pressed.connect(_on_start_pressed)
	back_host_btn.pressed.connect(_show_main_page)
	
	# Join Page
	confirm_join_btn.pressed.connect(_on_confirm_join_pressed)
	back_join_btn.pressed.connect(_show_main_page)
	address_input.text_submitted.connect(_on_address_submitted)
	
	# Options Page
	close_options_btn.pressed.connect(_show_main_page)
	fov_slider.value_changed.connect(_on_fov_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	
	network_manager.upnp_completed.connect(_on_upnp_completed)
	
	_show_main_page()

func _show_main_page():
	main_page.visible = true
	join_page.visible = false
	host_page.visible = false
	options_page.visible = false

func _on_join_nav_pressed():
	main_page.visible = false
	join_page.visible = true
	address_input.grab_focus()

func _on_options_nav_pressed():
	main_page.visible = false
	options_page.visible = true

func _on_upnp_completed(ip):
	ip_label.text = "External IP: " + str(ip)
	ip_label.visible = true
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

# --- Settings Logic ---

func _on_fov_changed(_val):
	pass

func _on_sens_changed(_val):
	pass
