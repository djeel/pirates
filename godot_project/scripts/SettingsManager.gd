extends Node

signal settings_changed
signal keybinds_changed

# default values
const DEFAULT_FOV = 75.0
const DEFAULT_SENS = 0.002

var fov: float = DEFAULT_FOV
var mouse_sensitivity: float = DEFAULT_SENS

var master_volume: float = 0.8
var music_volume: float = 0.7
var sfx_volume: float = 0.9

# Keybinds to manage
var configurable_actions = [
	"move_forward", "move_backward", "move_left", "move_right",
	"jump", "sprint", "crouch", "interact", "weapon_1", "weapon_2"
]

const SAVE_PATH = "user://settings.cfg"

func _ready():
	load_settings()

func set_fov(value: float):
	if fov == value: return
	fov = value
	emit_signal("settings_changed")

func set_sensitivity(value: float):
	if mouse_sensitivity == value: return
	mouse_sensitivity = value
	emit_signal("settings_changed")

func set_volume(bus: String, value: float):
	var changed = false
	match bus:
		"Master":
			if master_volume != value: changed = true; master_volume = value
		"Music":
			if music_volume != value: changed = true; music_volume = value
		"SFX":
			if sfx_volume != value: changed = true; sfx_volume = value
	
	if not changed: return
	
	var bus_idx = AudioServer.get_bus_index(bus)
	if bus_idx != -1:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	emit_signal("settings_changed")

func save_settings():
	var config = ConfigFile.new()
	config.set_value("gameplay", "fov", fov)
	config.set_value("gameplay", "sensitivity", mouse_sensitivity)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	
	for action in configurable_actions:
		var events = InputMap.action_get_events(action)
		if events.size() > 0:
			var event = events[0]
			if event is InputEventKey:
				config.set_value("keybinds", action, "Key:" + OS.get_keycode_string(event.physical_keycode))
			elif event is InputEventMouseButton:
				config.set_value("keybinds", action, "Mouse:" + str(event.button_index))
			
	config.save(SAVE_PATH)

func load_settings():
	var config = ConfigFile.new()
	var err = config.load(SAVE_PATH)
	if err != OK: return
	
	fov = config.get_value("gameplay", "fov", DEFAULT_FOV)
	mouse_sensitivity = config.get_value("gameplay", "sensitivity", DEFAULT_SENS)
	
	master_volume = config.get_value("audio", "master", 0.8)
	music_volume = config.get_value("audio", "music", 0.7)
	sfx_volume = config.get_value("audio", "sfx", 0.9)
	
	set_volume("Master", master_volume)
	set_volume("Music", music_volume)
	set_volume("SFX", sfx_volume)
	
	for action in configurable_actions:
		var bind_str = config.get_value("keybinds", action, "")
		if bind_str == "": continue
		
		InputMap.action_erase_events(action)
		if bind_str.begins_with("Key:"):
			var key_name = bind_str.trim_prefix("Key:")
			var keycode = OS.find_keycode_from_string(key_name)
			if keycode != 0:
				var event = InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action, event)
		elif bind_str.begins_with("Mouse:"):
			var button_idx = bind_str.trim_prefix("Mouse:").to_int()
			var event = InputEventMouseButton.new()
			event.button_index = button_idx
			InputMap.action_add_event(action, event)
		# Backward compatibility for old format (just the key name)
		else:
			var keycode = OS.find_keycode_from_string(bind_str)
			if keycode != 0:
				var event = InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action, event)
	
	emit_signal("settings_changed")
	emit_signal("keybinds_changed")
