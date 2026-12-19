extends SceneTree
## Captures butin en jeu : coffre sur ile, glint de loin, coffre
## porte en vue premiere personne, livraison au fort avec banniere,
## coffre maudit sur l'epave.
## Sortie : ~/workspace/pirates-fps/captures/butin/*.png
## Lancement : xvfb-run ~/tools/godot44/godot --path godot_project
##   --resolution 1280x720 --script res://tests/capture_butin.gd

const OUT := "/workspace/pirates-fps/captures/butin/"


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OS.get_environment("HOME") + OUT + name + ".png")
	print("CAP ", name, " ", img.get_size())


func _look(fps: Node, from: Vector3, target: Vector3) -> void:
	var d := target - from
	fps.yaw = atan2(-d.x, -d.z)
	fps.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(
		OS.get_environment("HOME") + OUT)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	scene.tutorial_seen = true
	scene._start_game()
	scene.day_phase = 0.30
	var butin: Node = scene.butin
	var fps: Node = scene.fps
	for i in 15:
		scene._process(1.0 / 30.0)
	# Coffre de l'ile centrale, vu de pres sur le terrain.
	var chest: Dictionary = butin.chests[0]
	for c in butin.chests:
		if Vector2(c.pos.x, c.pos.z).length() < 20.0:
			chest = c
	fps.mode = "world"
	fps.station = ""
	var from: Vector3 = chest.pos + Vector3(1.9, 0.2, 2.5)
	from.y = fps.ground_height_at(Vector2(from.x, from.z), from.y + 2.0)
	fps.world_pos = from
	chest.yaw = atan2(from.x - chest.pos.x, from.z - chest.pos.z)
	_look(fps, from + Vector3(0, 1.6, 0), chest.pos + Vector3(0, 0.4, 0))
	for i in 12:
		scene._process(1.0 / 30.0)
	await shot("butin_coffre_ile")
	# Glint de loin : a la nage a 85 m, le reflet doit se voir.
	fps.mode = "swim"
	var far: Vector3 = chest.pos + Vector3(46, 0, 52)
	far.y = -0.4
	fps.world_pos = far
	_look(fps, far + Vector3(0, 1.6, 0), chest.pos + Vector3(0, 1.0, 0))
	butin.visual_t = 0.9
	chest.phase = PI / 2.0 - butin.visual_t * 1.7
	for i in 8:
		scene._process(1.0 / 30.0)
	butin.update_visual()
	await shot("butin_glint_loin")
	# Coffre porte : vue mains et coffre en bas d'ecran, sur le pont.
	fps.mode = "world"
	fps.world_pos = chest.pos + Vector3(1.3, 0, 0)
	fps.interact()
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.local_pos = Vector3(0, fps.deck_y(-5.0), -5.0)
	fps.yaw = -scene.ships[0].heading
	fps.pitch = -0.14
	for i in 15:
		scene._process(1.0 / 30.0)
	butin.update_visual()
	await shot("butin_porte")
	# Livraison au fort : banniere or et message contextuels.
	fps.mode = "world"
	var mast := Vector3(scene.bases[0].x + 10.0, 5.95, scene.bases[0].y)
	fps.world_pos = mast
	_look(fps, fps.world_pos + Vector3(0, 1.6, 0),
		mast + Vector3(0, 7.0, 0))
	for i in 4:
		scene._process(1.0 / 30.0)
	fps.world_pos = mast + Vector3(10.0, 0, 7.0)
	_look(fps, fps.world_pos + Vector3(0, 1.6, 0),
		mast + Vector3(0, 4.0, 0))
	for i in 18:
		scene._process(1.0 / 30.0)
	await shot("butin_livraison")
	# Coffre maudit sur l'epave, vu depuis l'eau.
	var wreck_pos := Vector3.ZERO
	for spot in butin.spots:
		if spot.genre == "epave":
			wreck_pos = spot.pos
	butin.spawn_chest_at(wreck_pos, "maudit")
	fps.mode = "swim"
	var swim_from: Vector3 = wreck_pos + Vector3(7.5, 0, 8.5)
	swim_from.y = -0.4
	fps.world_pos = swim_from
	_look(fps, swim_from + Vector3(0, 1.6, 0),
		wreck_pos + Vector3(0, 1.2, 0))
	for i in 12:
		scene._process(1.0 / 30.0)
	await shot("butin_maudit_epave")
	print("BUTIN_CAPTURES_OK")
	quit(0)
