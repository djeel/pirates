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
	check(scene.quality_name == "basse" and scene.water_subdiv == 128, "qualite basse appliquee")
	scene._on_quality_chosen("normale")
	check(scene.water_subdiv == 192, "qualite normale restauree")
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
	scene.fps.equip("pistol")
	scene.fps.swap_t = 0.0
	scene.fps.attack()
	check(scene.fps.ammo.pistol == 0, "bouton tirer tire le pistolet d'origine")
	# Fidelite premiere version : armes, objets, roue, banane.
	check(WeaponStats.WEAPONS.pistol.damage == 50.0
		and WeaponStats.WEAPONS.sniper.name == "Eye of Reach",
		"stats d'armes d'origine chargees")
	scene.fps.equip("sniper")
	scene.fps.swap_t = 0.0
	check(scene.fps.equipped == "sniper", "Eye of Reach equipe en touche 2")
	scene.fps.hp = 50.0
	var fruits_before: int = scene.fps.fruit_count
	scene.fps.equip("fruit")
	scene.fps._use_fruit()
	check(scene.fps.hp == 90.0 and scene.fps.fruit_count == fruits_before - 1,
		"banane d'origine soigne 40 PV")
	scene.fps.refill_ammo()
	check(scene.fps.ammo.pistol == 1 and scene.fps.ammo.sniper == 1,
		"caisse de munitions refait les deux armes")
	check(scene.fps.wheel != null and scene.fps.wheel.items.size() == 6,
		"roue d'objets d'origine presente, 6 objets")
	scene.fps.equip("spyglass")
	check(scene.fps.view_nodes.has("spyglass")
		and scene.fps.view_nodes.has("compass")
		and scene.fps.view_nodes.has("lantern")
		and scene.fps.view_nodes.has("map")
		and scene.fps.view_nodes.has("bucket"),
		"objets en main d'origine construits")
	scene.fps.equip("pistol")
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
	scene.dyn_good_windows = 0
	for i in 38:
		scene._update_dynamic_resolution(1.0 / 30.0)
	check(scene.dyn_scale == 0.85, "resolution dynamique baisse a 30 fps")
	scene.fps.equip("pistol")
	scene.fps.cycle_weapon()
	check(scene.fps.equipped == "sniper", "bouton ARME tactile cycle les armes")
	scene.fps.cycle_weapon()
	check(scene.fps.equipped == "saber", "bouton ARME tactile atteint le sabre")
	scene.fps.equip("pistol")
	# Playtest 23h31 : collisions, audio spatial, echelle, canon, nage.
	check(scene.colliders.size() > 200, "colliders arbres rochers forts presents")
	var c0: Dictionary = scene.colliders[0]
	var inside := Vector3(c0.pos.x, float(c0.get("bottom", 0.0)) + 0.1, c0.pos.y)
	var pushed: Vector3 = scene.resolve_colliders(inside)
	check(Vector2(pushed.x, pushed.z).distance_to(c0.pos) >= float(c0.r),
		"collision pousse le joueur hors d'un arbre ou rocher")
	check(scene.wave_emitters.size() >= 12
		and scene.wave_emitters[0] is AudioStreamPlayer3D
		and scene.wave_emitters[0].max_distance > 0.0,
		"vagues spatialisees AudioStreamPlayer3D")
	check(scene.fps.deck_half_width(0.0) > 3.4, "pont agrandi en largeur")
	scene.fps.mode = "climb"
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(0.85), 0.85)
	scene.fps._move_player(0.1)
	check(scene.fps.mode == "climb", "mode grimpe au mat actif")
	scene.fps.mode = "deck"
	scene.fps.station = "cannon"
	scene.fps.station_ship = 0
	scene.fps.cannon_side = 1.0
	scene.fps.cannon_gz = 0.0
	scene.fps.yaw = 0.0
	scene.fps.pitch = 0.35
	scene.fps.launch_from_cannon()
	check(scene.fps.mode == "fly" and scene.fps.fly_vel.length() > 30.0,
		"canon humain propulse le joueur")
	scene.fps.mode = "swim"
	scene.fps.world_pos = Vector3(30, -0.5, 30)
	scene.fps.breath = 12.0
	scene.fps._move_player(0.1)
	check(scene.fps.mode == "swim", "nage active en pleine mer")
	# Equipages, navmesh de fort et drapeau symetrique.
	check(scene.fps.crew.size() == 18, "18 bots a pied, pont et forts")
	check(scene.fps.nav_polygon_count >= 150,
		"navmesh Recast de fort en cellules avec trous")
	for team in 2:
		var gate_from: Vector3 = scene.fps.fort_local_to_world(
			team, Vector2(7.4, 0))
		var gate_to: Vector3 = scene.fps.fort_local_to_world(
			team, Vector2(12.5, -5.5))
		var gate_path: PackedVector3Array = scene.fps.nav_path(
			gate_from, gate_to)
		check(gate_path.size() > 4
			and gate_path[gate_path.size() - 1].distance_to(gate_to) < 1.0,
			"chemin Recast drapeau vers porte, equipe %d" % team)
		var flag_node := scene.flag_nodes[team] as Node3D
		var expected_x: float = scene.bases[team].x \
			+ (10.0 if team == 0 else -10.0)
		check(absf(flag_node.position.x - expected_x) < 0.1,
			"mat de drapeau symetrique, equipe %d" % team)
	var min_clear := 999.0
	for step in 360:
		scene.fps._update_crew(1.0 / 30.0)
		for c in scene.fps.crew:
			if c.ship >= 0:
				var here := Vector2(c.local.x, c.local.z)
				for o in scene.fps.DECK_OBSTACLES:
					min_clear = minf(min_clear,
						here.distance_to(o.pos) - float(o.r))
	check(min_clear >= 0.40,
		"equipage de pont hors des mats et canons, marge %.2f" % min_clear)
	scene.fps.reset_crew()
	check(scene.fps.crew.all(func(c: Dictionary) -> bool:
		return float(c.hp) == 60.0), "equipage reinitialise au restart")
	scene.fps.reset_player()
	scene._go_menu()
	check(not scene.touch_root.visible, "controles tactiles masques au menu")
	# Design system : tokens, contrastes, etats sans modulate.
	var DS = load("res://scripts/ui/design.gd")
	var sky := Color(0.72, 0.85, 0.96)
	check(DS.contrast(DS.CREAM, DS.over(sky, DS.HUD_PILL)) > 7.0,
		"contraste HUD creme sur pastille encre, ciel clair")
	check(DS.contrast(DS.MUTED, DS.INK) > 4.5,
		"contraste texte secondaire sur encre")
	check(DS.contrast(DS.LAGOON, DS.INK) > 4.5,
		"contraste accent lagon sur teck")
	check(DS.contrast(DS.INK, DS.CORAL) > 4.5,
		"contraste texte teck sur corail primaire")
	check(DS.contrast(DS.FAINT, DS.PANEL) > 3.0,
		"contraste texte disabled sur panneau, 3 pour 1 mini")
	check(DS.CORAL.r > DS.CORAL.b and DS.INK.r > DS.INK.b,
		"palette chaude teck et corail, pas froide")
	var opt_btn: Button = scene.difficulty_buttons[scene.difficulty]
	check(opt_btn.button_pressed and opt_btn.text.begins_with("✓"),
		"option selectionnee cochee")
	check(opt_btn.modulate == Color.WHITE,
		"selection sans modulate")
	var nav_btn: Button = scene.nav_groups["menu"]["jouer"]
	var nav_normal: StyleBoxFlat = nav_btn.get_theme_stylebox("normal")
	var nav_pressed: StyleBoxFlat = nav_btn.get_theme_stylebox("pressed")
	check(nav_btn.button_pressed and nav_pressed.border_width_bottom == 4
		and nav_pressed.border_color == DS.CORAL
		and nav_normal.border_color.a == 0.0,
		"onglet soulignement corail, etat actif explicite")
	var nav_hover: StyleBoxFlat = nav_btn.get_theme_stylebox("hover")
	var nav_focus: StyleBoxFlat = nav_btn.get_theme_stylebox("focus")
	var nav_disabled: StyleBoxFlat = nav_btn.get_theme_stylebox("disabled")
	check(nav_hover.bg_color != nav_normal.bg_color
		and nav_focus.border_width_left == 3
		and nav_disabled.bg_color != nav_normal.bg_color,
		"onglet hover focus disabled distincts du normal")
	check(nav_btn.has_theme_stylebox_override("focus")
		and nav_btn.has_theme_stylebox_override("hover")
		and nav_btn.has_theme_stylebox_override("disabled"),
		"etats focus hover disabled presents")
	scene._show_settings_panel("audio")
	check(scene.settings_panels["audio"].visible
		and scene.nav_groups["options"]["audio"].button_pressed
		and not scene.nav_groups["options"]["jeu"].button_pressed,
		"categorie options active dans les onglets")
	check(scene.slider_values["musique"].text.ends_with("%")
		and scene.slider_values["fov"].text.ends_with("°"),
		"valeurs sliders affichees")
	scene.music_slider.value = 0.5
	check(scene.slider_values["musique"].text == "50 %",
		"valeur slider musique suit le reglage")
	scene._on_music_volume(0.8)
	var placeholders := []
	var stack: Array = [scene.menu_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is LineEdit:
			placeholders.append((n as LineEdit).placeholder_text)
		for c in n.get_children():
			stack.append(c)
	check(placeholders.size() == 2
		and not String(placeholders[0]).contains("World")
		and not String(placeholders[1]).contains("Address"),
		"placeholders en francais")
	# Prompt masque si vide, variante tactile, francais.
	scene._start_game()
	scene.fps.station = ""
	scene.fps.mode = "deck"
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(-1.0), -1.0)
	for i in 90:
		scene.fps._update_hud(1.0 / 30.0)
	check(scene.fps.prompt == "" and not scene.fps.prompt_label.visible,
		"prompt vide, fondu sortant termine, masque")
	check(scene.fps._touch_prompt("[F] Ramasser la banane")
		== "ACTION Ramasser la banane",
		"prompt tactile sans touche clavier")
	check(not scene.fps._touch_prompt("Canon : viser · clic tirer")
		.contains("clic"), "prompt canon tactile sans clic")
	check(scene.fps.health_bar.get_global_rect().position.y > 400.0
		and scene.fps.weapon_label.get_global_rect().position.y > 400.0
		and scene.minimap.get_global_rect().position.x > 900.0,
		"ancres HUD resolues dans l'ecran, sante bas gauche")
	# Roue : son de survol seulement au changement, rayon responsive.
	var wheel = scene.fps.wheel
	wheel.center = Vector2(640, 360)
	wheel.hovered_index = -1
	wheel.hover_sound_count = 0
	wheel._update_hover(Vector2(740, 187))
	wheel._update_hover(Vector2(745, 190))
	wheel._update_hover(Vector2(740, 187))
	check(wheel.hover_sound_count == 1,
		"son roue une fois par secteur, pas en continu")
	wheel._update_hover(Vector2(840, 360))
	check(wheel.hover_sound_count == 2, "son roue au changement de secteur")
	var small: Vector2 = wheel.wheel_radii(Vector2(640, 360))
	var large: Vector2 = wheel.wheel_radii(Vector2(1920, 1080))
	check(small.y < large.y and small.y * 2.0 <= 360.0
		and large.y == 250.0, "roue responsive bornee a l'ecran")
	# Tactile : chrome sans violet, pas de collision HUD.
	check(scene.touch_buttons.has("OBJETS")
		and scene.touch_buttons.has("SAUT")
		and scene.touch_buttons.has("ARME"),
		"boutons tactiles objets saut arme")
	var touch_style: StyleBoxFlat = scene.touch_buttons["TIRER"] \
		.get_theme_stylebox("normal")
	check(touch_style.bg_color.r > touch_style.bg_color.b
		and touch_style.bg_color.a < 0.85,
		"tactile chaud translucide, sans violet")
	scene.touch_mode = true
	scene.fps._update_hud()
	check(scene.fps.weapon_label.offset_top <= -290.0
		and scene.fps.ship_label.offset_top <= -270.0
		and scene.fps.prompt_label.offset_top <= -240.0,
		"HUD tactile au-dessus des boutons et du joystick")
	# HUD epure : rien de permanent, tout en fondu contextuel.
	scene._on_minimap_chosen("non")
	check(not scene.minimap.visible and not scene.minimap_enabled,
		"minimap masquee par defaut")
	scene._on_minimap_chosen("oui")
	check(scene.minimap.visible, "minimap affichee si option activee")
	scene._on_minimap_chosen("non")
	var cfg2 := ConfigFile.new()
	check(cfg2.load(scene.SETTINGS_PATH) == OK
		and not bool(cfg2.get_value("jeu", "minimap", true)),
		"option minimap persistee")
	scene._show_hud_banner(4.5)
	for i in 15:
		scene._update_hud_epure(1.0 / 30.0, scene.ships[0])
	check(scene.top_panel.visible and scene.top_panel.modulate.a > 0.5
		and scene.score_label.text.contains("VIOLETS"),
		"banniere score et objectif en contexte")
	scene.hud_banner_t = 0.0
	for i in 60:
		scene._update_hud_epure(1.0 / 30.0, scene.ships[0])
	check(not scene.top_panel.visible,
		"banniere effacee au repos, score non permanent")
	scene.fps.hp = 100.0
	scene.fps.health_hide_t = 0.0
	scene.fps.equip("pistol")
	scene.fps.weapon_show_t = 0.0
	for i in 90:
		scene.fps._update_hud(1.0 / 30.0)
	check(not scene.fps.health_bar.visible
		and not scene.fps.weapon_label.visible,
		"sante pleine et arme au repos : ecran vide")
	scene.fps.hp = 62.0
	for i in 30:
		scene.fps._update_hud(1.0 / 30.0)
	check(scene.fps.health_bar.visible
		and scene.fps.health_bar.modulate.a > 0.9,
		"sante en segments visible quand blesse")
	scene.fps.hp = 100.0
	scene.fps.health_hide_t = 0.0
	scene.fps.equip("sniper")
	for i in 10:
		scene.fps._update_hud(1.0 / 30.0)
	check(scene.fps.weapon_label.visible
		and scene.fps.weapon_label.text.contains("Eye of Reach"),
		"arme et munition affichees au changement")
	scene.fps.equip("pistol")
	scene.fps.station = ""
	scene.fps.mode = "deck"
	scene.fps._update_hud(1.0 / 30.0)
	scene.fps.ship_show_t = 0.0
	for i in 90:
		scene.fps._update_hud(1.0 / 30.0)
	check(not scene.fps.ship_label.visible,
		"etat du navire efface hors station et sans changement")
	check(scene.fps.crosshair.visible,
		"point de visee discret arme en main")
	scene.fps.station = "helm"
	scene.fps._update_hud(1.0 / 30.0)
	check(not scene.fps.crosshair.visible
		and scene.fps.ship_label.modulate.a > 0.0,
		"a la barre : pas de visee, etat du navire revient")
	scene.fps.station = ""
	scene.marker_flash_t = 0.0
	scene.cam.rotation.y += PI
	scene._update_flag_markers(scene.ships[0])
	check(scene.flag_markers[1].text == "◆",
		"marqueur drapeau lointain : losange seul, pas de distance")
	scene._update_touch_hud()
	check(not scene.touch_buttons["CANON G"].visible
		and not scene.touch_buttons["PLONGER"].visible
		and scene.touch_buttons["TIRER"].visible
		and scene.touch_buttons["TIRER"].modulate.a < 0.6,
		"tactile contextuel et transparent au repos")
	scene.fps.station = "cannon"
	scene._update_touch_hud()
	check(scene.touch_buttons["CANON G"].visible,
		"bouton canon humain seulement au canon")
	scene.fps.station = ""
	scene.fps.mode = "swim"
	scene._update_touch_hud()
	check(scene.touch_buttons["PLONGER"].visible,
		"bouton plonger seulement en nage")
	scene.fps.mode = "deck"
	scene.touch_mode = false
	scene.fps._update_hud()
	# Pause utile et tutoriel coherent.
	scene._toggle_pause()
	check(scene.pause_info_label.text.contains("Score"),
		"pause affiche score et objectif")
	scene._toggle_pause()
	scene._show_tutorial()
	check(scene.tutorial_progress.value == 1.0
		and scene.tutorial_next_btn.text == "Suivant",
		"tutoriel progression et bouton suivant")
	for i in scene.TUTORIAL_STEPS.size() - 1:
		scene._tutorial_next()
	check(scene.tutorial_next_btn.text == "Commencer",
		"tutoriel dernier bouton commencer")
	scene._tutorial_done()
	scene._go_menu()
	# Responsive : etroit empile les cartes, large les remet cote a cote.
	var win := scene.get_window()
	win.size = Vector2i(760, 1000)
	await create_timer(0.2).timeout
	scene._apply_responsive_ui()
	check(scene.menu_cards_box.vertical,
		"cartes empilees en portrait etroit")
	check(scene.ui_controls_grids[0].columns == 1,
		"controles en une colonne en portrait etroit")
	win.size = Vector2i(1280, 720)
	await create_timer(0.2).timeout
	scene._apply_responsive_ui()
	check(not scene.menu_cards_box.vertical,
		"cartes cote a cote en desktop")
	# Aucun bouton coupe : largeur mini sous la largeur allouee.
	var clipped := 0
	var stack2: Array = [scene.menu_root, scene.pause_root,
		scene.settings_root]
	while not stack2.is_empty():
		var n2: Node = stack2.pop_back()
		if n2 is Button and (n2 as Button).visible:
			var b := n2 as Button
			if b.get_minimum_size().x > b.size.x + 2.0 and b.size.x > 0.0:
				clipped += 1
		for c2 in n2.get_children():
			stack2.append(c2)
	check(clipped == 0, "aucun bouton au texte coupe, desktop")
	if failures == 0:
		print("UI SMOKE OK")
		quit(0)
	else:
		print("UI SMOKE FAILURES ", failures)
		quit(1)
