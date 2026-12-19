extends SceneTree
## Captures en jeu de chaque item en main, un seul a la fois,
## ancre bas droite. Sortie par defaut :
## ~/workspace/pirates-fps/captures/items-fix/
## Lancement : xvfb-run ~/tools/godot44/godot --path godot_project
##   --resolution 1280x720 -s tests/capture_viewmodel.gd

var out_dir := ""
var scene: Node
var fps: Node


func _init() -> void:
	_run.call_deferred()


func _frame() -> void:
	# Cadrage stable : navires figes, joueur replace a chaque capture.
	for ship in scene.ships:
		ship["speed"] = 0.0
		ship["sail_amount"] = 0.0
		ship["anchored"] = true
	fps.local_pos = Vector3(1.9, fps.deck_y(-4.6), -4.6)
	fps.yaw = -scene.ships[0].heading + 0.18
	fps.pitch = -0.05


func _shot(shot_name: String) -> void:
	for i in 8:
		_frame()
		scene._process(1.0 / 30.0)
	_frame()
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var path := out_dir + shot_name + ".png"
	img.save_png(path)
	print("CAP ", path, " ", img.get_size())


func _equip(item_name: String) -> void:
	fps.station = ""
	fps.dead_t = 0.0
	fps.equip(item_name)
	fps.swap_t = 0.0
	fps.item_raised = false
	fps.raised_blend = 0.0
	fps.bob_t = 0.0
	fps.recoil_t = 9.0
	fps.weapon_show_t = 3.0


func _run() -> void:
	out_dir = OS.get_environment("VIEWMODEL_CAPTURE_OUT")
	if out_dir == "":
		out_dir = OS.get_environment("HOME") \
			+ "/workspace/pirates-fps/captures/items-fix/"
	if not out_dir.ends_with("/"):
		out_dir += "/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	scene = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	scene.tutorial_seen = true
	scene._start_game()
	fps = scene.fps
	scene.day_phase = 0.30
	# Cadrage proue vers la mer, equipage masque pour des captures
	# lisibles, processus manuel pour ne rendre que les captures.
	scene.set_process(false)
	for c in fps.crew:
		c.hp = 0.0
		c.respawn = 9999.0
		(c.node as Node3D).visible = false
	fps.mode = "deck"
	fps.deck_ship = 0
	_frame()
	fps.fruit_count = 5
	fps.ammo = {"pistol": 1, "sniper": 1}
	# Chaque item au repos, bas droite.
	for item_name in ["pistol", "sniper", "saber", "spyglass",
			"compass", "lantern", "bucket", "map", "fruit"]:
		_equip(item_name)
		if item_name == "lantern":
			fps.lantern_on = true
			fps._sync_lantern()
		if item_name == "bucket":
			scene.ships[0]["water"] = 20.0
		await _shot(item_name)
	scene.ships[0]["water"] = 0.0
	# Items leves au centre : visee et lecture.
	_equip("pistol")
	fps.item_raised = true
	await _shot("pistol_vise")
	_equip("compass")
	fps.item_raised = true
	await _shot("compass_leve")
	_equip("map")
	fps.item_raised = true
	await _shot("map_leve")
	_equip("spyglass")
	fps.item_raised = true
	await _shot("spyglass_vise")
	# Mains vides apres X, puis coffre porte mains pleines.
	_equip("")
	await _shot("mains_vides")
	_equip("pistol")
	var chest: Dictionary = scene.butin.chests[0]
	chest.state = "porte_joueur"
	scene.butin.player_chest_id = int(chest.id)
	scene.butin.carry_prompt_t = 7.0
	await _shot("coffre_porte")
	scene.butin.player_chest_id = -1
	print("VIEWMODEL_CAPTURES_OK")
	quit(0)
