extends SceneTree
## Captures du cycle 270 s au même cadrage : t = 0, 60, 135, 200, 245 s
## depuis le départ matin (phase 0,08). Regard vers l'ouest depuis le
## pont : le soleil entre dans le cadre l'après-midi et se couche
## face caméra, étoiles et lanternes la nuit.
## Usage : xvfb-run godot --path . --resolution 1280x720 -s tests/capture_cycle.gd
## Sortie : ~/workspace/pirates-fps/captures/cycle/cycle_tNNN.png

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var dir := OS.get_environment("HOME") + "/workspace/pirates-fps/captures/cycle"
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
	scene.ships[0].anchored = true
	scene.ships[0].sail_amount = 0.0
	if scene.hud_layer:
		scene.hud_layer.visible = false
	# Point de vue fixe en mer ouverte, regard ouest-sud-ouest :
	# rochers marins et île au loin, soleil couchant face caméra.
	scene.fps.mode = "world"
	scene.fps.station = ""
	scene.fps.world_pos = Vector3(-58.0, 7.0, 18.0)
	for t in [0, 60, 135, 200, 245]:
		scene.day_phase = fposmod(0.08 + float(t) / 270.0, 1.0)
		scene.time = 12.0
		scene.fps.yaw = 2.16
		scene.fps.pitch = 0.03
		scene.fps.world_pos = Vector3(-58.0, 7.0, 18.0)
		scene._update_sky(0.0)
		for i in 6:
			scene._process(0.0)
		print("CYCLE_CAP t=", t, " phase=", snappedf(scene.day_phase, 0.003),
			" nuit=", snappedf(scene.night_factor, 0.01),
			" soleil_y=", snappedf(scene.sun_dir.y, 0.01))
		await shot("cycle_t%03d" % t)
	print("CYCLE_CAPTURE_OK")
	quit(0)
