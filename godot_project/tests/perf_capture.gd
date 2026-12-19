extends SceneTree
## Captures de non-regression visuelle pour la passe performance.
## Usage : PERF_CAP_DIR=/tmp/perf-avant xvfb-run godot --path .
##   --resolution 960x540 -s tests/perf_capture.gd
## Memes cadrages avant/apres : pont et echelles, ile et vegetation,
## viewmodel pistolet. Phase du jour figee, pas de temps fixes.

var out_dir := "/tmp/perf-cap"

func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir + "/" + shot_name + ".png")
	print("CAP ", shot_name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var env_dir := OS.get_environment("PERF_CAP_DIR")
	if env_dir != "":
		out_dir = env_dir
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	scene.tutorial_seen = true
	scene._start_game()
	scene.quality_name = "normale"
	scene._apply_quality_runtime()
	scene.day_phase = 0.42
	# Pont vu de la poupe : echelles de coque, stations, voiles.
	scene.fps.mode = "deck"
	scene.fps.local_pos = Vector3(0.0, 6.28, 7.6)
	scene.fps.yaw = -scene.ships[0].heading + PI
	scene.fps.pitch = -0.18
	for i in 20:
		scene._process(1.0 / 30.0)
	await shot("pont")
	# Echelle du grand mat de pres, en grimpe.
	scene.fps.mode = "climb"
	scene.fps.local_pos = Vector3(0, 7.5, 0.85)
	scene.fps.yaw = -scene.ships[0].heading + 2.6
	scene.fps.pitch = -0.25
	for i in 20:
		scene._process(1.0 / 30.0)
	await shot("echelle")
	# Ile et vegetation depuis la nage.
	scene.fps.mode = "swim"
	scene.fps.world_pos = Vector3(18, -0.4, -70)
	scene.fps.yaw = 2.8
	scene.fps.pitch = -0.05
	for i in 20:
		scene._process(1.0 / 30.0)
	await shot("ile")
	# Viewmodel pistolet sur le pont, regard vers la proue.
	scene.fps.mode = "deck"
	scene.fps.local_pos = Vector3(0.0, scene.fps.deck_y(-6.0), -6.0)
	scene.fps.yaw = -scene.ships[0].heading + 0.35
	scene.fps.pitch = -0.08
	for i in 25:
		scene._process(1.0 / 30.0)
	await shot("viewmodel")
	print("PERF_CAPTURES_OK")
	quit(0)
