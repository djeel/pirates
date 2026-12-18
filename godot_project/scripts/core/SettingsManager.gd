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
var fullscreen: bool = false
var language: String = "en"

# Keybinds to manage
var configurable_actions = [
	"move_forward", "move_backward", "move_left", "move_right",
	"jump", "sprint", "crouch", "interact", "item_wheel", "weapon_1", "weapon_2"
]

const SAVE_PATH = "user://settings.cfg"

# Default Keybinds
var default_keybinds = {
	"move_forward": [KEY_W, KEY_UP],
	"move_backward": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"crouch": [KEY_CTRL],
	"interact": [KEY_F],
	"weapon_1": [KEY_1],
	"weapon_2": [KEY_2],
	"inventory": [KEY_I],
	"item_wheel": [KEY_TAB]
}

func reset_keybinds():
	for action in default_keybinds.keys():
		InputMap.action_erase_events(action)
		for key in default_keybinds[action]:
			var event = InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	
	save_settings()
	emit_signal("keybinds_changed")
	print("SettingsManager: Controls reset to default.")

func _ready():
	_ensure_actions()
	_setup_ui_inputs()
	load_settings()

# Restauration fidélité : les actions d'origine avaient disparu de
# project.godot. On les recrée avec les touches par défaut d'origine
# (physiques, donc ZQSD sur clavier AZERTY) si elles sont absentes.
func _ensure_actions():
	for action in default_keybinds.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		if InputMap.action_get_events(action).is_empty():
			for key in default_keybinds[action]:
				var event = InputEventKey.new()
				event.physical_keycode = key
				InputMap.action_add_event(action, event)

func _setup_ui_inputs():
	# Add WASD to UI navigation (Double Keybind for Menus)
	_add_input_to_map("ui_up", KEY_W)
	_add_input_to_map("ui_down", KEY_S)
	_add_input_to_map("ui_left", KEY_A)
	_add_input_to_map("ui_right", KEY_D)

func _add_input_to_map(action: String, key: int):
	if not InputMap.has_action(action): return
	
	# Check if already exists to avoid duplicates
	var events = InputMap.action_get_events(action)
	for e in events:
		if e is InputEventKey and e.physical_keycode == key:
			return
			
	var event = InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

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

func set_fullscreen(enabled: bool):
	if fullscreen == enabled: return
	fullscreen = enabled
	_apply_fullscreen()
	emit_signal("settings_changed")

func _apply_fullscreen():
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func save_settings():
	var config = ConfigFile.new()
	config.set_value("gameplay", "fov", fov)
	config.set_value("gameplay", "sensitivity", mouse_sensitivity)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("gameplay", "language", language)
	
	for action in configurable_actions:
		var events = InputMap.action_get_events(action)
		var bind_list = []
		for event in events:
			if event is InputEventKey:
				bind_list.append("Key:" + OS.get_keycode_string(event.physical_keycode))
			elif event is InputEventMouseButton:
				bind_list.append("Mouse:" + str(event.button_index))
		
		config.set_value("keybinds", action, ";".join(bind_list))
			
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
	
	fullscreen = config.get_value("display", "fullscreen", false)
	_apply_fullscreen()
	
	for action in configurable_actions:
		var bind_str = config.get_value("keybinds", action, "")
		# If user defined empty, we keep empty. If missing (null), we might default?
		# But get_value returns "" as default. If "" literally means unbound, fine.
		if bind_str == "": continue
		
		InputMap.action_erase_events(action)
		var binds = bind_str.split(";")
		
		for bind in binds:
			if bind.begins_with("Key:"):
				var key_name = bind.trim_prefix("Key:")
				var keycode = OS.find_keycode_from_string(key_name)
				if keycode != 0:
					var event = InputEventKey.new()
					event.physical_keycode = keycode
					InputMap.action_add_event(action, event)
			elif bind.begins_with("Mouse:"):
				var button_idx = bind.trim_prefix("Mouse:").to_int()
				var event = InputEventMouseButton.new()
				event.button_index = button_idx
				InputMap.action_add_event(action, event)
			# Backward compatibility
			elif bind != "": # Single legacy key
				var keycode = OS.find_keycode_from_string(bind)
				if keycode != 0:
					var event = InputEventKey.new()
					event.physical_keycode = keycode
					InputMap.action_add_event(action, event)
	
	
	var lang = config.get_value("gameplay", "language", "en")
	set_language(lang)
	
	emit_signal("settings_changed")
	emit_signal("keybinds_changed")

func set_language(lang_code: String):
	if lang_code == language: return
	language = lang_code
	TranslationServer.set_locale(language)
	emit_signal("settings_changed")
