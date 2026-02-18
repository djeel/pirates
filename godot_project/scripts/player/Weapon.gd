extends Node3D
class_name Weapon

signal reload_started(duration)
signal weapon_fired()

@export var weapon_name: String = ""
@export var stats: Dictionary = {}

var current_ammo: int = 1
var is_reloading: bool = false
var current_reload_id: int = 0
var reload_start_time: float = 0.0

func _ready():
	if stats.has("max_ammo"):
		current_ammo = stats.max_ammo

func try_fire() -> bool:
	if is_reloading: return false
	if current_ammo <= 0: return false
	
	current_ammo -= 1
	weapon_fired.emit()
	return true

func start_reload():
	if is_reloading: return
	if not visible: return # Cannot reload if stowed
	print("Weapon: ", weapon_name, " starting reload...")
	
	is_reloading = true
	current_reload_id += 1
	var rid = current_reload_id
	reload_start_time = Time.get_ticks_msec() / 1000.0
	
	reload_started.emit(stats.reload_delay)
	
	# Local animation (Move UP)
	var tween = create_tween()
	tween.tween_property(self, "position:y", 0.4, 0.2).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "rotation_degrees:x", -30.0, 0.2)
	
	await get_tree().create_timer(stats.reload_delay).timeout
	
	if current_reload_id == rid and visible:
		complete_reload()
	else:
		is_reloading = false # Cancel if hidden or interrupted

func complete_reload():
	current_ammo = stats.max_ammo
	is_reloading = false
	
	var tween = create_tween()
	tween.tween_property(self, "position:y", 0.0, 0.25).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "rotation_degrees:x", 0.0, 0.25)

func cancel_reload():
	is_reloading = false
	current_reload_id += 1
	# Reset position
	position.y = 0.0
	rotation_degrees.x = 0.0

func get_reload_progress() -> float:
	if not is_reloading: return 0.0
	var now = Time.get_ticks_msec() / 1000.0
	return clamp((now - reload_start_time) / stats.reload_delay, 0.0, 1.0)
