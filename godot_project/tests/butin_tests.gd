extends SceneTree
## Tests scriptes du butin : asset mesure, cycle prendre porter
## lacher livrer, cargaison de pont, flottaison et naufrage du
## coffre, maudit, conflit drapeau, bot navire chasseur, garde
## porteur, respawn, glint, reset. Scene reelle CTF.tscn.
## Usage : godot --headless --path godot_project -s tests/butin_tests.gd

const Butin := preload("res://scripts/ctf/butin.gd")

var failures := 0
var checks := 0


func check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("BUTIN OK ", label)
	else:
		failures += 1
		print("BUTIN FAIL ", label)


func _init() -> void:
	_run.call_deferred()


func _aabb_of_parts(parts: Array) -> AABB:
	var result := AABB()
	var first := true
	for p in parts:
		var box: AABB = p.transform * (p.mesh as Mesh).get_aabb()
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result


func _key(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	return ev


func _run() -> void:
	# Asset mesure, conventions pipeline : pivot sol, serrure +Z.
	for kind in ["commun", "rare", "maudit"]:
		var box := _aabb_of_parts(Butin.chest_parts(kind))
		print("BUTIN aabb %s pos=%s size=%s" % [kind, str(box.position),
			str(box.size)])
		check(box.position.y >= -0.01 and box.position.y <= 0.02,
			"coffre %s pivot au sol" % kind)
		check(box.size.y > 0.68 and box.size.y < 0.78,
			"coffre %s hauteur %.2f" % [kind, box.size.y])
		check(box.size.x > 1.0 and box.size.x < 1.25,
			"coffre %s largeur poignees %.2f" % [kind, box.size.x])
		check(box.position.z + box.size.z > 0.34,
			"coffre %s serrure avant +Z" % kind)
	check(Butin.synth_coins().data.size() > 10000, "son pieces synthetise")
	check(Butin.synth_murmur().data.size() > 10000, "son murmure synthetise")

	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	var butin: Node = scene.butin
	var fps: Node = scene.fps
	check(butin != null, "module butin branche")
	check(butin.spots.size() >= 12,
		"spots iles rochers epave : %d" % butin.spots.size())
	var genres := {}
	for spot in butin.spots:
		genres[spot.genre] = true
	check(genres.has("ile") and genres.has("rocher") and genres.has("epave"),
		"genres de spots %s" % str(genres.keys()))
	check(butin.active_count() == 5, "5 coffres actifs au depart")
	var maudit_depart := false
	for chest in butin.chests:
		if chest.kind == "maudit":
			maudit_depart = true
	check(not maudit_depart, "pas de maudit dans les premiers coffres")
	check(scene.sounds.has("coins") and scene.sounds.has("murmur"),
		"sons butin enregistres")

	# Glint : taille angulaire, plus grand de loin.
	var chest: Dictionary = butin.chests[0]
	scene.cam.global_position = chest.pos + Vector3(4, 2, 0)
	butin.update_visual()
	var glint_near: float = (chest.glint as Node3D).scale.x
	scene.cam.global_position = chest.pos + Vector3(160, 20, 0)
	butin.update_visual()
	var glint_far: float = (chest.glint as Node3D).scale.x
	check(glint_far > glint_near * 3.0,
		"glint loin %.2f > pres %.2f" % [glint_far, glint_near])

	# Cycle joueur : prendre, mains pleines, lacher, reprendre, livrer.
	fps.mode = "world"
	fps.world_pos = chest.pos + Vector3(1.4, 0, 0)
	fps.station = ""
	check(butin.prompt_text().begins_with("F >"),
		"prompt prise : " + butin.prompt_text())
	fps.interact()
	check(butin.player_carrying(), "coffre pris avec F")
	check(butin.speed_cap("world") <= 3.7 and butin.speed_cap("swim") <= 2.7,
		"pas de sprint, nage ralentie")
	var equipped_before: String = fps.equipped
	fps.equip("sniper")
	check(fps.equipped == equipped_before, "arme bloquee mains pleines")
	var ammo_before: int = fps.ammo.pistol
	fps.attack()
	check(int(fps.ammo.pistol) == ammo_before, "tir bloque mains pleines")
	var second: Dictionary = butin.spawn_chest_at(
		fps.player_world_pos() + Vector3(1, 0, 0), "commun")
	fps.interact()
	check(butin.player_chest().id == chest.id,
		"un seul coffre porte a la fois")
	fps.handle_input(_key(KEY_X))
	check(not butin.player_carrying(), "coffre lache avec X")
	for i in 40:
		scene._process(0.05)
	check(chest.state == "sol", "coffre lache pose au sol : " + chest.state)
	fps.world_pos = chest.pos + Vector3(1.2, 0, 0)
	fps.interact()
	check(butin.player_carrying(), "coffre repris")
	var value: int = chest.value
	fps.world_pos = Vector3(scene.bases[0].x + 10.0, 5.95, scene.bases[0].y)
	for i in 6:
		scene._process(0.05)
	check(chest.state == "livre", "coffre livre au fort")
	check(int(butin.or_equipe[0]) == value,
		"or equipe +%d" % value)
	check(int(butin.renommee[0]) > 0, "renommee gagnee")
	check(not butin.respawn_queue.is_empty(), "respawn programme")
	check(butin.banner_suffix().contains("OR"), "banniere or contextuelle")

	# Cargaison de pont : pose sur le pont, livraison au mouillage.
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.local_pos = Vector3(0, fps.deck_y(-6.0), -6.0)
	var deck_chest: Dictionary = butin.spawn_chest_at(
		fps.player_world_pos() + Vector3(0, 0, 1.0), "rare")
	fps.interact()
	check(butin.player_carrying(), "coffre pris sur le pont")
	fps.handle_input(_key(KEY_X))
	check(deck_chest.state == "pont" and int(deck_chest.aboard) == 0,
		"coffre pose en cargaison de pont")
	var or_before: int = butin.or_equipe[0]
	scene.ships[0].pos = scene.bases[0] + Vector2(30, 0)
	for i in 6:
		scene._process(0.05)
	check(deck_chest.state == "livre"
		and int(butin.or_equipe[0]) > or_before,
		"cargaison livree au mouillage")

	# Flottaison, recuperation, naufrage lent, perte.
	var wet: Dictionary = butin.spawn_chest_at(
		Vector3(20, 1.6, 18), "commun", "tombe")
	for i in 30:
		butin.update(0.1)
	check(wet.state == "flotte", "coffre lache en mer flotte")
	fps.mode = "swim"
	fps.world_pos = wet.pos + Vector3(1.0, 0.3, 0)
	fps.interact()
	check(butin.player_carrying(), "coffre flottant recuperable")
	fps.handle_input(_key(KEY_X))
	for i in 30:
		butin.update(0.1)
	check(wet.state == "flotte", "coffre relache reflotte")
	wet.float_t = 0.05
	butin.update(0.1)
	check(wet.state == "coule", "coffre coule lentement apres flottaison")
	for i in 220:
		butin.update(0.1)
	check(wet.state == "perdu", "coffre perdu dans les profondeurs")

	# Maudit : valeur, lenteur, prompt murmure.
	fps.mode = "world"
	# Spot isole : aucun autre coffre a portee de prompt.
	var cursed_pos: Vector3 = butin.spots[0].pos
	var best_iso := -1.0
	for spot in butin.spots:
		var iso := 1.0e9
		for other in butin.chests:
			if other.state in ["sol", "flotte", "pont"]:
				iso = minf(iso, spot.pos.distance_to(other.pos))
		if iso > best_iso:
			best_iso = iso
			cursed_pos = spot.pos
	fps.world_pos = cursed_pos + Vector3(1.3, 0, 0)
	var cursed: Dictionary = butin.spawn_chest_at(cursed_pos, "maudit")
	check(butin.prompt_text().contains("murmure"),
		"prompt maudit : " + butin.prompt_text())
	fps.interact()
	check(butin.player_carrying() and int(cursed.value) == 450,
		"maudit pris, 450 or")
	check(butin.speed_cap("world") <= 2.9 and butin.climb_factor() < 0.5,
		"maudit ralentit plus")
	fps.handle_input(_key(KEY_X))
	for i in 40:
		butin.update(0.05)

	# Conflit drapeau : mains pleines dans l'autre sens.
	fps.world_pos = cursed.pos + Vector3(1.2, 0, 0)
	fps.carrying = true
	fps.interact()
	check(not butin.player_carrying(), "drapeau porte bloque le coffre")
	fps.carrying = false

	# Bot navire chasseur : prise a la chaloupe puis livraison.
	for ship in scene.ships:
		ship.role_timer = 9999.0
	var bot_ship: Dictionary = scene.ships[3]
	bot_ship.role = "attaquant"
	bot_ship.hp = 100.0
	var bot_chest: Dictionary = butin.spawn_chest(1, "rare")
	butin.force_assign_bot(bot_ship, bot_chest)
	var approach: Vector2 = bot_chest.approach
	var out_dir := (approach - Vector2(bot_chest.pos.x,
		bot_chest.pos.z)).normalized()
	bot_ship.pos = approach + out_dir * 55.0
	bot_ship.heading = atan2(-out_dir.x, out_dir.y)
	bot_ship.speed = 8.0
	var or_red_before: int = butin.or_equipe[1]
	var steps := 0
	while bot_chest.state != "porte_navire" and steps < 900:
		scene._process(0.1)
		steps += 1
	check(bot_chest.state == "porte_navire",
		"bot navire a pris le coffre en %d pas" % steps)
	bot_ship.pos = scene.bases[1] + Vector2(-30, 0)
	for i in 6:
		scene._process(0.05)
	check(bot_chest.state == "livre"
		and int(butin.or_equipe[1]) > or_red_before,
		"bot navire a livre au fort rouge")

	# Garde de fort porteur : coffre tombe pres du fort rouge.
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.local_pos = Vector3(0, fps.deck_y(-6.0), -6.0)
	scene.ships[0].pos = scene.bases[0] + Vector2(42, 0)
	var guard_chest: Dictionary = butin.spawn_chest_at(
		fps.fort_local_to_world(1, Vector2(7.4, 0.0)), "commun")
	or_red_before = butin.or_equipe[1]
	steps = 0
	while guard_chest.state != "livre" and steps < 900:
		scene._process(0.1)
		steps += 1
	check(guard_chest.state == "livre"
		and int(butin.or_equipe[1]) > or_red_before,
		"garde porteur a livre en %d pas" % steps)

	# Respawn effectif puis reset de manche.
	var spawn_before: int = butin.spawn_count
	butin.respawn_queue.append(0.01)
	for i in 10:
		butin.update(0.1)
	check(butin.spawn_count > spawn_before or butin.active_count() >= 5,
		"nouveau coffre apparu")
	scene._restart()
	check(butin.or_equipe == [0, 0] and butin.active_count() == 5
		and not butin.player_carrying(),
		"reset manche : or zero, 5 coffres")

	print("BUTIN checks=%d failures=%d" % [checks, failures])
	if failures == 0:
		print("BUTIN TESTS OK")
		quit(0)
	else:
		print("BUTIN TESTS FAILURES ", failures)
		quit(1)
