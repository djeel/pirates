extends Camera3D

func _process(_delta):
	# Orbit slowly
	var center = Vector3(0, 5, 0)
	var speed = 0.1
	var angle = Time.get_ticks_msec() / 1000.0 * speed
	var radius = 60.0
	
	global_position.x = center.x + cos(angle) * radius
	global_position.z = center.z + sin(angle) * radius
	look_at(center)
