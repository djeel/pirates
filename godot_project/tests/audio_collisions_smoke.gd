extends SceneTree
## Smoke dedie audio spatial + monde et collisions.
## Usage : godot --headless --path . -s tests/audio_collisions_smoke.gd
## Echec = code de sortie 1 et ligne AC FAIL.

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("AC OK ", label)
	else:
		failures += 1
		print("AC FAIL ", label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout

	# --- Colliders : enregistrement et grille ---
	print("AC colliders=", scene.colliders.size(),
		" cellules=", scene.collider_grid.size(),
		" obstacles_coques=", scene.ship_obstacles.size())
	check(scene.colliders.size() > 300 and scene.colliders.size() < 520,
		"nombre de colliders borne")
	var kinds := {}
	for c in scene.colliders:
		kinds[c.kind] = int(kinds.get(c.kind, 0)) + 1
	print("AC kinds=", kinds)
	for k in ["palmier", "arbre", "rocher", "fort", "mur", "batiment",
			"mat", "phare", "rocher marin"]:
		check(int(kinds.get(k, 0)) > 0, "colliders presents : " + k)
	var local: Array = scene._collider_candidates(
		Vector2(-2, -2), Vector2(2, 2))
	check(local.size() < scene.colliders.size() / 4,
		"grille : requete locale tres inferieure au total")

	# --- resolve_colliders : cercle, top, bottom ---
	var c0: Dictionary = scene.colliders[0]
	var inside := Vector3(c0.pos.x, float(c0.bottom) + 0.1, c0.pos.y)
	var pushed: Vector3 = scene.resolve_colliders(inside)
	check(Vector2(pushed.x, pushed.z).distance_to(c0.pos)
			>= float(c0.r) + 0.40,
		"resolve pousse hors du cercle avec rayon joueur")
	var above := Vector3(c0.pos.x, float(c0.top) + 1.0, c0.pos.y)
	check(scene.resolve_colliders(above).distance_to(above) < 0.01,
		"resolve ignore au-dessus du top")
	var below := Vector3(c0.pos.x, float(c0.bottom) - 2.0, c0.pos.y)
	check(scene.resolve_colliders(below).distance_to(below) < 0.01,
		"resolve ignore sous le bottom (nage profonde)")

	# --- Porte des deux forts : couloir et traversee simulee ---
	for team in 2:
		var bp: Vector2 = scene.bases[team]
		var dir_c := 1.0 if team == 0 else -1.0
		var free_lo := -5.5
		var free_hi := -5.5
		var v := -8.0
		while v <= -3.0:
			var p := Vector3(bp.x + dir_c * 10.5, 5.95, bp.y + v)
			if scene.resolve_colliders(p).distance_to(p) < 0.01:
				free_lo = minf(free_lo, v)
				free_hi = maxf(free_hi, v)
			v += 0.05
		print("AC porte equipe ", team, " couloir libre=",
			snappedf(free_hi - free_lo, 0.01), " m")
		check(free_hi - free_lo > 1.0,
			"porte equipe %d couloir libre > 1 m" % team)
		var pos := Vector3(bp.x + dir_c * 16.0, 5.95, bp.y - 5.5)
		var u := 16.0
		while u > 7.5:
			u -= 0.15
			pos.x = bp.x + dir_c * u
			pos = scene.resolve_colliders(pos)
		check(absf(pos.z - (bp.y - 5.5)) < 1.2,
			"porte equipe %d traversee sans blocage ni deviation" % team)

	# --- Drapeau : socle solide, prise a 4,2 m toujours possible ---
	for team in 2:
		var bp2: Vector2 = scene.bases[team]
		var mast := Vector2(bp2.x + 10.0, bp2.y)
		var reachable := 0
		for k in 8:
			var a := TAU * float(k) / 8.0
			var p2 := mast + Vector2(cos(a), sin(a)) * 3.0
			var rp: Vector3 = scene.resolve_colliders(
				Vector3(p2.x, 5.95, p2.y))
			if Vector2(rp.x, rp.z).distance_to(mast) < 4.2:
				reachable += 1
		check(reachable >= 4,
			"drapeau equipe %d accessible (points %d/8)" % [team, reachable])

	# --- Segment bloque : mur, arbre, au-dessus libre, tunneling ---
	var bpv: Vector2 = scene.bases[0]
	check(scene.segment_blocked_colliders(
			Vector3(bpv.x, 7.0, bpv.y + 14.0),
			Vector3(bpv.x, 7.0, bpv.y + 5.0)),
		"segment bloque par mur du fort")
	check(not scene.segment_blocked_colliders(
			Vector3(bpv.x, 12.5, bpv.y + 14.0),
			Vector3(bpv.x, 12.5, bpv.y + 5.0)),
		"segment libre au-dessus du mur et des toits")
	var palm: Dictionary = {}
	for c in scene.colliders:
		if c.kind == "palmier":
			palm = c
			break
	var py := float(palm.bottom) + 2.0
	check(scene.segment_blocked_colliders(
			Vector3(palm.pos.x - 3.1, py, palm.pos.y),
			Vector3(palm.pos.x + 3.1, py, palm.pos.y), 0.30),
		"boulet balaye : pas de tunneling a travers un palmier")
	check(not scene.segment_blocked_colliders(
			Vector3(palm.pos.x - 3.1, float(palm.top) + 1.0, palm.pos.y),
			Vector3(palm.pos.x + 3.1, float(palm.top) + 1.0, palm.pos.y), 0.30),
		"segment libre au-dessus du palmier")

	# --- Gardes de fort solides apres update ---
	var guard: Dictionary = {}
	for c in scene.fps.crew:
		if c.fort == 1:
			guard = c
			break
	guard.world = Vector3(scene.bases[1].x + 6.0, 5.95,
		scene.bases[1].y - 4.2)
	scene.fps._update_crew(0.016)
	check(scene.resolve_colliders(guard.world).distance_to(guard.world) < 0.05,
		"garde de fort pousse hors du donjon")

	# --- Quai praticable et obstacles coques ---
	check(scene.ship_obstacles.size() >= 12, "quais et bouees en obstacles coques")
	check(absf(scene.fps.ground_height(
			Vector2(scene.bases[0].x + 30.0, 15.0)) - 1.95) < 0.01,
		"sol du quai violet a 1,95")

	# --- Audio spatial : coques, rivages, Doppler, phases ---
	var hull := 0
	var shore := 0
	var pitches := {}
	for em in scene.wave_emitters:
		pitches[snappedf(em.pitch_scale, 0.001)] = true
		if em.get_meta("kind") == "coque":
			hull += 1
			check(em.doppler_tracking
					== AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP,
				"doppler coque en idle step")
			check(em.unit_size == 5.0 and em.max_distance == 80.0
					and em.get_meta("base_volume_db") == -19.0,
				"coque unit 5, max 80, base -19 dB")
		else:
			shore += 1
			check(em.unit_size == 7.0 and em.max_distance == 85.0
					and em.get_meta("base_volume_db") == -16.0,
				"rivage unit 7, max 85, base -16 dB")
	print("AC emetteurs coque=", hull, " rivage=", shore,
		" pitchs distincts=", pitches.size())
	check(hull == 12 and shore == 11, "12 emetteurs coque, 11 rivages")
	check(pitches.size() > 5, "phases et pitchs decorreles")
	scene.cam.position = Vector3(0, 8, -60)
	scene._update_shore_emitters()
	for se in scene.shore_emitters:
		var ep: Vector3 = (se.node as Node3D).position
		var d := Vector2(ep.x, ep.z).distance_to(se.pos)
		# Contour de cote reel : distance variable selon baie ou
		# pointe, mais toujours sur le rivage, jamais au centre.
		var shore_h: float = scene.ground_height_world(
			Vector2(ep.x, ep.z))
		check(d > float(se.r) * 0.40 and d < float(se.r) * 1.06
			and shore_h > -2.4 and shore_h < 1.2,
			"emetteur rivage sur le bord, pas au centre")
		break
	check(scene.wind_player != null, "vent avec reference gardee")

	# Ducking underwater : vent, vagues, musique plongent puis reviennent.
	scene.wind_strength = 1.22
	scene.set_underwater_audio(true)
	for i in 20:
		scene._update_ambience(0.1)
	check(scene.wind_player.volume_db < -30.0, "vent duck sous l'eau")
	check(scene.wave_emitters[0].volume_db < -25.0, "vagues duck sous l'eau")
	check(scene.music_player.volume_db < -20.0, "musique duck sous l'eau")
	scene.set_underwater_audio(false)
	for i in 20:
		scene._update_ambience(0.1)
	check(scene.wind_player.volume_db > -24.0, "vent revient a l'air libre")
	check(scene.wave_emitters[0].volume_db > -23.0, "vagues reviennent au niveau contexte")

	# One-shot spatial : unit_size canon, audible a distance.
	scene._play("cannon", Vector3.ZERO, -4.0)
	var last: Node = scene.get_child(scene.get_child_count() - 1)
	check(last is AudioStreamPlayer3D and last.unit_size == 16.0,
		"canon one-shot unit_size 16")

	# --- Underwater joueur : hysteresis, fondu, stop propre ---
	scene.game_state = "playing"
	scene.fps.mode = "swim"
	scene.fps.world_pos = Vector3(30, -3.0, 30)
	scene.fps.update(0.1)
	check(scene.fps.underwater_audio_on and scene.underwater_audio,
		"underwater actif en plongee")
	check(scene.fps.under_player.playing, "boucle underwater joue")
	scene.fps.mode = "world"
	scene.fps.world_pos = Vector3(30, 3.0, 30)
	scene.fps.vel_y = 0.0
	for i in 30:
		scene.fps.update(0.1)
	check(not scene.fps.underwater_audio_on and not scene.underwater_audio,
		"underwater coupe a l'air libre")
	scene.fps.stop_loop_audio()
	check(not scene.fps.under_player.playing
			and not scene.fps.walk_player.playing,
		"stop_loop_audio coupe pas et underwater")

	# --- Boulet reel : splash sur houle, mort dans l'eau ---
	var saved_islands: Array = scene.islands.duplicate()
	var node := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.42
	sph.height = 0.84
	node.mesh = sph
	node.position = Vector3(30, 0.6, 30)
	scene.add_child(node)
	scene.balls.append({"node": node, "trail": null,
		"vel": Vector3(0, -12, 0), "team": 0, "owner": 0,
		"life": 2.0, "age": 1.0})
	for i in 10:
		if scene.balls.is_empty():
			break
		scene._process(1.0 / 30.0)
	check(scene.balls.is_empty(), "boulet meurt au splash sur la houle")
	scene.islands = saved_islands

	# --- Performance grille : resolve et segment en masse ---
	var t0 := Time.get_ticks_msec()
	var acc := 0.0
	for i in 2000:
		var p3 := Vector3(sin(float(i)) * 220.0, 5.95, cos(float(i) * 1.7) * 160.0)
		acc += scene.resolve_colliders(p3).x
	for i in 500:
		if scene.segment_blocked_colliders(
				Vector3(-220, 7, sin(float(i)) * 100.0),
				Vector3(220, 7, cos(float(i)) * 100.0)):
			acc += 1.0
	var elapsed := Time.get_ticks_msec() - t0
	print("AC perf 2000 resolve + 500 segments 440 m : ", elapsed,
		" ms acc=", snappedf(acc, 0.1))
	check(elapsed < 2000, "performance colliders grille")

	if failures == 0:
		print("AUDIO COLLISIONS SMOKE OK")
		quit(0)
	else:
		print("AUDIO COLLISIONS SMOKE FAILURES ", failures)
		quit(1)
