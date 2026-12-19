extends SceneTree
## Captures mer vivante : mouettes sur ile a secret, banc et saut
## de poissons, tortue, recoin de secret avec glint.
## Usage : xvfb-run godot --path . --resolution 1280x720 -s tests/capture_mer.gd
## Sortie : $MER_CAP_DIR ou ~/workspace/pirates-fps/captures/mer-vivante

var scene: Node
var mer: Node


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var dir := OS.get_environment("MER_CAP_DIR")
	if dir == "":
		dir = OS.get_environment("HOME") \
			+ "/workspace/pirates-fps/captures/mer-vivante"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/" + name + ".png")
	print("CAP ", name, " ", img.get_size())


func frame(cam_pos: Vector3, look: Vector3) -> void:
	scene.game_state = "paused"
	scene.cam.position = cam_pos
	scene.cam.look_at(look, Vector3.UP)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	scene = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	mer = scene.mer
	scene.day_phase = 0.18
	scene._update_sky(0.0)
	scene.time = 12.0
	if scene.water_mat:
		scene.water_mat.set_shader_parameter("wave_time", 12.0)
	if scene.hud_layer:
		scene.hud_layer.visible = false
	for child in scene.cam.get_children():
		if child is Node3D:
			child.visible = false
	for hud_bit in [scene.fps.prompt_label, scene.fps.crosshair,
			scene.fps.health_bar, scene.fps.weapon_label,
			scene.fps.ship_label]:
		if hud_bit:
			hud_bit.visible = false
	mer.time = 21.0
	for i in 20:
		mer._process(1.0 / 30.0)

	# Mouettes : ile nord (0,-95), secret crane dore en dessous.
	var flock: Dictionary = mer.flocks[0]
	var fc: Vector3 = flock.center
	frame(fc + Vector3(25, -3, 29), fc + Vector3(0, -2, 0))
	await shot("mer_mouettes")

	# Banc pres du rivage, plus un saut force au premier plan.
	var school: Dictionary = mer.schools[0]
	var sc: Vector2 = school.center
	var jumper: Dictionary = mer.jumpers[0]
	jumper.state = "jump"
	jumper.from = Vector3(sc.x + 3.5, 0, sc.y + 4.5)
	jumper.dir = Vector2(-0.7, -0.7).normalized()
	jumper.len = 4.4
	jumper.height = 1.7
	jumper.dur = 0.9
	jumper.t = 0.42
	scene.game_state = "playing"
	mer._update_jumpers(0.0)
	mer._update_fish()
	frame(Vector3(sc.x + 8, 5.0, sc.y + 9),
		Vector3(sc.x, -1.0, sc.y))
	await shot("mer_poissons")

	# Tortue a fleur d'eau sur sa route lente.
	var turtle: Dictionary = mer.turtles[0]
	var tp: Vector3 = turtle.node.position
	frame(tp + Vector3(2.8, 2.6, 3.4), tp + Vector3(0, -0.2, 0))
	await shot("mer_tortue")

	# Recoin du crane dore : decor, glint, item en rotation lente.
	var secret: Dictionary = mer.secrets[0]
	var sp: Vector3 = secret.node.position
	secret.item.rotation.y = 0.5
	var out1 := (Vector2(sp.x, sp.z) - Vector2(0, -95)).normalized()
	frame(sp + Vector3(out1.x * 3.1, 1.7, out1.y * 3.1),
		sp + Vector3(0, 0.35, 0))
	await shot("mer_secret_crane")

	# Gemme violette, deuxieme recoin.
	var secret2: Dictionary = mer.secrets[1]
	var sp2: Vector3 = secret2.node.position
	secret2.item.rotation.y = -0.4
	var out2 := (Vector2(sp2.x, sp2.z) - Vector2(0, 105)).normalized()
	frame(sp2 + Vector3(out2.x * 3.1, 1.7, out2.y * 3.1),
		sp2 + Vector3(0, 0.35, 0))
	await shot("mer_secret_gemme")

	print("MER_CAPTURE_OK")
	quit(0)
