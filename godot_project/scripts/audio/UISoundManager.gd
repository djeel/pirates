extends Node

var switch_sound: AudioStream
var open_sound: AudioStream

var switch_player: AudioStreamPlayer
var open_player: AudioStreamPlayer

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	switch_sound = load("res://assets/sounds/ui/switch.mp3")
	open_sound = load("res://assets/sounds/ui/open.mp3")
	
	switch_player = AudioStreamPlayer.new()
	switch_player.stream = switch_sound
	switch_player.bus = "SFX"
	switch_player.volume_db = -5.0 # Slight reduction
	add_child(switch_player)
	
	open_player = AudioStreamPlayer.new()
	open_player.stream = open_sound
	open_player.bus = "SFX"
	add_child(open_player)

func play_switch():
	if switch_sound:
		switch_player.play()

func play_open():
	if open_sound:
		open_player.play()

func auto_attach_buttons(root_node: Node):
	# Recursive function to find all buttons
	if root_node is Button:
		_connect_button(root_node)
	
	for child in root_node.get_children():
		auto_attach_buttons(child)

func _connect_button(btn: Button):
	if not btn.is_connected("mouse_entered", play_switch):
		btn.mouse_entered.connect(play_switch)
	if not btn.is_connected("focus_entered", play_switch):
		btn.focus_entered.connect(play_switch)
	if not btn.is_connected("pressed", play_open):
		btn.pressed.connect(play_open)
