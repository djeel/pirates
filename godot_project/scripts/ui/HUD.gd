extends CanvasLayer

@onready var health_bar = $Control/TopLeft/HealthBar
@onready var ammo_label = $Control/TopLeft/AmmoLabel
@onready var time_label = $Control/TopRight/TimeLabel
@onready var coord_label = $Control/TopRight/CoordLabel
@onready var interaction_label = $Control/InteractionLabel
@onready var crosshair = $Control/Crosshair

var player: CharacterBody3D = null
var day_night: Node3D = null

const INTERACT_DISTANCE = 6.0
var health_hide_timer: float = 0.0

func _ready():
	visible = true
	# Wait for player
	_find_player()

func _find_player():
	player = get_node_or_null("/root/Main/Player")
	if player:
		if not player.health_changed.is_connected(_on_player_health_changed):
			player.health_changed.connect(_on_player_health_changed)
	
	day_night = get_node_or_null("/root/Main/DayNightCycle")

func _process(delta):
	if not player:
		_find_player()
		return
	
	_update_coords()
	_update_time()
	_update_interaction()
	_update_health_and_ammo(delta)

func _update_coords():
	var pos = player.global_position
	coord_label.text = "%d, %d" % [int(pos.x), int(pos.z)]

func _update_time():
	if not day_night: return
	var t = day_night.time_of_day
	var hours = int(t * 24.0)
	var minutes = int(fmod(t * 24.0 * 60.0, 60.0))
	time_label.text = "%02d:%02d" % [hours, minutes]

func _update_interaction():
	if not player: return
	
	var raft = get_node_or_null("/root/Main/Raft")
	if not raft:
		interaction_label.text = ""
		return
	
	var dist = player.global_position.distance_to(raft.global_position)
	if player.is_piloting:
		interaction_label.text = tr("INTERACT_DISMOUNT_RAFT")
	elif dist <= INTERACT_DISTANCE:
		interaction_label.text = tr("INTERACT_MOUNT_RAFT")
	else:
		interaction_label.text = ""

func _update_health_and_ammo(delta):
	# Health Bar Logic
	health_bar.value = player.health
	
	if health_hide_timer > 0:
		health_hide_timer -= delta
		health_bar.modulate.a = lerp(health_bar.modulate.a, 1.0, delta * 5.0)
	else:
		if player.health > 99:
			health_bar.modulate.a = lerp(health_bar.modulate.a, 0.0, delta * 2.0)
		else:
			health_bar.modulate.a = lerp(health_bar.modulate.a, 1.0, delta * 5.0)
	
	# Ammo
	var w_name = player.weapon_slots[player.active_slot]
	var w_instance = player.weapon_instances.get(w_name)
	if w_instance:
		ammo_label.text = str(w_instance.current_ammo) + " / ∞"
		ammo_label.visible = true
	else:
		ammo_label.visible = false

func _on_player_health_changed(_new_health):
	health_hide_timer = 5.0
