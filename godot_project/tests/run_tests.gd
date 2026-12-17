extends SceneTree
func _init() -> void:
	var Logic = load("res://scripts/ctf/logic.gd")
	var bases = [Vector2(-190, 0), Vector2(190, 0)]
	var s = Logic.new(bases)
	assert(s.touch_flag(1, 0) == "pickup")
	assert(s.try_score(1, 0))
	assert(s.score[0] == 1)
	assert(s.touch_flag(2, 1) == "pickup")
	assert(s.touch_flag(1, 0) == "pickup")
	assert(not s.try_score(1, 0), "own flag away must block")
	assert(s.drop_flag(2, Vector2.ZERO))
	assert(s.touch_flag(3, 0) == "return")
	assert(s.try_score(1, 0))
	assert(absf(Logic.angle_diff(0.1, TAU - 0.1) - 0.2) < 0.0001)
	print("CTF LOGIC TESTS OK")
	quit(0)
