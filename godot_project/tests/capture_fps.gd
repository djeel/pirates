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
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	for i in 60:
		scene._process(1.0/30.0)
	await shot("fps_pont")
	# Barre
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(3.15), 3.15)
	scene.fps.station = "helm"
	scene.fps.yaw = -scene.ships[0].heading
	scene.fps.pitch = -0.12
	scene.ships[0].sail_amount = 1.0
	scene.ships[0].anchored = false
	for i in 90:
		scene._process(1.0/30.0)
	await shot("fps_barre")
	# Ile a pied
	scene.fps.station = ""
	scene.fps.mode = "world"
	scene.fps.world_pos = Vector3(13, scene.fps.ground_height(Vector2(13, 0)), 0)
	scene.fps.yaw = PI / 2.0
	scene.fps.pitch = -0.08
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fps_ile")
	# Canon
	scene.fps.mode = "deck"
	scene.fps.deck_ship = 0
	scene.fps.local_pos = Vector3(1.15, scene.fps.deck_y(0.0), 0.0)
	scene.fps.station = "cannon"
	scene.fps.cannon_side = 1.0
	scene.fps.yaw = -scene.ships[0].heading / 2.0
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fps_canon")
	print("FPS_TEST_OK hp=", scene.fps.hp, " mode=", scene.fps.mode)
	quit(0)
