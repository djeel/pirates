extends SceneTree
## Smoke mer vivante et secrets : AABB des modeles pipeline,
## budgets par qualite, trajectoires, ramassage, livraison au
## fort, perte a la mort, reapparition, reset de manche.
## Usage : godot --headless --path . -s tests/mer_vivante_smoke.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("OK ", label)
	else:
		failures += 1
		push_error("ECHEC " + label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var Assets = load("res://scripts/ctf/assets_mer.gd")
	# AABB et orientation des modeles, conventions assets_lib.
	var gull: AABB = Assets.gull_mesh().get_aabb()
	check(gull.size.x > 1.9 and gull.size.x > gull.size.z,
		"mouette envergure sur X %.2f x %.2f" % [gull.size.x, gull.size.z])
	check(gull.position.z < -0.7, "bec mouette vers -Z")
	var fish: AABB = Assets.fish_mesh().get_aabb()
	check(fish.size.z > 0.75 and fish.size.z > fish.size.x * 3.0,
		"poisson longueur sur Z %.2f" % fish.size.z)
	check(fish.position.z < -0.3, "museau poisson vers -Z")
	var turtle: Dictionary = Assets.turtle_meshes()
	var tbody: AABB = turtle.body.get_aabb()
	check(tbody.size.z > 1.9 and tbody.position.z < -1.05,
		"tortue tete vers -Z, longueur %.2f" % tbody.size.z)
	for kind in ["crane_dore", "gemme", "bouteille", "calice",
			"perle_noire"]:
		var aabb: AABB = Assets.secret_mesh(kind).get_aabb()
		check(aabb.position.y > -0.02 and aabb.size.y > 0.3
			and aabb.size.y < 0.75,
			"secret %s pose au sol, hauteur %.2f" % [kind, aabb.size.y])

	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	root.add_child(scene)
	await create_timer(0.4).timeout
	var mer: Node = scene.mer
	check(mer != null, "module mer cree par main")
	check(mer.secrets.size() == 5, "5 secrets")
	check(mer.flocks.size() == 5, "5 volees sur les grandes iles")
	check(mer.schools.size() == 4, "4 bancs de poissons")
	check(mer.turtles.size() == 2, "2 tortues")
	for s in mer.secrets:
		var pos: Vector3 = s.node.position
		check(pos.y > 0.5 and s.state == "cache",
			"secret %s pose a y=%.2f" % [s.kind, pos.y])

	# Budgets par qualite, instances visibles reelles.
	for spec in [["basse", 5, 24, 4, 1], ["normale", 15, 64, 8, 2],
			["haute", 25, 96, 12, 2]]:
		mer.set_quality(spec[0])
		var gulls := 0
		for mmi in mer.gull_mmi:
			gulls += mmi.multimesh.visible_instance_count
		var turtles := 0
		for t in mer.turtles:
			if t.node.visible:
				turtles += 1
		check(gulls == spec[1]
			and mer.fish_mmi.multimesh.visible_instance_count == spec[2]
			and mer.jump_mmi.multimesh.visible_instance_count == spec[3]
			and turtles == spec[4],
			"qualite %s : %d mouettes, %d poissons, %d sauts, %d tortues"
			% [spec[0], gulls, spec[2], spec[3], turtles])
	mer.set_quality("normale")
	print("MER_STATS ", mer.stats())

	# Trajectoires apres quelques frames.
	scene.game_state = "playing"
	for i in 10:
		mer._process(1.0 / 30.0)
	var gpos: Vector3 = mer.gull_transform(0).origin
	var flock_center: Vector3 = mer.flocks[0].center
	check(absf(gpos.y - flock_center.y) < 6.0
		and Vector2(gpos.x, gpos.z).distance_to(
			Vector2(flock_center.x, flock_center.z)) > 8.0,
		"mouette en cercle au-dessus de son ile")
	var fpos: Vector3 = mer.fish_transform(0).origin
	check(fpos.y < -0.3 and fpos.y > -2.2,
		"poisson de banc sous la surface y=%.2f" % fpos.y)
	var tpos: Vector3 = mer.turtles[0].node.position
	check(tpos.y < 0.15 and tpos.y > -0.6,
		"tortue a fleur d'eau y=%.2f" % tpos.y)
	# Saut force pres d'une coque, arc au-dessus de l'eau.
	var jumper: Dictionary = mer.jumpers[0]
	mer._start_jump(jumper)
	mer._update_jumpers(0.45)
	var jpos: Vector3 = jumper.pos
	check(jpos.y > 0.5, "poisson en plein saut y=%.2f" % jpos.y)

	# Ramassage, un seul a la fois, prompt branche.
	var fps: Node = scene.fps
	fps.mode = "world"
	var secret: Dictionary = mer.secrets[0]
	fps.world_pos = secret.node.position + Vector3(1.2, 0.4, 0)
	check(mer.prompt_text() != "", "prompt secret affiche")
	check(mer.try_pickup(), "ramassage secret")
	check(not mer.carried.is_empty() and not secret.node.visible,
		"secret porte, recoin vide")
	check(mer.prompt_text() == "", "prompt vide pendant transport")
	var secret2: Dictionary = mer.secrets[1]
	fps.world_pos = secret2.node.position + Vector3(1.0, 0.4, 0)
	check(not mer.try_pickup(), "deuxieme secret refuse, mains pleines")
	# Livraison au fort violet.
	fps.world_pos = Vector3(scene.bases[0].x + 8.0, 6.0, scene.bases[0].y)
	mer._process(0.016)
	check(mer.carried.is_empty()
		and mer.gold_secrets == int(secret.value)
		and mer.delivered_count == 1 and secret.state == "livre",
		"livraison au fort +%d or" % int(secret.value))
	# Reapparition au recoin apres delai.
	secret.respawn_t = 0.01
	mer._process(0.05)
	check(secret.state == "cache" and secret.node.visible
		and secret.node.position == secret.home,
		"secret reapparu a son recoin")
	# Perte a la mort, puis reset de manche.
	fps.world_pos = secret2.node.position + Vector3(1.0, 0.4, 0)
	check(mer.try_pickup(), "ramassage deuxieme secret")
	fps.world_pos = Vector3(0, 1.0, 40)
	fps.dead_t = 2.0
	mer._process(0.016)
	check(mer.carried.is_empty() and secret2.node.visible
		and secret2.state == "cache", "secret perdu a la mort, sur place")
	fps.dead_t = 0.0
	mer.reset_match()
	check(mer.gold_secrets == 0 and mer.delivered_count == 0
		and secret2.node.position == secret2.home,
		"reset manche : or a zero, secrets rentres")

	if failures > 0:
		print("MER_VIVANTE_SMOKE ECHECS=", failures)
		quit(1)
		return
	print("MER_VIVANTE_SMOKE OK")
	quit(0)
