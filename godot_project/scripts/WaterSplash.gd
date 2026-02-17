extends GPUParticles3D

func _ready():
	emitting = true
	# Give it extra time for all particles to fade out
	var timer = get_tree().create_timer(lifetime * 1.5)
	timer.timeout.connect(queue_free)
