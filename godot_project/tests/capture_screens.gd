extends SceneTree

func shot(name: String) -> void:
	await create_timer(0.6).timeout
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("/tmp/cap9_" + name + ".png")
	print("CAP ", name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.5).timeout
	for i in 90:
		scene._process(1.0 / 30.0)
	await shot("menu")
	scene._show_tutorial()
	await shot("tutoriel")
	scene._tutorial_done()
	for i in 240:
		scene._process(1.0 / 30.0)
	await shot("jeu")
	scene._toggle_pause()
	await shot("pause")
	scene._open_settings("paused")
	await shot("reglages")
	scene._close_settings()
	scene._toggle_pause()
	scene.logic.score = [3, 1]
	scene.logic.winner = 0
	scene.end_label.text = "Victoire des violets !"
	scene.end_stats_label.text = "Score 3 : 1 · bataille de 4 min 12 s · difficulté normal\nTes bordées : 18 · impacts : 21 (39 %) · navires coulés par toi : 2"
	scene.end_panel.visible = true
	scene.game_state = "ended"
	for i in 60:
		scene._process(1.0 / 30.0)
	await shot("fin")
	quit(0)
