extends Node3D
## Ambient Audio — procedural ocean waves and wind

var wave_player: AudioStreamPlayer3D
var wind_player: AudioStreamPlayer

var wave_generator: AudioStreamGenerator
var wind_generator: AudioStreamGenerator

var wave_playback: AudioStreamGeneratorPlayback
var wind_playback: AudioStreamGeneratorPlayback

# Wave parameters
var wave_phase: float = 0.0
var wave_cycle: float = 0.0
const WAVE_SAMPLE_RATE = 22050.0

# Wind parameters
var wind_phase: float = 0.0
var wind_rng = RandomNumberGenerator.new()
var wind_last_noise: float = 0.0

func _ready():
	wind_rng.seed = 12345
	
	# --- Wave Audio ---
	wave_generator = AudioStreamGenerator.new()
	wave_generator.mix_rate = WAVE_SAMPLE_RATE
	wave_generator.buffer_length = 0.5
	
	wave_player = AudioStreamPlayer3D.new()
	wave_player.stream = wave_generator
	wave_player.volume_db = 0.0 # Gain handled by 3D attenuation
	wave_player.unit_size = 20.0
	wave_player.max_distance = 200.0
	wave_player.bus = "Master"
	add_child(wave_player)
	wave_player.play()
	
	# --- Wind Audio ---
	wind_generator = AudioStreamGenerator.new()
	wind_generator.mix_rate = WAVE_SAMPLE_RATE
	wind_generator.buffer_length = 0.5
	
	wind_player = AudioStreamPlayer.new() # Wind stays head-locked (2D)
	wind_player.stream = wind_generator
	wind_player.volume_db = -14.0
	wind_player.bus = "Master"
	add_child(wind_player)
	wind_player.play()
	
	# Get playbacks after play
	await get_tree().process_frame
	wave_playback = wave_player.get_stream_playback()
	wind_playback = wind_player.get_stream_playback()

func _process(_delta):
	if wave_playback:
		_fill_wave_buffer()
	if wind_playback:
		_fill_wind_buffer()
	
	# Adjust wave volume based on player proximity to water
	_adjust_volume()

func _fill_wave_buffer():
	var frames_available = wave_playback.get_frames_available()
	if frames_available <= 0:
		return
	
	for i in range(frames_available):
		wave_phase += 1.0 / WAVE_SAMPLE_RATE
		wave_cycle += 1.0 / WAVE_SAMPLE_RATE
		
		# Slow rolling wave (main)
		var wave1 = sin(wave_phase * TAU * 0.15) * 0.3
		# Medium wave
		var wave2 = sin(wave_phase * TAU * 0.4 + 0.5) * 0.15
		# Beach wash (periodic crescendo)
		var wash_envelope = (1.0 + sin(wave_cycle * TAU * 0.08)) * 0.5
		# White noise for wash
		var noise = (wind_rng.randf() * 2.0 - 1.0) * 0.15 * wash_envelope
		
		var sample = (wave1 + wave2 + noise) * 0.35
		wave_playback.push_frame(Vector2(sample, sample))

func _fill_wind_buffer():
	var frames_available = wind_playback.get_frames_available()
	if frames_available <= 0:
		return
	
	for i in range(frames_available):
		wind_phase += 1.0 / WAVE_SAMPLE_RATE
		
		# Filtered noise for wind
		var raw_noise = wind_rng.randf() * 2.0 - 1.0
		# Simple low-pass filter
		wind_last_noise = wind_last_noise * 0.97 + raw_noise * 0.03
		
		# Slow intensity modulation
		var intensity = (1.0 + sin(wind_phase * TAU * 0.05)) * 0.5
		intensity *= (1.0 + sin(wind_phase * TAU * 0.02 + 1.0)) * 0.5
		
		var sample = wind_last_noise * intensity * 0.4
		wind_playback.push_frame(Vector2(sample, sample))

func _adjust_volume():
	var player = get_node_or_null("/root/Main/Player")
	if not player:
		return
	
	var height = player.global_position.y
	
	# Waves volume is now naturally 3D, but we can still modulate wind
	# wind_player stays 2D
	var wind_volume = lerp(-16.0, -12.0, clamp(height / 8.0, 0.0, 1.0))
	wind_player.volume_db = wind_volume
