extends SceneTree
## Captures iles tropicales et fond marin : aeriennes par archetype,
## sol sur plage et chemin, sous-marin coraux et fond, carte entiere.
## Usage : xvfb-run godot --path . --resolution 1280x720 -s tests/capture_iles.gd
## Sortie : $ILES_CAP_DIR ou ~/workspace/pirates-fps/captures/iles

var scene: Node

func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var dir := OS.get_environment("ILES_CAP_DIR")
	if dir == "":
		dir = OS.get_environment("HOME") \
			+ "/workspace/pirates-fps/captures/iles"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/" + shot_name + ".png")
	print("CAP ", shot_name, " ", img.get_size())

func frame(cam_pos: Vector3, look: Vector3) -> void:
	scene.game_state = "paused"
	scene.cam.position = cam_pos
	scene.cam.look_at(look, Vector3.UP)
	scene._update_underwater(1.0)

func island(archetype: String) -> Dictionary:
	for isl in scene.islands:
		if isl.has("cfg") and String(isl.archetype) == archetype:
			return isl
	return {}

func aerial(archetype: String, shot_name: String, dist: float,
		height: float, ang: float) -> void:
	var isl := island(archetype)
	var c: Vector2 = isl.pos
	frame(Vector3(c.x + cos(ang) * dist, height, c.y + sin(ang) * dist),
		Vector3(c.x, 1.0, c.y))
	await shot(shot_name)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	scene = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	scene.day_phase = 0.16
	scene._update_sky(0.0)
	scene.time = 12.0
	if scene.water_mat:
		scene.water_mat.set_shader_parameter("wave_time", 12.0)
	if scene.hud_layer:
		scene.hud_layer.visible = false
	for child in scene.cam.get_children():
		if child is Node3D:
			child.visible = false

	await aerial("cretes", "aerienne_cretes", 78.0, 52.0, 0.7)
	await aerial("lagon", "aerienne_lagon", 66.0, 46.0, -1.2)
	await aerial("baie", "aerienne_baie", 54.0, 36.0, 2.4)
	await aerial("falaise", "aerienne_falaise", 58.0, 34.0, -0.5)
	await aerial("caye", "aerienne_caye", 48.0, 30.0, 1.9)
	await aerial("crique", "aerienne_crique", 42.0, 28.0, 0.9)
	# Fort violet et sa plage d'abordage.
	frame(Vector3(-190 + 62, 44, 48), Vector3(-190, 3, 0))
	await shot("aerienne_fort")
	# Carte entiere du haut : archipel, tabliers, fond.
	frame(Vector3(0, 430, 130), Vector3(0, 0, 0))
	await shot("carte_archipel")

	# Sol : plage de la crique vers la ruine, chemin de jungle.
	var crique := island("crique")
	var beach: Vector2 = crique.cfg.path_points[1]
	var poi: Vector2 = crique.cfg.poi_local
	var eye_y: float = scene._island_height(crique.cfg, beach) + 1.7
	frame(Vector3(beach.x, eye_y, beach.y),
		Vector3(poi.x, scene._island_height(crique.cfg, poi) + 1.6, poi.y))
	await shot("sol_plage_crique")
	var jungle := island("jungle")
	var jp: Vector2 = jungle.pos + jungle.cfg.path_points[2]
	var jp2: Vector2 = jungle.pos + jungle.cfg.path_points[4]
	frame(Vector3(jp.x, scene.ground_height_world(jp) + 1.7, jp.y),
		Vector3(jp2.x, scene.ground_height_world(jp2) + 1.4, jp2.y))
	await shot("sol_chemin_jungle")
	# Vigie des cretes depuis le chemin.
	var cretes := island("cretes")
	var cp: Vector2 = cretes.pos + cretes.cfg.path_points[3]
	var cpoi: Vector2 = cretes.pos + cretes.cfg.poi_local
	frame(Vector3(cp.x, scene.ground_height_world(cp) + 1.7, cp.y),
		Vector3(cpoi.x, scene.ground_height_world(cpoi) + 3.4, cpoi.y))
	await shot("sol_vigie_cretes")

	# Sous-marin : tablier et coraux de la falaise, passe du lagon,
	# fond profond au large d'une ile.
	var falaise := island("falaise")
	var fdir := Vector2(cos(falaise.cfg.beach_angle),
		sin(falaise.cfg.beach_angle))
	var uw: Vector2 = falaise.pos + fdir * float(falaise.r) * 1.45
	frame(Vector3(uw.x, -2.6, uw.y),
		Vector3(falaise.pos.x, -1.2, falaise.pos.y))
	await shot("sous_marin_coraux")
	var lagon := island("lagon")
	var lc: Vector2 = lagon.pos + lagon.cfg.lagoon.center
	frame(Vector3(lc.x + 7.0, -0.8, lc.y + 9.0),
		Vector3(lc.x, -1.1, lc.y))
	await shot("sous_marin_lagon")
	var deep: Vector2 = cretes.pos + Vector2(52, 30)
	frame(Vector3(deep.x, -5.5, deep.y),
		Vector3(cretes.pos.x, -7.0, cretes.pos.y))
	await shot("sous_marin_fond")
	# Transition plage et eau a hauteur d'oeil nageur.
	var shore: Vector2 = crique.pos + crique.cfg.path_points[0]
	frame(Vector3(shore.x, 0.7, shore.y),
		Vector3(crique.pos.x, 2.2, crique.pos.y))
	await shot("transition_plage")

	print("ILES_CAPTURE_OK")
	quit(0)
