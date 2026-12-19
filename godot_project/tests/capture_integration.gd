extends SceneTree
## Captures finales update Butin et renommee, etat reel integre :
## coffre porte mains pleines, carte en main croix sur un vrai
## coffre du registre, mouettes sur ile a butin, fin de manche au
## temps aux points. Aucun etat factice de registre : la croix lit
## les coffres physiques via butin_register_chest.
## Sortie : ~/workspace/pirates-fps/captures/butin-renommee/
## Lancement : xvfb-run godot --path godot_project \
##   --resolution 1280x720 -s tests/capture_integration.gd

const OUT := "/workspace/pirates-fps/captures/butin-renommee/"

var scene: Node


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OS.get_environment("HOME") + OUT + shot_name + ".png")
	print("CAP ", shot_name, " ", img.get_size())


func _look(fps: Node, from: Vector3, target: Vector3) -> void:
	var d := target - from
	fps.yaw = atan2(-d.x, -d.z)
	fps.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(
		OS.get_environment("HOME") + OUT)
	scene = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	# Persistance de capture isolee, jamais la sauvegarde du joueur.
	scene.renommee.save_path = "user://pirates_capture_integration.cfg"
	scene.tutorial_seen = true
	scene._start_game()
	scene.day_phase = 0.30
	var butin: Node = scene.butin
	var fps: Node = scene.fps
	for i in 15:
		scene._process(1.0 / 30.0)

	# Coffre porte : prise reelle sur l'ile centrale, vue pont.
	var chest: Dictionary = butin.chests[0]
	for c in butin.chests:
		if Vector2(c.pos.x, c.pos.z).length() < 20.0:
			chest = c
	fps.mode = "world"
	fps.station = ""
	fps.world_pos = chest.pos + Vector3(1.3, 0, 0)
	fps.interact()
	assert(butin.player_carrying(), "coffre porte pour la capture")
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.local_pos = Vector3(0, fps.deck_y(-5.0), -5.0)
	fps.yaw = -scene.ships[0].heading
	fps.pitch = -0.14
	for i in 15:
		scene._process(1.0 / 30.0)
	butin.update_visual()
	await shot("integration_coffre_porte")

	# Livraison reelle au fort, puis carte levee : la croix vise le
	# prochain vrai coffre du registre, pied or et renommee reels.
	fps.mode = "world"
	fps.world_pos = Vector3(scene.bases[0].x + 10.0, 5.95,
		scene.bases[0].y)
	for i in 6:
		scene._process(1.0 / 30.0)
	assert(chest.state == "livre", "coffre livre avant la carte")
	scene.logic.score = [1, 1]
	scene.match_time = 214.0
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.local_pos = Vector3(0, fps.deck_y(-2.0), -2.0)
	fps.yaw = -scene.ships[0].heading
	fps.pitch = -0.05
	fps.equip("map")
	fps.item_raised = true
	for i in 10:
		scene._process(1.0 / 30.0)
		fps.item_raised = true
	assert(scene.map_overlay.visible, "carte en main visible")
	var target: Dictionary = scene.renommee.chest_target(
		scene.ships[0].pos)
	print("CAP carte cible ", target.id, " valeur ", target.value,
		" dist ", int(target.dist))
	await shot("integration_carte_croix")
	fps.item_raised = false

	# Mouettes sur une grande ile a butin, secret en dessous.
	var mer: Node = scene.mer
	mer.set_quality("haute")
	mer.time = 21.0
	for i in 20:
		mer._process(1.0 / 30.0)
	var flock: Dictionary = mer.flocks[0]
	var fc: Vector3 = flock.center
	scene.game_state = "paused"
	for child in scene.cam.get_children():
		if child is Node3D:
			child.visible = false
	scene.cam.position = fc + Vector3(17, 3, 20)
	scene.cam.look_at(fc + Vector3(0, -1, 0), Vector3.UP)
	if scene.hud_layer:
		scene.hud_layer.visible = false
	await shot("integration_mouettes")
	if scene.hud_layer:
		scene.hud_layer.visible = true
	scene.game_state = "playing"

	# Fin de manche au temps : points captures x 150 + or, titre.
	scene._restart()
	scene.renommee.save_path = "user://pirates_capture_integration.cfg"
	scene.renommee.best_title_rank = 0
	scene.renommee.lifetime_gold = 0
	fps.equip("pistol")
	fps.item_raised = false
	scene.butin_add_gold(0, 260, 95)
	scene.butin_add_gold(1, 360, 80)
	scene.logic.score = [2, 1]
	scene.match_time = 480.0
	scene._finish_match(scene.renommee.decide(scene.logic.score),
		"temps")
	for i in 30:
		scene._process(1.0 / 30.0)
	assert(scene.end_panel.visible, "ecran de fin visible")
	await shot("integration_fin_temps")
	print("INTEGRATION_CAPTURES_OK")
	quit(0)
