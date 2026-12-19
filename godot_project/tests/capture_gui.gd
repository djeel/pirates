extends SceneTree
## Captures HUD epure, meme cadrage avant et apres : repos (aucun
## contexte), contexte (degats, prompt, banniere, message), tactile,
## options jeu. Usage sous Xvfb :
## GUI_CAPTURE_OUT=/tmp/gui-avant xvfb-run -a godot --path . \
##   --resolution 1280x720 -s tests/capture_gui.gd

var out := "/tmp/gui-captures"

func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + shot_name + ".png")
	print("CAP ", shot_name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var env_out := OS.get_environment("GUI_CAPTURE_OUT")
	if env_out != "":
		out = env_out
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	# Cadrage fixe : pont, regard decale pour mettre le marqueur de
	# drapeau ennemi au bord de l'ecran.
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(-1.0), -1.0)
	scene.fps.yaw = -scene.ships[0].heading + 0.85
	scene.fps.pitch = -0.04
	# Repos : 8 s de simulation, tous les fondu contextuels expires.
	for i in 240:
		scene._process(1.0 / 30.0)
	scene.fps._update_hud()
	await shot("01-repos")
	# Contexte : degats recents, arme changee, barre tenue, capture.
	scene.logic.score = [1, 0]
	scene.fps.hp = 62.0
	scene.fps.health_hide_t = 5.0
	scene.fps.equip("sniper")
	scene.fps.station = "helm"
	scene._show_msg("Capture pour les violets ! 1 : 0")
	if scene.has_method("_show_hud_banner"):
		scene._show_hud_banner(4.5)
	for i in 12:
		scene._process(1.0 / 30.0)
	scene.fps._update_hud()
	await shot("02-contexte")
	# Tactile au repos : boutons seuls, transparence d'attente.
	scene.fps.station = ""
	scene.fps.hp = 100.0
	scene.fps.health_hide_t = 0.0
	scene.touch_mode = true
	scene._refresh_touch_visibility()
	for i in 200:
		scene._process(1.0 / 30.0)
	scene.fps._update_hud()
	await shot("03-tactile")
	scene.touch_mode = false
	scene._refresh_touch_visibility()
	scene._open_settings("menu")
	scene._show_settings_panel("jeu")
	await shot("04-options-jeu")
	quit(0)
