extends Node

var wind_player: AudioStreamPlayer
var waves_player: AudioStreamPlayer

var underwater_player: AudioStreamPlayer

var current_state: String = "menu" # "menu" or "game"

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Create players
	wind_player = _create_player("res://assets/sounds/ambiance/wind.mp3")
	waves_player = _create_player("res://assets/sounds/ambiance/waves.mp3")
	underwater_player = _create_player("res://assets/sounds/ambiance/underwater.mp3")

func _create_player(path: String) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	var stream = load(path)
	if stream:
		p.stream = stream
	else:
		print("AmbianceManager: Failed to load ", path)
		return null
	
	p.bus = "SFX" # Or maybe Music? Let's use SFX for broader control
	p.volume_db = -80.0
	add_child(p)
	return p

func _process(delta):
	# Update State
	var main = get_node_or_null("/root/Main")
	if not main:
		current_state = "menu"
	else:
		var net = main.get_node_or_null("NetworkManager")
		var menu = net.get_node_or_null("CanvasLayer/MainMenu") if net else null
		if menu and menu.visible:
			current_state = "menu"
		else:
			current_state = "game"
	
	# Target Volumes
	var target_wind = -80.0
	var target_waves = -80.0
	var target_underwater = -80.0
	
	if current_state == "game":
		var player = get_tree().get_first_node_in_group("player")
		var cam_y = 10.0 # Default high
		if player:
			# Check Camera position specifically for underwater check
			var cam = player.get_node_or_null("Camera3D")
			if cam: cam_y = cam.global_position.y
			else: cam_y = player.global_position.y + 1.5
		
		if cam_y < 0.0:
			# UNDERWATER
			target_underwater = -10.0
			target_wind = -80.0
			target_waves = -40.0 # Muffled waves
		else:
			# ABOVE WATER
			target_underwater = -80.0
			
			# Base volumes
			target_wind = -25.0
			target_waves = -15.0
			
			# Modulate Waves by height
			# Sea level ~0. High altitude > 20.
			# Fade out waves as we go up
			var height_factor = clamp(1.0 - (cam_y / 30.0), 0.0, 1.0)
			target_waves = lerp(-80.0, -15.0, height_factor)
			
			# Modulate Wind by height (louder high up)
			var wind_boost = clamp(cam_y / 50.0, 0.0, 1.0)
			target_wind = lerp(-25.0, -15.0, wind_boost)
	
	# Apply lerp
	_update_player(wind_player, target_wind, delta)
	_update_player(waves_player, target_waves, delta)
	_update_player(underwater_player, target_underwater, delta)

func _update_player(p: AudioStreamPlayer, target_vol: float, delta: float):
	if p and p.stream:
		if not p.playing and target_vol > -70: p.play()
		p.volume_db = lerp(p.volume_db, target_vol, delta * 2.0)
