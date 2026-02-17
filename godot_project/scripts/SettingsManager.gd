extends Node

signal settings_changed
signal keybinds_changed

# default values
const DEFAULT_FOV = 75.0
const DEFAULT_SENS = 0.002

var fov: float = DEFAULT_FOV
var mouse_sensitivity: float = DEFAULT_SENS

# Keybinds to manage
var configurable_actions = [
	"move_forward", "move_backward", "move_left", "move_right",
	"jump", "sprint", "crouch", "interact"
]

const SAVE_PATH = "user://settings.cfg"

func _ready():
	load_settings()

func set_fov(value: float):
	fov = value
	emit_signal("settings_changed")

func set_sensitivity(value: float):
	mouse_sensitivity = value
	emit_signal("settings_changed")

func save_settings():
	var config = ConfigFile.new()
	config.set_value("gameplay", "fov", fov)
	config.set_value("gameplay", "sensitivity", mouse_sensitivity)
	
	for action in configurable_actions:
		var events = InputMap.action_get_events(action)
		if events.size() > 0:
			var key_str = OS.get_keycode_string(events[0].physical_keycode)
			config.set_value("keybinds", action, key_str)
			
	config.save(SAVE_PATH)

func load_settings():
	var config = ConfigFile.new()
	var err = config.load(SAVE_PATH)
	if err != OK: return
	
	fov = config.get_value("gameplay", "fov", DEFAULT_FOV)
	mouse_sensitivity = config.get_value("gameplay", "sensitivity", DEFAULT_SENS)
	
	for action in configurable_actions:
		var key_str = config.get_value("keybinds", action, "")
		if key_str != "":
			var keycode = OS.find_keycode_from_string(key_str)
			if keycode != 0:
				InputMap.action_erase_events(action)
				var event = InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action, event)
	
	emit_signal("settings_changed")
	emit_signal("keybinds_changed")
