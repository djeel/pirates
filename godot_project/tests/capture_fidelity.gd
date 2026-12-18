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
	for i in 30:
		scene._process(1.0/30.0)
	await shot("fidelite_menu")
	scene._open_settings("menu")
	for i in 5:
		scene._process(1.0/30.0)
	await shot("fidelite_options")
	scene._close_settings()
	scene.tutorial_seen = true
	scene._start_game()
	scene.fps.local_pos = Vector3(0.8, scene.fps.deck_y(-4.5), -4.5)
	scene.fps.yaw = -scene.ships[0].heading + 0.5
	scene.fps.pitch = -0.06
	for i in 30:
		scene._process(1.0/30.0)
	await shot("fidelite_pistolet")
	scene.fps.equip("sniper")
	scene.fps.swap_t = 0.0
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fidelite_sniper")
	scene.fps.item_raised = true
	for i in 40:
		scene._process(1.0/30.0)
	await shot("fidelite_lunette")
	scene.fps.item_raised = false
	scene.fps.equip("spyglass")
	scene.fps.swap_t = 0.0
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fidelite_longuevue")
	scene.fps.wheel._show_wheel()
	scene.fps.wheel.anim_progress = 1.0
	scene.fps.wheel.hovered_index = 5
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fidelite_roue")
	scene.fps.wheel._hide_wheel()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	scene.fps.equip("lantern")
	scene.fps.swap_t = 0.0
	scene.fps.lantern_on = true
	scene.fps._sync_lantern()
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fidelite_lanterne")
	scene.fps.equip("fruit")
	scene.fps.swap_t = 0.0
	for i in 10:
		scene._process(1.0/30.0)
	await shot("fidelite_banane")
	print("FIDELITY_CAPTURES_OK")
	quit(0)
