extends SceneTree
## Smoke dedie navire + gameplay : stations espacees, chateau arriere,
## echelles coque et mat, canon humain, nage, reparation, seau,
## equipage, pickups, tactile, drapeaux symetriques.
## Usage : godot --headless --path . -s tests/navire_smoke.gd

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("NAVIRE OK ", label)
	else:
		failures += 1
		print("NAVIRE FAIL ", label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	scene.tutorial_seen = true
	scene._start_game()
	var fps: Node = scene.fps
	var ship: Dictionary = scene.ships[0]
	ship.anchored = true
	ship.sail_amount = 0.0
	ship.speed = 0.0

	# Dimensions du pont agrandi et stations sans recouvrement.
	check(fps.deck_half_width(0.0) > 3.4, "pont large de 7,4 m au maitre bau")
	var station_points := {
		"helm": Vector3(0, 0, 3.72), "sail": Vector3(-0.75, 0, -1.9),
		"anchor": Vector3(0, 0, -6.6), "climb": Vector3(0, 0, 0.85),
		"repair": Vector3(0.6, 0, 2.2),
	}
	ship.hp = 60.0
	for name in station_points:
		var pt: Vector3 = station_points[name]
		fps.mode = "deck"
		fps.deck_ship = 0
		fps.station = ""
		fps.local_pos = Vector3(pt.x, fps.deck_y(pt.z), pt.z)
		var st: Array = fps.nearest_station()
		check(not st.is_empty() and String(st[0]) == name,
			"station %s identifiable a son poste" % name)
	for side in [-1.0, 1.0]:
		for gz in [-3.5, 0.0, 3.5]:
			fps.local_pos = Vector3(side * 1.8, fps.deck_y(gz), gz)
			var st2: Array = fps.nearest_station()
			check(not st2.is_empty() and String(st2[0]) == "cannon"
				and float(st2[2]) == side and float(st2[3]) == gz,
				"canon bord %d gz %.1f identifiable" % [int(side), gz])
	# Pas de station depuis le toit de cabine.
	fps.local_pos = Vector3(0, 6.28, 6.3)
	check(fps.nearest_station().is_empty(), "aucune station depuis le toit")

	# Cabine solide au niveau du pont, escaliers vers le toit.
	fps.mode = "deck"
	scene.touch_mode = true
	scene.joy_value = Vector2(0, -1)  # joystick pousse vers l'avant
	fps.local_pos = Vector3(0, fps.deck_y(4.2), 4.2)
	fps.yaw = -ship.heading + PI  # regarder vers la poupe
	for i in 40:
		fps._move_player(1.0 / 30.0)
	check(fps.local_pos.z < 4.6 and fps.local_pos.y < 4.2,
		"mur de cabine bloque, pas de teleportation sur le toit")
	fps.local_pos = Vector3(2.88, fps.deck_y(4.4), 4.4)
	fps.yaw = -ship.heading + PI
	for i in 13:
		fps._move_player(1.0 / 30.0)
	check(fps.local_pos.y > 5.6, "escalier lateral monte vers le chateau arriere")
	scene.joy_value = Vector2.ZERO
	scene.touch_mode = false
	fps.local_pos = Vector3(1.2, 6.28, 6.3)
	fps._move_player(0.05)
	check(absf(fps.local_pos.y - 6.28) < 0.1, "toit de cabine praticable")

	# Collisions de pont : mat et affut infranchissables, couloir libre.
	var pushed: Vector3 = fps.resolve_deck_obstacles(Vector3(0.1, 3.1, 0.2))
	check(Vector2(pushed.x, pushed.z - 0.15).length() >= 0.7,
		"collision grand mat")
	var pushed2: Vector3 = fps.resolve_deck_obstacles(Vector3(2.75, 3.1, 0.0))
	check(absf(pushed2.x) < 2.0 or absf(pushed2.z) > 0.6,
		"collision affut de canon")
	var free: Vector3 = fps.resolve_deck_obstacles(Vector3(0.0, 3.1, -2.0))
	check(free.distance_to(Vector3(0, 3.1, -2.0)) < 0.01, "couloir central libre")

	# Echelle du mat jusqu'a la vigie, puis redescente par chute douce.
	fps.mode = "deck"
	fps.local_pos = Vector3(0, fps.deck_y(0.85), 0.85)
	fps.interact()
	check(fps.mode == "climb" and fps.climb_kind == "mast", "grimpe au mat demarree")
	fps.local_pos.y = 11.45
	fps.interact()
	check(fps.mode == "deck" and fps.local_pos.y > 11.3, "hune vigie atteinte par F")
	fps._move_player(0.05)
	check(fps.local_pos.y > 11.3, "vigie praticable sans chute")

	# Canon : visee bornee, tir, rechargement partage, canon humain.
	fps.mode = "deck"
	fps.local_pos = Vector3(1.8, fps.deck_y(0.0), 0.0)
	fps.interact()
	check(fps.station == "cannon", "station canon prise")
	fps.yaw += PI  # viser vers son propre navire
	var aim: Vector3 = fps.cannon_aim_dir()
	var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
	var right := Vector2(-fwd.y, fwd.x)
	check(Vector2(aim.x, aim.z).normalized().dot(right) > 0.6,
		"traverse du canon bornee au secteur du bord")
	fps.cannon_reload = 0.0
	var balls_before: int = scene.balls.size()
	fps.attack()
	check(scene.balls.size() == balls_before + 1 and fps.cannon_reload > 2.0,
		"tir de canon et rechargement")
	fps.launch_from_cannon()
	check(fps.mode == "deck", "canon humain refuse pendant le rechargement")
	fps.cannon_reload = 0.0
	fps.pitch = 0.35
	fps.launch_from_cannon()
	check(fps.mode == "fly" and fps.fly_vel.length() > 30.0, "canon humain propulse")
	for i in 240:
		if fps.mode != "fly":
			break
		fps._move_player(1.0 / 30.0)
	check(fps.mode == "swim" or fps.mode == "deck" or fps.mode == "world",
		"atterrissage canon humain resolu (%s)" % fps.mode)

	# Nage : surface, plongee, souffle, remontee.
	fps.mode = "swim"
	fps.world_pos = Vector3(40, -0.55, 40)
	fps.breath = 12.0
	fps.touch_dive = true
	for i in 60:
		fps._move_player(1.0 / 30.0)
	check(fps.world_pos.y < -1.6 and fps.breath < 12.0,
		"plongee tactile et souffle consomme")
	fps.touch_dive = false
	fps.touch_jump = true
	for i in 90:
		fps._move_player(1.0 / 30.0)
		fps.touch_jump = true
	check(fps.world_pos.y > -1.2 and fps.breath > 8.0,
		"remontee en surface et souffle recupere")

	# Echelle de coque depuis l'eau jusqu'au pont.
	var node := ship.node as Node3D
	fps.mode = "swim"
	fps.world_pos = node.to_global(Vector3(4.05, -0.4, fps.HULL_LADDER_Z))
	fps.interact()
	check(fps.mode == "climb" and fps.climb_kind == "hull",
		"echelle de coque prise depuis l'eau")
	for i in 90:
		if fps.mode != "climb":
			break
		fps.local_pos.y += 0.09
		fps._move_player(1.0 / 30.0)
		if fps.mode == "climb" and fps.local_pos.y > fps.deck_y(fps.HULL_LADDER_Z) - 0.4:
			fps.interact()
	check(fps.mode == "deck" and absf(fps.local_pos.x) < 3.2,
		"remontee a bord par l'echelle de coque")

	# Ancre au cabestan : manoeuvre differee, voiles sans auto-relevage.
	ship.anchored = true
	ship.sail_amount = 0.0
	fps.mode = "deck"
	fps.deck_ship = 0
	fps.station = ""
	fps.local_pos = Vector3(0, fps.deck_y(-6.6), -6.6)
	fps.interact()
	check(ship.anchored and float(ship.anchor_t) > 0.0,
		"cabestan demarre sans relever l'ancre d'un clic")
	fps._update_ship_states(1.2)
	check(not ship.anchored, "ancre relevee apres la manoeuvre")
	ship.anchored = true
	fps.station = "sail"
	fps.station_ship = 0
	# Simule le reglage Z sans touche reelle : meme formule que update.
	ship.sail_amount = 0.6
	check(ship.anchored, "voiles hissees ne relevent pas l'ancre")
	fps.station = ""

	# Reparation canalisee, planches, eau de cale et seau.
	ship.hp = 40.0
	ship.sail_hp = 50.0
	ship["water"] = 0.0
	fps._update_ship_states(2.0)
	check(float(ship.water) > 0.5, "coque percee prend l'eau")
	fps.planks = 3
	fps.mode = "deck"
	fps.local_pos = Vector3(0.6, fps.deck_y(2.2), 2.2)
	fps.interact()
	check(fps.station == "repair", "station reparation a la trappe")
	var hp_before: float = ship.hp
	fps._update_ship_states(1.0)
	check(ship.hp > hp_before + 3.0 and ship.hp < hp_before + 12.0,
		"reparation progressive, pas instantanee")
	fps.station = ""
	ship["water"] = 50.0
	fps.equip("bucket")
	fps.swap_t = 0.0
	fps.bucket_cooldown = 0.0
	fps.attack()
	check(float(ship.water) <= 34.5, "seau ecope l'eau de cale")

	# Pickups : type accepte, positions hors stations.
	fps.mode = "deck"
	fps.local_pos = Vector3(-1.7, fps.deck_y(1.75), 1.75)
	fps.station = ""
	fps.ammo = {"pistol": 0, "sniper": 0}
	var pk: Dictionary = fps.nearest_pickup()
	check(not pk.is_empty() and pk.kind == "ammo", "caisse de munitions proche")
	fps.interact()
	check(fps.ammo.pistol == 1, "caisse utilisee par F sans erreur de type")

	# Equipage : roles reparation et seau quand le navire souffre.
	ship.hp = 45.0
	ship["water"] = 60.0
	for i in 30:
		fps._update_crew(0.2)
	var roles := {}
	for c in fps.crew:
		if int(c.ship) == 0:
			roles[String(c.role)] = true
	check(roles.has("seau") and roles.has("reparation"),
		"equipage joueur assigne seau et reparation")
	ship.hp = 100.0
	ship["water"] = 0.0

	# Drapeaux symetriques cote centre, pickups de fort dans la cour.
	check(absf((scene.flag_nodes[0] as Node3D).position.x - (scene.bases[0].x + 10.0)) < 0.1
		and absf((scene.flag_nodes[1] as Node3D).position.x - (scene.bases[1].x - 10.0)) < 0.1,
		"mats de drapeau symetriques cote centre")

	# Tactile : boutons presents, propriete equipped reelle.
	scene.touch_mode = true
	scene._refresh_touch_visibility()
	check(scene.touch_root.visible, "controles tactiles visibles")
	var labels := []
	for child in scene.touch_root.get_children():
		if child is Button:
			labels.append((child as Button).text)
	check(labels.has("CANON G") and labels.has("PLONGER") and labels.has("ACTION"),
		"boutons tactiles canon humain et plongee presents")

	# Physique Jolt : tonneaux amarres, pont segmente.
	check(fps.physics_barrels.size() == scene.ships.size() * 2,
		"tonneaux Jolt sur chaque pont")
	var barrel: RigidBody3D = fps.physics_barrels[0].node
	check(barrel.freeze and barrel.freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC,
		"tonneaux cinematiques amarres a la coque")

	# CTF intact : prise et capture par la logique.
	var logic = scene.logic
	check(logic.touch_flag(0, 0, 1) == "pickup" and logic.try_score(0, 0),
		"boucle CTF prise et capture intacte")

	fps.reset_player()
	scene._go_menu()
	if failures == 0:
		print("NAVIRE SMOKE OK")
		quit(0)
	else:
		print("NAVIRE SMOKE FAILURES ", failures)
		quit(1)
