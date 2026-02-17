extends Node
## MusicManager — Handles cross-fading between tracks

var exploration_player: AudioStreamPlayer
var night_player: AudioStreamPlayer

var current_track: String = ""

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	exploration_player = AudioStreamPlayer.new()
	exploration_player.stream = load("res://assets/music/Caribbean Tidewatch.mp3")
	exploration_player.bus = "Music"
	exploration_player.volume_db = -80
	add_child(exploration_player)
	
	night_player = AudioStreamPlayer.new()
	night_player.stream = load("res://assets/music/Tide of Lanterns.mp3")
	night_player.bus = "Music"
	night_player.volume_db = -80
	add_child(night_player)
	
	# Start in menu state
	play_track("night") # Using night theme as a calm menu theme for now

func play_track(track_name: String):
	if current_track == track_name: return
	current_track = track_name
	
	var target_exp = -15.0 if track_name == "exploration" else -80.0
	var target_night = -15.0 if track_name == "night" else -80.0
	
	if track_name == "exploration" and not exploration_player.playing: exploration_player.play()
	if track_name == "night" and not night_player.playing: night_player.play()
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(exploration_player, "volume_db", target_exp, 2.0)
	tween.tween_property(night_player, "volume_db", target_night, 2.0)

func _process(_delta):
	# Optional: Sync with day/night cycle if game is started
	var main = get_node_or_null("/root/Main")
	if not main: return
	
	var net = main.get_node_or_null("NetworkManager")
	if not net: return
	
	# If in menu (MainPage visible), keep night/menu music
	var menu = net.get_node_or_null("CanvasLayer/MainMenu")
	if menu and menu.visible:
		play_track("night")
		return
		
	# If game started, follow the clock
	var day_night = main.get_node_or_null("DayNightCycle")
	if day_night:
		var t = day_night.time_of_day
		if t > 0.25 and t < 0.75:
			play_track("exploration")
		else:
			play_track("night")
