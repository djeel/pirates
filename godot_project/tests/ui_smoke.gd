extends SceneTree
## Smoke test passe 9 : etats de jeu, menus, reglages, tutoriel.
## Usage : godot --headless --path . -s tests/ui_smoke.gd
## Echec = code de sortie 1 et ligne UI FAIL.

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("UI OK ", label)
	else:
		failures += 1
		print("UI FAIL ", label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	check(scene.game_state == "menu", "demarrage sur menu principal")
	check(scene.menu_root.visible, "menu visible")
	# Tutoriel force, parcours complet des etapes.
	scene.tutorial_seen = false
	scene._start_game()
	check(scene.game_state == "tutorial", "premier lancement ouvre le tutoriel")
	for i in scene.TUTORIAL_STEPS.size():
		scene._tutorial_next()
	check(scene.game_state == "playing", "fin du tutoriel lance la partie")
	check(scene.tutorial_seen, "tutoriel marque comme vu")
	# Pause aller retour.
	scene._toggle_pause()
	check(scene.game_state == "paused" and scene.pause_root.visible, "pause affichee")
	scene._toggle_pause()
	check(scene.game_state == "playing", "reprise apres pause")
	# Reglages depuis la pause, retour a la pause.
	scene._toggle_pause()
	scene._open_settings("paused")
	check(scene.settings_root.visible, "reglages affiches")
	scene._on_quality_chosen("basse")
	check(scene.quality_name == "basse" and scene.water_subdiv == 160, "qualite basse appliquee")
	scene._on_quality_chosen("normale")
	check(scene.water_subdiv == 256, "qualite normale restauree")
	scene._on_difficulty_chosen("difficile")
	check(scene.difficulty == "difficile", "difficulte appliquee")
	scene._on_difficulty_chosen("normal")
	scene._on_music_volume(0.5)
	scene._on_sfx_volume(0.25)
	var cfg := ConfigFile.new()
	check(cfg.load(scene.SETTINGS_PATH) == OK, "reglages persistes sur disque")
	check(absf(float(cfg.get_value("audio", "musique", -1.0)) - 0.5) < 0.01,
		"volume musique relu depuis le fichier")
	scene._on_music_volume(0.8)
	scene._on_sfx_volume(0.9)
	scene._close_settings()
	check(scene.game_state == "paused" and scene.pause_root.visible, "retour reglages vers pause")
	# Objectif et marqueurs sans erreur, dans plusieurs etats de drapeau.
	scene._toggle_pause()
	var player: Dictionary = scene.ships[0]
	check(scene._objective_text(player).length() > 10, "objectif initial produit")
	scene.logic.flags[1].carrier = player.id
	check(scene._objective_text(player).contains("portes"), "objectif porteur produit")
	scene.logic.flags[1].carrier = -1
	scene._update_flag_markers(player)
	check(scene.flag_markers.size() == 2, "deux marqueurs de drapeau")
	# Retour menu puis relance.
	scene._go_menu()
	check(scene.game_state == "menu" and scene.menu_root.visible, "retour menu principal")
	scene._start_game()
	check(scene.game_state == "playing", "relance depuis le menu")
	# Quelques frames de jeu reelles.
	for i in 120:
		scene._process(1.0 / 30.0)
	check(scene.match_time > 3.0, "temps de partie avance en playing")
	# Passe web : controles tactiles et resolution dynamique.
	scene.touch_mode = true
	scene._refresh_touch_visibility()
	check(scene.touch_root.visible, "controles tactiles visibles en partie")
	scene._update_joystick(Vector2(126, 100), Vector2(126, 162))
	check(scene.joy_value.y < -0.9, "joystick pousse a fond vers le haut")
	scene._update_joystick(Vector2(300, 162), Vector2(126, 162))
	check(absf(scene.joy_value.x - 1.0) < 0.01, "joystick borne a droite")
	scene.joy_value = Vector2(0, -1)
	var pos_before: Vector3 = scene.fps.local_pos
	for i in 30:
		scene._process(1.0 / 30.0)
	check(scene.fps.local_pos.distance_to(pos_before) > 0.5,
		"joystick fait marcher le joueur sur le pont")
	scene.fps.attack()
	check(not scene.fps.pistol_loaded, "bouton tirer tire le pistolet")
	# Barre et voiles : le navire avance seulement voiles hissées.
	scene.fps.station = "helm"
	scene.ships[0].sail_amount = 1.0
	scene.ships[0].anchored = false
	var speed_before: float = scene.ships[0].speed
	for i in 90:
		scene._process(1.0 / 30.0)
	check(scene.ships[0].speed > speed_before + 1.0,
		"voiles hissées font avancer le navire")
	scene.fps.station = ""
	scene.joy_value = Vector2.ZERO
	scene.dyn_scale = 1.0
	scene.dyn_timer = 0.0
	scene.dyn_frames = 0
	for i in 61:
		scene._update_dynamic_resolution(1.0 / 30.0)
	check(scene.dyn_scale < 1.0, "resolution dynamique baisse a 30 fps")
	scene._go_menu()
	check(not scene.touch_root.visible, "controles tactiles masques au menu")
	if failures == 0:
		print("UI SMOKE OK")
		quit(0)
	else:
		print("UI SMOKE FAILURES ", failures)
		quit(1)
