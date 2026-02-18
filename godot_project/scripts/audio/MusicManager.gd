extends Node
## MusicManager — Handles cross-fading between tracks

var menu_player: AudioStreamPlayer
var day_player: AudioStreamPlayer
var night_player: AudioStreamPlayer
var dawn_player: AudioStreamPlayer

var current_track: String = ""

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	menu_player = _create_player("res://assets/music/Tide of Lanterns.mp3")
	day_player = _create_player("res://assets/music/Caribbean Tidewatch.mp3")
	night_player = _create_player("res://assets/music/Harbor Lantern Glow.mp3")
	dawn_player = _create_player("res://assets/music/Tide of Quiet Sails.mp3")
	
	# Start with menu track
	play_track("menu")

func _create_player(path: String) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	var stream = load(path)
	if stream:
		p.stream = stream
	else:
		# Important for export: FileAccess might fail, but load() handles remapping
		print("MusicManager: Failed to load track at ", path)
	p.bus = "Music"
	p.volume_db = -80
	add_child(p)
	return p

func play_track(track_name: String):
	if current_track == track_name: return
	current_track = track_name
	
	print("MusicManager: Switching to ", track_name)
	
	var players = {
		"menu": menu_player,
		"day": day_player,
		"night": night_player,
		"dawn": dawn_player
	}
	
	var tween = create_tween().set_parallel(true)
	for key in players:
		var p = players[key]
		var target_vol = -15.0 if key == track_name else -80.0
		
		if key == track_name and not p.playing:
			p.play()
			
		tween.tween_property(p, "volume_db", target_vol, 3.0)
	
	# After fade out, we could stop the other players, but keeping them at -80 is safer for loops

func _process(_delta):
	var main = get_node_or_null("/root/Main")
	
	# 1. MENU STATE
	if not main:
		play_track("menu")
		return
		
	var net = main.get_node_or_null("NetworkManager")
	var menu = net.get_node_or_null("CanvasLayer/MainMenu") if net else null
	if menu and menu.visible:
		play_track("menu")
		return
		
	# 2. GAME STATE (Time of day)
	var day_night = main.get_node_or_null("DayNightCycle")
	if day_night:
		var t = day_night.time_of_day
		
		if t > 0.22 and t < 0.28: # Dawn
			play_track("dawn")
		elif t >= 0.28 and t < 0.72: # Day
			play_track("day")
		elif t >= 0.72 and t < 0.78: # Dusk/Quiet period
			play_track("dawn")
		else: # Night
			play_track("night")
	else:
		# Fallback to day if no cycle found
		play_track("day")
