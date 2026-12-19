extends SceneTree
## Captures lumiere au meme cadrage : matin, midi, soir, avant et apres.
## Usage : xvfb-run godot --path . --resolution 1280x720 \
##   -s tests/capture_lumiere.gd -- avant
## Sortie : ~/workspace/pirates-fps/captures/lumiere/<avant|apres>_*.png

var suffix := "avant"

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var dir := OS.get_environment("HOME") \
		+ "/workspace/pirates-fps/captures/lumiere"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/" + name + ".png")
	print("CAP ", name, " ", img.get_size())

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		suffix = str(args[0])
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	if scene.hud_layer:
		scene.hud_layer.visible = false
	# Cadrage fixe : camera monde en mer, face a la grande ile du
	# nord (0, -95). Eau au premier plan, plage, palmiers, rochers,
	# herbe et ciel dans le cadre, soleil qui traverse le champ.
	scene.fps.mode = "world"
	if scene.fps.hand_anchor:
		scene.fps.hand_anchor.visible = false
	scene.fps.station = ""
	for ship in scene.ships:
		ship.anchored = true
		ship.sail_amount = 0.0
	for cfg in [["matin", 0.12], ["midi", 0.30], ["soir", 0.82]]:
		scene.day_phase = float(cfg[1])
		scene.time = 12.0
		scene.fps.world_pos = Vector3(38.0, 8.0, -40.0)
		scene.fps.yaw = 0.61
		scene.fps.pitch = -0.08
		scene._update_sky(0.0)
		for i in 12:
			scene._process(0.0)
		scene.set_process(false)
		if scene.fps.hand_anchor:
			scene.fps.hand_anchor.visible = false
		print("LUMIERE_CAP ", suffix, " ", cfg[0],
			" phase=", snappedf(scene.day_phase, 0.001),
			" soleil=", scene.sun_light.light_color,
			" energie=", snappedf(scene.sun_light.light_energy, 0.01),
			" ambient=", scene.env_ref.ambient_light_color,
			" fog=", scene.env_ref.fog_light_color)
		await shot(suffix + "_" + str(cfg[0]))
		scene.set_process(true)
	print("LUMIERE_CAPTURE_OK ", suffix)
	quit(0)
