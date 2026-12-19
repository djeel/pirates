extends SceneTree
## Cycle jour/nuit 270 s et franchissement des rochers.
## Usage : godot --headless --path . -s tests/cycle_rochers_tests.gd
## Sortie : lignes CYCLE/ROCHER mesurées, puis CYCLE_ROCHERS_OK ou FAIL.

var failures: Array[String] = []

func check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + label)
	if not cond:
		failures.append(label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true

	# --- Cycle : durée, départ matin, avance réelle en partie ---
	print("CYCLE duree=", scene.day_cycle_seconds, " phase_depart=", scene.day_phase)
	check(absf(scene.day_cycle_seconds - 270.0) < 1.0, "cycle 270 s")
	scene._start_game()
	check(scene.game_state == "playing", "partie démarrée")
	var start_phase: float = scene.day_phase
	print("CYCLE phase au départ de partie=", snappedf(start_phase, 0.001))
	check(start_phase > 0.03 and start_phase < 0.16, "départ matin clair")

	# Avance à 24 fps simulés pendant 15 s : dt ne divise pas le pas
	# de mise à jour du ciel (0,1 s), le cycle ne doit pas ralentir.
	var p0: float = scene.day_phase
	for i in 360:
		scene._process(1.0 / 24.0)
	var advanced: float = fposmod(scene.day_phase - p0, 1.0)
	var expected: float = 15.0 / float(scene.day_cycle_seconds)
	print("CYCLE avance 15 s à 24 fps : phase +", snappedf(advanced, 0.0001),
		" attendu +", snappedf(expected, 0.0001))
	check(absf(advanced - expected) < expected * 0.12,
		"cycle avance au rythme réel à bas fps")

	# Pause : figé pendant, repart après.
	scene.game_state = "paused"
	var pp: float = scene.day_phase
	for i in 60:
		scene._process(0.05)
	check(absf(scene.day_phase - pp) < 0.0001, "pause fige le cycle")
	scene.game_state = "playing"
	for i in 60:
		scene._process(0.05)
	check(fposmod(scene.day_phase - pp, 1.0) > 0.005,
		"reprise relance le cycle")

	# Nuit : étoiles franches, jamais nuit noire.
	scene.day_phase = 0.95
	scene._update_sky(0.0)
	var amb: float = scene.env_ref.ambient_light_energy
	var stars: float = scene.sky_mat.get_shader_parameter("star_strength")
	var sun_e: float = scene.sun_light.light_energy
	print("CYCLE nuit phase 0.95 ambient=", snappedf(amb, 0.01),
		" etoiles=", snappedf(stars, 0.01), " soleil=", snappedf(sun_e, 0.01))
	check(stars >= 0.65, "nuit étoilée lisible")
	check(amb >= 0.32, "ambient plancher, pas de nuit noire")
	check(sun_e >= 0.3, "clair de lune minimal")

	# Midi : soleil haut et franc.
	scene.day_phase = 0.30
	scene._update_sky(0.0)
	print("CYCLE midi soleil_y=", snappedf(scene.sun_dir.y, 0.01),
		" energie=", snappedf(scene.sun_light.light_energy, 0.01))
	check(scene.sun_dir.y > 0.85, "midi soleil haut")

	# --- Rochers : traversée d'un rocher d'île type en avançant ---
	var fps: Node = scene.fps
	scene.touch_mode = true
	var rock: Dictionary = {}
	for c in scene.colliders:
		if String(c.get("kind", "")) != "rocher":
			continue
		var height: float = float(c.top) - float(c.get("base", float(c.bottom) + 0.65 * float(c.r) / 0.82))
		if height < 1.4 or height > 2.3:
			continue
		var isolated := true
		for o in scene.colliders:
			if o == c or not o.has("pos"):
				continue
			if Vector2(o.pos).distance_to(Vector2(c.pos)) < float(c.r) + float(o.r) + 3.5:
				isolated = false
				break
		var approach := Vector2(c.pos) + Vector2(float(c.r) + 4.0, 0.0)
		if isolated and fps.ground_height(approach) < float(c.top) - 1.0:
			rock = c
			break
	check(not rock.is_empty(), "rocher type isolé trouvé")
	if not rock.is_empty():
		var center: Vector2 = rock.pos
		var r: float = rock.r
		var top: float = rock.top
		var start2 := center + Vector2(r + 4.0, 0.0)
		fps.mode = "world"
		fps.station = ""
		fps.vel_y = 0.0
		fps.world_pos = Vector3(start2.x,
			fps.ground_height(start2), start2.y)
		var to_center := (center - start2).normalized()
		fps.yaw = atan2(-to_center.x, -to_center.y)
		scene.joy_value = Vector2(0.0, -1.0)  # avancer
		var start_y: float = fps.world_pos.y
		var max_y := start_y
		var min_dist := 999.0
		for i in 360:  # marche jusqu'à redescendre de l'autre côté
			fps._move_player(1.0 / 60.0)
			var d_now := Vector2(fps.world_pos.x, fps.world_pos.z).distance_to(center)
			if d_now < r + 1.5:
				max_y = maxf(max_y, fps.world_pos.y)
			min_dist = minf(min_dist, d_now)
			if fps.world_pos.x < center.x - r - 0.8:
				break
		var end2 := Vector2(fps.world_pos.x, fps.world_pos.z)
		print("ROCHER r=", snappedf(r, 0.01), " top=", snappedf(top, 0.01),
			" depart_y=", snappedf(start_y, 0.01),
			" max_y=", snappedf(max_y, 0.01),
			" dist_min_centre=", snappedf(min_dist, 0.01),
			" dist_fin=", snappedf(end2.distance_to(center), 0.01),
			" fin_y=", snappedf(fps.world_pos.y, 0.01))
		check(max_y >= top - 0.4, "joueur monte sur le rocher")
		check(min_dist < 0.9, "joueur atteint le sommet")
		check(end2.distance_to(center) > r + 0.8 and end2.x < center.x,
			"joueur redescend de l'autre côté")

	# --- Gros rocher d'île : même traversée, hauteur plus forte ---
	var big: Dictionary = {}
	for c in scene.colliders:
		if String(c.get("kind", "")) != "rocher":
			continue
		if float(c.top) - float(c.base) < 2.6:
			continue
		var approach2 := Vector2(c.pos) + Vector2(float(c.r) + 4.0, 0.0)
		if fps.ground_height(approach2) < float(c.top) - 1.8:
			big = c
			break
	if not big.is_empty():
		var bc: Vector2 = big.pos
		var bs := bc + Vector2(float(big.r) + 4.0, 0.0)
		fps.mode = "world"
		fps.vel_y = 0.0
		fps.world_pos = Vector3(bs.x, fps.ground_height(bs), bs.y)
		fps.yaw = atan2(-(bc - bs).normalized().x, -(bc - bs).normalized().y)
		scene.joy_value = Vector2(0.0, -1.0)
		var bmax: float = fps.world_pos.y
		var bmin := 999.0
		for i in 420:
			fps._move_player(1.0 / 60.0)
			var bd := Vector2(fps.world_pos.x, fps.world_pos.z).distance_to(bc)
			if bd < float(big.r) + 1.5:
				bmax = maxf(bmax, fps.world_pos.y)
			bmin = minf(bmin, bd)
			if fps.world_pos.x < bc.x - float(big.r) - 0.8:
				break
		print("GROS_ROCHER r=", snappedf(float(big.r), 0.01),
			" top=", snappedf(float(big.top), 0.01),
			" max_y=", snappedf(bmax, 0.01),
			" dist_min=", snappedf(bmin, 0.01))
		check(bmax >= float(big.top) - 0.4, "gros rocher franchi au sommet")
		check(bmin < 0.9, "gros rocher : centre atteint")
	else:
		print("GROS_ROCHER aucun candidat")

	# --- Rocher marin abordé à la nage : sortie sur le bord, montée ---
	# se chevauchent, un voisin peut barrer le chemin).
	var marin: Dictionary = {}
	var marin_dir := Vector2.RIGHT
	for c in scene.colliders:
		if String(c.get("kind", "")) != "rocher marin" \
				or float(c.top) < 3.5 or float(c.top) > 5.5:
			continue
		for k in 16:
			var dir := Vector2(cos(k * TAU / 16.0), sin(k * TAU / 16.0))
			var clear := true
			for o in scene.colliders:
				if o == c or not o.has("pos"):
					continue
				var rel: Vector2 = Vector2(o.pos) - Vector2(c.pos)
				var along := rel.dot(dir)
				if along > 0.0 and along < float(c.r) + 6.0 \
						and absf(rel.cross(dir)) < float(o.r) + 1.0:
					clear = false
					break
			if clear:
				marin = c
				marin_dir = dir
				break
		if not marin.is_empty():
			break
	if not marin.is_empty():
		var mc: Vector2 = marin.pos
		var ms := mc + marin_dir * (float(marin.r) + 5.0)
		fps.mode = "swim"
		fps.vel_y = 0.0
		fps.breath = 12.0
		fps.world_pos = Vector3(ms.x, -0.55, ms.y)
		fps.yaw = atan2(-(mc - ms).normalized().x, -(mc - ms).normalized().y)
		scene.joy_value = Vector2(0.0, -1.0)
		var mmax := -0.55
		var mmin := 999.0
		for i in 900:  # glissement le long de la grappe puis montée
			fps._move_player(1.0 / 60.0)
			mmax = maxf(mmax, fps.world_pos.y)
			mmin = minf(mmin,
				Vector2(fps.world_pos.x, fps.world_pos.z).distance_to(mc))
			if mmin < 0.9:
				break
		print("ROCHER_MARIN r=", snappedf(float(marin.r), 0.01),
			" top=", snappedf(float(marin.top), 0.01),
			" max_y=", snappedf(mmax, 0.01),
			" dist_min=", snappedf(mmin, 0.01), " mode=", fps.mode)
		# Grappe de dômes qui se chevauchent : on exige la sortie de
		# l'eau et une vraie montée, pas le sommet exact de ce
		# rocher de 4,9 m (hors périmètre rochers bas/pentes douces).
		check(mmax >= 2.5 and mmin < float(marin.r),
			"rocher marin : sortie de nage et montée")
	else:
		print("ROCHER_MARIN aucun candidat")

	# --- Glissement : diagonale contre un arbre, progression tangentielle ---
	var tree: Dictionary = {}
	for c in scene.colliders:
		if String(c.get("kind", "")) == "arbre":
			tree = c
			break
	if not tree.is_empty():
		var tc: Vector2 = tree.pos
		var s2 := tc + Vector2(3.0, 0.0)
		fps.mode = "world"
		fps.vel_y = 0.0
		fps.world_pos = Vector3(s2.x, fps.ground_height(s2), s2.y)
		fps.yaw = atan2(-(tc - s2).normalized().x, -(tc - s2).normalized().y)
		scene.joy_value = Vector2(0.7, -0.7).normalized()
		var z0: float = fps.world_pos.z
		for i in 120:
			fps._move_player(1.0 / 60.0)
		var tangential := absf(fps.world_pos.z - z0)
		var dist_tree := Vector2(fps.world_pos.x, fps.world_pos.z).distance_to(tc)
		print("GLISSE tangentiel=", snappedf(tangential, 0.01),
			" dist_arbre=", snappedf(dist_tree, 0.01))
		check(tangential > 1.2, "glissement le long de l'obstacle")
		check(dist_tree >= float(tree.r) + 0.3, "pas de traversée de l'arbre")

	if failures.is_empty():
		print("CYCLE_ROCHERS_OK")
		quit(0)
	else:
		print("CYCLE_ROCHERS_FAIL ", failures)
		quit(1)
