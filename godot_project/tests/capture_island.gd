extends SceneTree
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.5).timeout
	scene._start_game()
	for i in 30:
		scene._process(1.0/30.0)
	# Ile centrale (0,0) r=15 : vue rapprochee du dessus
	scene.game_state = "paused"
	scene.cam.position = Vector3(28, 22, 28)
	scene.cam.look_at(Vector3(0, 4, 0), Vector3.UP)
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OS.get_environment("HOME") + "/workspace/pirates-fps/captures/ile_avant.png")
	print("CAP ile ", img.get_size())
	quit(0)
