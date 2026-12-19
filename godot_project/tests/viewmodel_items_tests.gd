extends SceneTree
## Regression viewmodel : un seul item en main, dans tous les etats.
## Cause visee : la fusion statique ne doit jamais sortir les meshes
## d'un item de son noeud de visibilite (meshes anonymes sous la
## camera ou sous l'ancre de main, toujours visibles et superposes).
## Usage : godot --headless --path . -s tests/viewmodel_items_tests.gd
## Echec = code de sortie 1 et lignes VIEWMODEL FAIL.

var failures := 0
var scene: Node
var fps: Node


func check(cond: bool, label: String) -> void:
	if cond:
		print("VIEWMODEL OK ", label)
	else:
		failures += 1
		print("VIEWMODEL FAIL ", label)


func _init() -> void:
	_run.call_deferred()


# Proprietaires des meshes reellement visibles sous la camera :
# cle d'item, "coffre:<genre>", ou "anonyme" si un mesh visible
# n'appartient a aucun noeud d'item ni de coffre porte.
func _visible_owners() -> Dictionary:
	var owners := {}
	var stack: Array[Node] = [scene.cam]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
			var owner: Node = n
			while owner.get_parent() != null \
					and owner.get_parent() != scene.cam \
					and owner.get_parent() != fps.hand_anchor:
				owner = owner.get_parent()
			var label := "anonyme"
			if owner.get_parent() == fps.hand_anchor:
				for key in fps.view_nodes:
					if fps.view_nodes[key] == owner:
						label = String(key)
			elif owner.get_parent() == scene.cam and scene.butin:
				for kind in scene.butin.view_nodes:
					if scene.butin.view_nodes[kind] == owner:
						label = "coffre:" + String(kind)
			owners[label] = int(owners.get(label, 0)) + 1
		for child in n.get_children():
			stack.append(child)
	return owners


func _refresh() -> void:
	fps._update_camera(1.0 / 60.0)
	if scene.butin:
		scene.butin.update_visual()


func _check_only(expected: String, label: String) -> void:
	_refresh()
	var owners := _visible_owners()
	if expected == "":
		check(owners.is_empty(),
			"%s : aucun mesh en main, vu %s" % [label, str(owners)])
	else:
		check(owners.size() == 1 and int(owners.get(expected, 0)) >= 3,
			"%s : seul %s visible, vu %s" % [label, expected, str(owners)])


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	fps.handle_input(ev)


func _footprint(item_name: String) -> Dictionary:
	# Boite englobante de l'item en espace camera, projetee en NDC.
	var node: Node3D = fps.view_nodes[item_name]
	var inv: Transform3D = scene.cam.global_transform.affine_inverse()
	var lo := Vector2(99.0, 99.0)
	var hi := Vector2(-99.0, -99.0)
	var stack: Array[Node] = [node]
	var vp: Vector2 = root.get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var tan_v := tan(deg_to_rad(scene.cam.fov) * 0.5)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
			var mi := n as MeshInstance3D
			var box: AABB = inv * mi.global_transform * mi.get_aabb()
			for i in 8:
				var corner := box.position + Vector3(
					box.size.x if i & 1 else 0.0,
					box.size.y if i & 2 else 0.0,
					box.size.z if i & 4 else 0.0)
				if corner.z > -0.05:
					continue
				var ndc := Vector2(corner.x / (-corner.z * tan_v * aspect),
					corner.y / (-corner.z * tan_v))
				lo = lo.min(ndc)
				hi = hi.max(ndc)
		for child in n.get_children():
			stack.append(child)
	return {"w": (hi.x - lo.x) * 0.5, "h": (hi.y - lo.y) * 0.5,
		"cx": (hi.x + lo.x) * 0.5, "cy": (hi.y + lo.y) * 0.5}


func _run() -> void:
	scene = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	scene.tutorial_seen = true
	scene._start_game()
	fps = scene.fps
	fps.station = ""
	fps.dead_t = 0.0
	fps.swap_t = 0.0
	# Aucun mesh anonyme sous la camera, meme avant tout equipement :
	# c'est la signature exacte du bug de fusion statique.
	_refresh()
	var owners0 := _visible_owners()
	check(not owners0.has("anonyme"),
		"aucun mesh anonyme sous la camera, vu %s" % str(owners0))
	# Echelle et pose de repos : bas droite, discrete, loin de l'oeil.
	var anchor: Vector3 = fps.hand_anchor.position
	check(anchor.x >= 0.22 and anchor.x <= 0.38 and anchor.y <= -0.24
		and anchor.z <= -0.58,
		"ancre bas droite discrete, vu %s" % str(anchor))
	# Armes 1, 2, 3 par les vraies touches.
	for spec in [[KEY_1, "pistol"], [KEY_2, "sniper"], [KEY_3, "saber"]]:
		_key(spec[0])
		fps.swap_t = 0.0
		_check_only(spec[1], "touche arme " + String(spec[1]))
		var fp := _footprint(spec[1])
		print("VIEWMODEL FOOTPRINT ", spec[1], " ", fp)
		check(fp.w < 0.50 and fp.h < 0.60 and fp.cy < 0.10,
			"empreinte ecran discrete " + String(spec[1]))
	# Objets de la roue Tab, par le vrai chemin de selection.
	var wheel = fps.wheel
	check(wheel != null and wheel.items.size() == 6, "roue Tab presente")
	for i in wheel.items.size():
		var item_name := String(wheel.items[i].name)
		wheel.is_open = true
		wheel.hovered_index = i
		wheel._select_and_close()
		fps.swap_t = 0.0
		check(fps.equipped == item_name,
			"roue Tab equipe " + item_name)
		_check_only(item_name, "roue Tab " + item_name)
		var fp2 := _footprint(item_name)
		print("VIEWMODEL FOOTPRINT ", item_name, " ", fp2)
		check(fp2.w < 0.50 and fp2.h < 0.60 and fp2.cy < 0.10,
			"empreinte ecran discrete " + item_name)
	# Roue apres bascule clavier : reselecter le meme objet l'equipe,
	# il ne doit pas etre range par un current_item perime.
	wheel.is_open = true
	wheel.hovered_index = 0  # spyglass
	wheel._select_and_close()
	fps.swap_t = 0.0
	_key(KEY_1)
	fps.swap_t = 0.0
	wheel.is_open = true
	wheel.hovered_index = 0  # spyglass a nouveau, apres la touche 1
	wheel._select_and_close()
	fps.swap_t = 0.0
	check(fps.equipped == "spyglass",
		"roue Tab reequipe apres touche 1, vu " + fps.equipped)
	_check_only("spyglass", "roue Tab reequipe")
	# X range, X ressort le dernier objet.
	_key(KEY_X)
	fps.swap_t = 0.0
	check(fps.equipped == "", "X range l'objet")
	_check_only("", "X range")
	fps._update_hud(1.0 / 60.0)
	check(not fps.weapon_label.visible,
		"X range, ancien nom d'item efface du HUD")
	_key(KEY_X)
	fps.swap_t = 0.0
	check(fps.equipped == "spyglass", "X ressort le dernier objet")
	_check_only("spyglass", "X ressort")
	# B sort la banane et la mange, une seule banane visible.
	fps.fruit_count = 3
	fps.hp = 50.0
	_key(KEY_B)
	fps.swap_t = 0.0
	check(fps.equipped == "fruit" and fps.fruit_count == 2
		and fps.hp == 90.0, "B banane mangee, +40 PV")
	_check_only("fruit", "B banane")
	# B sans banane : pas de banane fantome en main.
	fps.fruit_count = 0
	_key(KEY_1)
	fps.swap_t = 0.0
	_key(KEY_B)
	fps.swap_t = 0.0
	check(fps.equipped == "pistol",
		"B sans banane garde l'arme, vu " + fps.equipped)
	_check_only("pistol", "B sans banane")
	fps.fruit_count = 5
	# Station et mort : mains occupees ou absentes, rien en main.
	fps.station = "helm"
	_check_only("", "station barre")
	fps.station = ""
	_check_only("pistol", "sortie de station")
	fps.dead_t = 2.0
	_check_only("", "mort")
	fps.dead_t = 0.0
	_check_only("pistol", "respawn")
	# Changement d'item : l'ancre descend pendant le swap.
	fps.swap_t = 0.0
	_refresh()
	var rest_y: float = fps.hand_anchor.position.y
	_key(KEY_2)
	_refresh()
	check(fps.hand_anchor.position.y < rest_y - 0.08,
		"animation de changement, ancre descend")
	fps.swap_t = 0.0
	# Balancement de marche : l'ancre oscille avec bob_t.
	fps.bob_t = 0.0
	_refresh()
	var sway_a: float = fps.hand_anchor.position.x
	fps.bob_t = PI
	_refresh()
	check(absf(fps.hand_anchor.position.x - sway_a) > 0.008,
		"balancement de marche visible")
	fps.bob_t = 0.0
	# Recul pistolet : le noeud recule ou pivote apres le tir.
	_key(KEY_1)
	fps.swap_t = 0.0
	fps.refill_ammo()
	_refresh()
	var pistol_node: Node3D = fps.view_nodes["pistol"]
	var base_pos: Vector3 = pistol_node.position
	var base_rot: Vector3 = pistol_node.rotation
	fps.attack()
	_refresh()
	check(pistol_node.position.z > base_pos.z + 0.04
		or pistol_node.rotation.x < base_rot.x - 0.05,
		"recul pistolet apres tir, pos %s rot %s"
		% [str(pistol_node.position), str(pistol_node.rotation)])
	fps.refill_ammo()
	fps.recoil_t = 9.0
	# Visee : FOV longue-vue et Eye of Reach, retour au FOV de base.
	fps.equip("spyglass")
	fps.swap_t = 0.0
	fps.item_raised = true
	for i in 60:
		fps._update_camera(1.0 / 30.0)
	check(scene.cam.fov < 26.0, "FOV longue-vue visee, vu %.1f" % scene.cam.fov)
	_check_only("spyglass", "longue-vue levee")
	fps.equip("sniper")
	fps.swap_t = 0.0
	fps.item_raised = true
	for i in 60:
		fps._update_camera(1.0 / 30.0)
	check(scene.cam.fov > 34.0 and scene.cam.fov < 46.0,
		"FOV Eye of Reach vise, vu %.1f" % scene.cam.fov)
	fps.item_raised = false
	for i in 60:
		fps._update_camera(1.0 / 30.0)
	check(scene.cam.fov > 68.0, "FOV de base restaure, vu %.1f" % scene.cam.fov)
	# Coffre porte : mains pleines, seul le coffre est visible,
	# equipement bloque, X lache le coffre puis l'arme revient.
	_key(KEY_1)
	fps.swap_t = 0.0
	var chest: Dictionary = scene.butin.chests[0]
	chest.state = "porte_joueur"
	scene.butin.player_chest_id = int(chest.id)
	_refresh()
	var carry_owners := _visible_owners()
	check(carry_owners.size() == 1
		and carry_owners.has("coffre:" + String(chest.kind)),
		"coffre porte seul visible, vu %s" % str(carry_owners))
	var chest_view: Node3D = scene.butin.view_nodes[chest.kind]
	check(chest_view.position.y > -0.40 and chest_view.scale.x <= 0.55,
		"coffre porte dans le cadre bas centre, pos %s echelle %s"
		% [str(chest_view.position), str(chest_view.scale)])
	_key(KEY_2)
	check(fps.equipped == "pistol",
		"mains pleines, touche 2 bloquee, vu " + fps.equipped)
	_refresh()
	check(_visible_owners().size() == 1
		and not _visible_owners().has("sniper"),
		"mains pleines, aucune arme visible")
	_key(KEY_X)
	check(not scene.butin.player_carrying(), "X lache le coffre")
	fps.swap_t = 0.0
	_check_only("pistol", "apres depot du coffre")
	if failures == 0:
		print("VIEWMODEL ITEMS OK")
		quit(0)
	else:
		print("VIEWMODEL ITEMS FAILURES ", failures)
		quit(1)
