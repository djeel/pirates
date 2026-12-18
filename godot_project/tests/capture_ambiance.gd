extends SceneTree
## Captures ambiance au meme cadrage : matin, midi, soir.
## Usage : xvfb-run godot --path . --resolution 1280x720 -s tests/capture_ambiance.gd
## Sortie : ~/workspace/pirates-ambiance-captures/ambiance_*.png

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var dir := OS.get_environment("HOME") + "/workspace/pirates-ambiance-captures"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/" + name + ".png")
	print("CAP ", name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	# Cadrage fixe : pont du navire joueur, regard vers l'est et
	# l'ile centrale, eau au premier plan, ciel en haut du cadre.
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(3.15), 3.15)
	scene.fps.station = "helm"
	scene.ships[0].anchored = true
	scene.ships[0].sail_amount = 0.0
	for cfg in [["ambiance_matin", 0.12], ["ambiance_midi", 0.30],
			["ambiance_soir", 0.82]]:
		scene.day_phase = float(cfg[1])
		scene.time = 12.0
		scene.fps.yaw = -scene.ships[0].heading
		scene.fps.pitch = -0.06
		for i in 12:
			scene._process(0.0)
		await shot(str(cfg[0]))
	print("AMBIANCE_CAPTURE_OK")
	quit(0)
