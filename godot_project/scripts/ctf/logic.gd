class_name CtfLogic
extends RefCounted
## Pure capture-the-flag rules, unit tested headless.

const WIN_SCORE := 3
var score := [0, 0]
var winner := -1
# flags[home] = {carrier:int(-1 none), pos:Vector2, dropped:bool}
var flags: Array = []
var bases: Array = []

func _init(base_positions: Array) -> void:
	bases = base_positions
	for i in 2:
		flags.append({"carrier": -1, "pos": bases[i], "dropped": false})

func touch_flag(ship_id: int, team: int) -> String:
	for home in 2:
		var f: Dictionary = flags[home]
		if f.carrier != -1:
			continue
		if home != team:
			f.carrier = ship_id
			f.dropped = false
			return "pickup"
		if f.dropped:
			f.pos = bases[home]
			f.dropped = false
			return "return"
	return ""

func drop_flag(ship_id: int, pos: Vector2) -> bool:
	for home in 2:
		var f: Dictionary = flags[home]
		if f.carrier == ship_id:
			f.carrier = -1
			f.dropped = true
			f.pos = pos
			return true
	return false

func try_score(ship_id: int, team: int) -> bool:
	var enemy: Dictionary = flags[1 - team]
	if enemy.carrier != ship_id:
		return false
	var own: Dictionary = flags[team]
	if own.carrier != -1 or own.dropped:
		return false
	enemy.carrier = -1
	enemy.dropped = false
	enemy.pos = bases[1 - team]
	score[team] += 1
	if score[team] >= WIN_SCORE:
		winner = team
	return true

static func angle_diff(a: float, b: float) -> float:
	var d := fmod(a - b, TAU)
	if d > PI: d -= TAU
	if d < -PI: d += TAU
	return d
