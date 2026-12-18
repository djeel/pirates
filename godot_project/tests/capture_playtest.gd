extends SceneTree
func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OS.get_environment("HOME") + "/workspace/pirates-fps/captures/" + name + ".png")
	print("CAP ", name, " ", img.get_size())
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	for i in 20:
		scene._process(1.0/30.0)
	await shot("playtest_menu")
	scene.tutorial_seen = true
	scene._start_game()
	# Matin, midi, soir : meme cadrage pont vers ile et eau.
	for phase_name in [["matin", 0.24], ["midi", 0.42], ["soir", 0.86]]:
		scene.day_phase = phase_name[1]
		scene.fps.mode = "deck"
		scene.fps.local_pos = Vector3(0.0, scene.fps.deck_y(-6.0), -6.0)
		scene.fps.yaw = -scene.ships[0].heading + 0.35
		scene.fps.pitch = -0.08
		for i in 25:
			scene._process(1.0/30.0)
		await shot("playtest_" + phase_name[0])
	scene.day_phase = 0.30
	# Pont agrandi vu de la poupe.
	scene.fps.local_pos = Vector3(0.0, 6.28, 7.6)
	scene.fps.yaw = -scene.ships[0].heading + PI
	scene.fps.pitch = -0.18
	for i in 20:
		scene._process(1.0/30.0)
	await shot("playtest_pont")
	# Echelle du mat, en grimpe.
	scene.fps.mode = "climb"
	scene.fps.local_pos = Vector3(0, 7.5, 0.85)
	scene.fps.yaw = -scene.ships[0].heading + 2.6
	scene.fps.pitch = -0.25
	for i in 20:
		scene._process(1.0/30.0)
	await shot("playtest_mat")
	# Nage pres d'une ile, terrain et rochers.
	scene.fps.mode = "swim"
	scene.fps.world_pos = Vector3(18, -0.4, -70)
	scene.fps.yaw = 2.8
	scene.fps.pitch = -0.05
	for i in 20:
		scene._process(1.0/30.0)
	await shot("playtest_nage")
	# Pause et options design system.
	scene._toggle_pause()
	for i in 10:
		scene._process(1.0/30.0)
	await shot("playtest_pause")
	scene._open_settings("paused")
	for i in 10:
		scene._process(1.0/30.0)
	await shot("playtest_options")
	print("PLAYTEST_CAPTURES_OK")
	quit(0)
