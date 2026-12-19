extends SceneTree
func _init() -> void:
	var Logic = load("res://scripts/ctf/logic.gd")
	var bases = [Vector2(-190, 0), Vector2(190, 0)]
	var s = Logic.new(bases)
	assert(s.touch_flag(1, 0, 1) == "pickup")
	assert(s.try_score(1, 0))
	assert(s.score[0] == 1)
	assert(s.touch_flag(2, 1, 0) == "pickup")
	assert(s.touch_flag(1, 0, 1) == "pickup")
	assert(not s.try_score(1, 0), "own flag away must block")
	assert(s.drop_flag(2, Vector2.ZERO))
	assert(s.touch_flag(3, 0, 0) == "return")
	assert(s.try_score(1, 0))
	assert(absf(Logic.angle_diff(0.1, TAU - 0.1) - 0.2) < 0.0001)
	# Passe 5 : cycle de lumiere, jamais de nuit noire, boucle continue.
	var min_elev := 999.0
	var max_star := 0.0
	var day_share := 0
	var dusk_share := 0
	for i in 400:
		var pal = Logic.day_palette(float(i) / 400.0)
		min_elev = minf(min_elev, pal.elevation_deg)
		max_star = maxf(max_star, pal.star_strength)
		if pal.elevation_deg > 30.0:
			day_share += 1
		if pal.star_strength > 0.05:
			dusk_share += 1
		assert(pal.sun_energy > 0.85 and pal.ambient_energy > 0.35)
		assert(pal.star_strength >= 0.0 and pal.star_strength <= 1.0)
		assert(pal.water_shallow.g > pal.water_deep.g, "eau claire plus turquoise que le profond")
		assert(pal.exposure > 1.0 and pal.exposure < 1.15)
	assert(min_elev >= 8.9, "elevation min trop basse: %f" % min_elev)
	assert(max_star > 0.4, "crepuscule doux sans etoiles")
	# Jour franc long, crepuscule court : pas de crepuscule permanent.
	assert(day_share > 240, "jour franc trop court: %d/400" % day_share)
	assert(dusk_share < 60, "crepuscule trop long: %d/400" % dusk_share)
	var matin = Logic.day_palette(0.12)
	assert(matin.sky_top.b > 0.95 and matin.sky_horizon.b > 0.95, "matin bleu franc origine")
	assert(matin.elevation_deg > 40.0, "depart matin clair, pas crepuscule")
	assert(matin.sun_color.r > 0.99 and matin.sun_color.g > 0.8 and matin.sun_color.g < 0.93 and matin.sun_color.b < 0.75, "soleil matin dore Caraibes, pas blanc froid")
	assert(matin.water_shallow.g > 0.45 and matin.water_shallow.b > 0.55, "eau matin turquoise claire")
	assert(matin.star_strength == 0.0, "pas d'etoiles le matin")
	var midi = Logic.day_palette(0.30)
	assert(midi.elevation_deg > 60.0, "midi doit etre haut")
	assert(midi.star_strength == 0.0, "pas d'etoiles a midi")
	assert(midi.water_shallow.g > matin.water_shallow.g, "midi plus turquoise que le matin")
	var soir = Logic.day_palette(0.82)
	assert(soir.sky_horizon.r > 0.9 and soir.sun_color.g < 0.7, "heure doree chaude")
	assert(soir.elevation_deg > 12.0, "soir encore jouable")
	var wrap_a = Logic.day_palette(0.999)
	var wrap_b = Logic.day_palette(0.001)
	assert(absf(wrap_a.elevation_deg - wrap_b.elevation_deg) < 1.0, "boucle du cycle discontinue")
	print("DAY CYCLE min_elev=%.1f max_star=%.2f jour_franc=%d/400 crepuscule=%d/400" % [min_elev, max_star, day_share, dusk_share])
	# Passe 6 : vent, allures mesurees (vitesse de base joueur 19,
	# pleine voile 27, force de vent 1.0). Chiffres imprimes tels quels.
	var wind_to := PI / 2.0
	var rows := []
	for deg in [0.0, 45.0, 90.0, 135.0, 180.0]:
		var heading: float = wind_to + PI - deg_to_rad(deg)
		var f: float = Logic.wind_factor(heading, wind_to)
		rows.append(f)
		print("ALLURE %3.0f deg %-14s facteur %.3f vitesse %.1f pleine voile %.1f voile %.2f" % [
			deg, Logic.allure_name(heading, wind_to), f, 19.0 * f, 27.0 * f,
			Logic.sail_fullness(heading, wind_to)])
	assert(rows[0] > 0.30, "zone morte face au vent interdite")
	assert(rows[4] > rows[2] and rows[2] > rows[1] and rows[1] > rows[0], "ordre des allures")
	assert(rows[3] >= rows[4], "grand largue au moins aussi rapide que vent arriere")
	assert(Logic.sail_fullness(wind_to + PI, wind_to) == 0.0, "voile faseyante face au vent")
	assert(Logic.sail_fullness(wind_to, wind_to) > 0.95, "voile pleine vent arriere")
	assert(Logic.compass_name(0.0) == "nord" and Logic.compass_name(PI / 2.0) == "est")
	assert(Logic.compass_name(-PI / 2.0) == "ouest" and Logic.compass_name(PI) == "sud")
	# Passe 7 : zones de degats, table de degats, facteurs.
	assert(Logic.hit_zone(0.0, 0.0, 3.0) == "hull")
	assert(Logic.hit_zone(-6.0, 0.0, 3.0) == "rudder", "poupe basse = barre")
	assert(Logic.hit_zone(0.0, 0.0, 7.0) == "sails", "hauteur = voiles")
	assert(Logic.hit_zone(0.0, 9.0, 3.0) == "", "a cote = rien")
	assert(Logic.hit_zone(0.0, 0.0, 20.0) == "", "au-dessus des mats = rien")
	assert(Logic.damage_for_zone("hull").hull == Logic.DMG_HULL)
	assert(Logic.damage_for_zone("sails").sail == Logic.DMG_SAIL)
	assert(Logic.sail_speed_factor(100.0) == 1.0)
	assert(absf(Logic.sail_speed_factor(0.0) - 0.55) < 0.001)
	assert(Logic.rudder_turn_factor(3.0) == 0.4 and Logic.rudder_turn_factor(0.0) == 1.0)
	# Ligne de vue : ile entre les deux bloque, degagee sinon.
	var test_islands = [{"pos": Vector2(0, 0), "r": 20.0}]
	assert(Logic.segment_blocked(Vector2(-50, 0), Vector2(50, 0), test_islands))
	assert(not Logic.segment_blocked(Vector2(-50, 40), Vector2(50, 40), test_islands))
	assert(not Logic.segment_blocked(Vector2(-50, 0), Vector2(-30, 0), test_islands))
	# Equilibrage mesure : simulation balistique pas a pas (dt 1/240)
	# contre une cible parallele immobile, dispersion reelle du jeu,
	# 600 bordees par distance. Chiffres imprimes tels quels.
	var splash: float = Logic.ball_splash_range()
	print("COMBAT portee_eau=%.1f portee_utile=%.0f recharge=%.1fs/bord degats coque=%.0f barre=%.0f voiles=%.0f+%.0f respawn=%.0fs" % [
		splash, Logic.CANNON_RANGE, Logic.RELOAD_TIME, Logic.DMG_HULL,
		Logic.DMG_RUDDER_HULL, Logic.DMG_SAIL_HULL, Logic.DMG_SAIL, Logic.RESPAWN_TIME])
	assert(splash > Logic.CANNON_RANGE, "la portee utile doit etre atteignable")
	var srng := RandomNumberGenerator.new()
	srng.seed = 777
	for cfg in [["joueur", 0.010, 0.8], ["bot moyen", Logic.aim_spread_rad(0.9), 1.1]]:
		for dist in [25.0, 40.0, 55.0]:
			var hits := {"hull": 0, "rudder": 0, "sails": 0, "miss": 0}
			var hull_dmg := 0.0
			var broadsides := 600
			for b in broadsides:
				for i in 3:
					var ang: float = srng.randfn(0.0, cfg[1])
					var vx: float = cos(ang) * Logic.BALL_SPEED
					var vlong: float = sin(ang) * Logic.BALL_SPEED
					var vy: float = Logic.BALL_VY + srng.randfn(0.0, cfg[2])
					var x: float = Logic.BALL_ORIGIN_X
					var lng: float = -2.6 + i * 2.6
					var y: float = Logic.BALL_ORIGIN_Y
					var zone := "miss"
					var dt := 1.0 / 240.0
					for step in 400:
						vy -= Logic.BALL_GRAVITY * dt
						x += vx * dt
						lng += vlong * dt
						y += vy * dt
						if y < 0.2:
							break
						var z: String = Logic.hit_zone(lng, x - dist, y)
						if z != "":
							zone = z
							break
					hits[zone] += 1
					hull_dmg += float(Logic.damage_for_zone(zone).hull)
			var total := float(broadsides * 3)
			var per_broadside := hull_dmg / broadsides
			var to_sink: float = ceilf(100.0 / per_broadside) if per_broadside > 0.0 else -1.0
			print("COMBAT %s dist=%.0f touches=%.0f%% (coque %.0f barre %.0f voiles %.0f) degats_coque/bordee=%.1f bordees_pour_couler=%.0f temps_min=%.1fs" % [
				cfg[0], dist, 100.0 * (total - hits.miss) / total,
				100.0 * hits.hull / total, 100.0 * hits.rudder / total,
				100.0 * hits.sails / total, per_broadside, to_sink,
				(to_sink - 1.0) * Logic.RELOAD_TIME + dist / Logic.BALL_SPEED])
			if cfg[0] == "joueur" and dist == 40.0:
				assert(per_broadside > 20.0, "bordee a 40 trop faible: %.1f" % per_broadside)
				assert(to_sink <= 4.0, "trop de bordees pour couler a 40")
	print("COMBAT reparation coque_pleine=%.1fs voiles_pleines=%.1fs rayon=%.0f" % [
		100.0 / Logic.REPAIR_HULL_RATE, 100.0 / Logic.REPAIR_SAIL_RATE, Logic.REPAIR_RADIUS])
	# Passe 8 : difficulte exposee, defaut normal coherent.
	var facile: Dictionary = Logic.difficulty_params("facile")
	var normal: Dictionary = Logic.difficulty_params("normal")
	var difficile: Dictionary = Logic.difficulty_params("difficile")
	assert(facile.speed < normal.speed and normal.speed < difficile.speed)
	assert(facile.spread > normal.spread and normal.spread > difficile.spread)
	assert(facile.reaction < normal.reaction and normal.reaction < difficile.reaction)
	assert(Logic.difficulty_params("inconnue").speed == normal.speed, "fallback normal")
	print("DIFFICULTE facile vitesse=%.2f dispersion=%.2f reaction=%.2f | normal 1/1/1 | difficile vitesse=%.2f dispersion=%.2f reaction=%.2f" % [
		facile.speed, facile.spread, facile.reaction,
		difficile.speed, difficile.spread, difficile.reaction])
	# Roles : scenario de depart, un defenseur, un attaquant et un
	# abordage qui epingle le defenseur ennemi (raid coordonne).
	var mk := func(id: int, team: int, pos: Vector2, hp := 100.0) -> Dictionary:
		return {"id": id, "team": team, "pos": pos, "hp": hp,
			"sail_hp": 100.0, "repairing": false, "sinking": 0.0}
	var flags0 = [{"carrier": -1, "pos": bases[0], "dropped": false},
		{"carrier": -1, "pos": bases[1], "dropped": false}]
	var start_info = [mk.call(0, 0, Vector2(-148, -22)), mk.call(1, 0, Vector2(-148, 0)),
		mk.call(2, 0, Vector2(-148, 22)), mk.call(3, 1, Vector2(148, -22)),
		mk.call(4, 1, Vector2(148, 0)), mk.call(5, 1, Vector2(148, 22))]
	var roles0: Dictionary = Logic.assign_roles(start_info, flags0, bases, 30.0)
	for team in 2:
		var counts := {}
		for id in roles0:
			if int(id) / 3 == team:
				counts[roles0[id]] = int(counts.get(roles0[id], 0)) + 1
		assert(int(counts.get("defenseur", 0)) == 1, "un defenseur par equipe: %s" % str(counts))
		assert(int(counts.get("attaquant", 0)) == 1, "un attaquant: %s" % str(counts))
		assert(int(counts.get("abordage", 0)) == 1, "un abordage: %s" % str(counts))
	# Porteur allie : escorte designee, pas tous sur le porteur.
	var flags1 = [{"carrier": -1, "pos": bases[0], "dropped": false},
		{"carrier": 0, "pos": Vector2(60, 0), "dropped": false}]
	var info1 = [mk.call(0, 0, Vector2(60, 0)), mk.call(1, 0, Vector2(20, 30)),
		mk.call(2, 0, Vector2(-120, -40)), mk.call(3, 1, Vector2(148, 0)),
		mk.call(4, 1, Vector2(100, 40)), mk.call(5, 1, Vector2(148, 22))]
	var roles1: Dictionary = Logic.assign_roles(info1, flags1, bases, 30.0)
	assert(roles1[0] == "porteur" and roles1[1] == "escorte", "escorte du porteur: %s" % str(roles1))
	# Voleur ennemi : intercepteurs coordonnes, pas trois sur lui.
	var flags2 = [{"carrier": 4, "pos": Vector2(-40, 0), "dropped": false},
		{"carrier": -1, "pos": bases[1], "dropped": false}]
	var info2 = [mk.call(0, 0, Vector2(-60, 10)), mk.call(1, 0, Vector2(-20, -30)),
		mk.call(2, 0, Vector2(-148, 22)), mk.call(3, 1, Vector2(148, 0)),
		mk.call(4, 1, Vector2(-40, 0)), mk.call(5, 1, Vector2(60, 30))]
	var roles2: Dictionary = Logic.assign_roles(info2, flags2, bases, 30.0)
	assert(roles2[4] == "porteur")
	assert(roles2[0] == "intercepteur", "plus proche intercepte: %s" % str(roles2))
	# Drapeau tombe : un seul retour. Coque basse : reparation.
	var flags3 = [{"carrier": -1, "pos": Vector2(-30, 20), "dropped": true},
		{"carrier": -1, "pos": bases[1], "dropped": false}]
	var info3 = [mk.call(0, 0, Vector2(-50, 10)), mk.call(1, 0, Vector2(0, -60), 18.0),
		mk.call(2, 0, Vector2(-148, 22)), mk.call(3, 1, Vector2(148, 0)),
		mk.call(4, 1, Vector2(100, 40)), mk.call(5, 1, Vector2(148, 22))]
	var roles3: Dictionary = Logic.assign_roles(info3, flags3, bases, 30.0)
	assert(roles3[0] == "retour" and roles3[1] == "reparation", "retour et reparation: %s" % str(roles3))
	# Cas limites CTF : victoire a 3, restart propre, double prise
	# impossible, reprise du drapeau tombe par l'ennemi.
	var m = Logic.new(bases)
	for round_i in 3:
		assert(m.touch_flag(0, 0, 1) == "pickup")
		assert(m.touch_flag(1, 0, 1) == "", "drapeau deja porte, pas de double prise")
		assert(not m.try_score(1, 0), "non-porteur ne marque pas")
		assert(m.try_score(0, 0))
	assert(m.winner == 0 and m.score[0] == 3, "victoire a 3 captures")
	var fresh = Logic.new(bases)
	assert(fresh.score == [0, 0] and fresh.winner == -1, "restart propre")
	assert(fresh.flags[0].carrier == -1 and not fresh.flags[0].dropped)
	assert(fresh.touch_flag(3, 1, 0) == "pickup")
	assert(fresh.drop_flag(3, Vector2(10, 10)), "perte a la mer")
	assert(fresh.touch_flag(4, 1, 0) == "pickup", "reprise par un allie du porteur tombe")
	assert(fresh.drop_flag(4, Vector2(20, 0)))
	assert(fresh.touch_flag(0, 0, 0) == "return", "retour par le proprietaire")
	assert(fresh.touch_flag(0, 0, 1) == "pickup", "apres retour, le drapeau ennemi reste prenable")
	assert(Logic.FLAG_TOUCH_RADIUS > 35.0, "prise possible malgre la collision du fort (35)")
	# Regression passe 8 : toucher son propre drapeau a la base ne
	# prend pas le drapeau ennemi a distance.
	var reg = Logic.new(bases)
	assert(reg.touch_flag(5, 1, 1) == "", "defenseur chez lui ne prend rien")
	assert(reg.flags[0].carrier == -1, "drapeau ennemi toujours a sa base")
	# Equipages : ligne de vue, evitement, precision bornee.
	var wall = [{"a": Vector2(0, -5), "b": Vector2(0, 5), "r": 0.85}]
	assert(Logic.line_blocked(Vector2(-6, 0), Vector2(6, 0), wall),
		"un mur bloque la ligne de vue")
	assert(not Logic.line_blocked(Vector2(-6, 8), Vector2(6, 8), wall),
		"ligne degagee au-dessus du mur")
	var tower = [{"pos": Vector2.ZERO, "r": 2.0}]
	assert(Logic.line_blocked(Vector2(-6, 0), Vector2(6, 0), tower))
	assert(not Logic.line_blocked(Vector2(-1, 0), Vector2(6, 0), tower),
		"obstacle contenant le tireur ignore")
	var steer: Vector2 = Logic.avoid_obstacles(Vector2(-2.2, 0),
		Vector2.RIGHT, tower)
	assert(absf(steer.y) > 0.25, "evitement tangentiel devant un obstacle")
	assert(Logic.crew_hit_chance(8.0, 0.0, 1.0, 1.0)
		> Logic.crew_hit_chance(38.0, 6.0, 1.0, 1.0),
		"precision decroit avec distance et mouvement")
	assert(Logic.crew_hit_chance(5.0, 0.0, 1.35, 0.55) <= 0.62)
	assert(Logic.crew_fire_interval(1.6, 0.5)
		< Logic.crew_fire_interval(0.55, 0.5))
	assert(Logic.SCORE_RADIUS > Logic.FLAG_TOUCH_RADIUS)
	# Le joueur ne consomme pas un poste de bot.
	var human_info = start_info.duplicate(true)
	human_info[0]["human"] = true
	var human_roles: Dictionary = Logic.assign_roles(
		human_info, flags0, bases, 30.0)
	assert(human_roles[0] == "joueur")
	assert(human_roles[1] in ["defenseur", "attaquant"]
		and human_roles[2] in ["defenseur", "attaquant"]
		and human_roles[1] != human_roles[2],
		"deux bots allies, un defenseur et un attaquant: %s" % str(human_roles))
	var carrier_info = info1.duplicate(true)
	carrier_info[0]["human"] = true
	var carrier_roles: Dictionary = Logic.assign_roles(
		carrier_info, flags1, bases, 30.0)
	assert(carrier_roles[0] == "porteur"
		and "escorte" in [carrier_roles[1], carrier_roles[2]],
		"escorte bot pour le joueur porteur: %s" % str(carrier_roles))
	# Equilibrage : difficulte seulement pour les rouges.
	assert(Logic.difficulty_params_for_team("facile", 0).speed == normal.speed,
		"allies toujours en normal")
	assert(Logic.difficulty_params_for_team("facile", 1).speed == facile.speed)
	assert(Logic.difficulty_params_for_team("difficile", 1).speed == difficile.speed)
	assert(Logic.BOT_RESPAWN_TIME > Logic.RESPAWN_TIME,
		"respawn bot plus long que celui du joueur")
	# Double prise : deux intercepteurs, aucune escorte, des deux cotes.
	var flags_standoff = [{"carrier": 4, "pos": Vector2(-40, 0), "dropped": false},
		{"carrier": 0, "pos": Vector2(40, 0), "dropped": false}]
	var info_standoff = [mk.call(0, 0, Vector2(40, 0)), mk.call(1, 0, Vector2(-60, 10)),
		mk.call(2, 0, Vector2(-20, -30)), mk.call(3, 1, Vector2(60, -10)),
		mk.call(4, 1, Vector2(-40, 0)), mk.call(5, 1, Vector2(20, 30))]
	var roles_standoff: Dictionary = Logic.assign_roles(
		info_standoff, flags_standoff, bases, 30.0)
	assert(roles_standoff[0] == "porteur" and roles_standoff[4] == "porteur")
	assert(roles_standoff[1] == "intercepteur" and roles_standoff[2] == "intercepteur",
		"double prise violette, deux intercepteurs: %s" % str(roles_standoff))
	assert(roles_standoff[3] == "intercepteur" and roles_standoff[5] == "intercepteur",
		"double prise rouge, deux intercepteurs: %s" % str(roles_standoff))
	# Butin secondaire : proche et valable, drapeaux a la maison.
	var loot = [{"pos": Vector2(-90, 10), "value": 80.0, "taken": false}]
	var roles_loot: Dictionary = Logic.assign_roles(
		start_info, flags0, bases, 30.0, 1.0, [], [], loot)
	var loot_roles := 0
	for id in roles_loot:
		if roles_loot[id] == "butin":
			loot_roles += 1
	assert(loot_roles == 1, "un seul bot detourne vers le butin: %s" % str(roles_loot))
	var loot_far = [{"pos": Vector2(0, 400), "value": 80.0, "taken": false}]
	var roles_loot_far: Dictionary = Logic.assign_roles(
		start_info, flags0, bases, 30.0, 1.0, [], [], loot_far)
	assert(not ("butin" in roles_loot_far.values()),
		"butin trop loin ignore: %s" % str(roles_loot_far))
	# Drapeau tombe : retour automatique apres FLAG_RETURN_TIME.
	var auto = Logic.new(bases)
	assert(auto.touch_flag(3, 1, 0) == "pickup")
	assert(auto.drop_flag(3, Vector2(10, 10)))
	assert(auto.tick_flags(Logic.FLAG_RETURN_TIME - 1.0).is_empty(),
		"pas de retour avant le delai")
	assert(auto.tick_flags(2.0) == [0], "retour automatique a l'echeance")
	assert(not auto.flags[0].dropped and auto.flags[0].pos == bases[0])
	assert(auto.is_carrier(3) == false)
	print("EQUILIBRAGE roles_depart=%s double_prise=%s butin=%s" % [
		str(roles0), str(roles_standoff), str(roles_loot)])
	# Qualite adaptative : presets et resolution dynamique.
	var basse: Dictionary = Logic.quality_preset("basse")
	var normale: Dictionary = Logic.quality_preset("normale")
	var haute: Dictionary = Logic.quality_preset("haute")
	assert(basse.water_subdiv < normale.water_subdiv
		and normale.water_subdiv < haute.water_subdiv)
	assert(basse.particle_ratio < normale.particle_ratio
		and normale.particle_ratio < haute.particle_ratio)
	assert(Logic.quality_preset("inconnue").water_subdiv
		== normale.water_subdiv)
	assert(Logic.dynamic_scale_next(1.0, 20.0, 0, 0.45).scale == 0.70,
		"chute rapide de resolution sous 28 fps")
	assert(Logic.dynamic_scale_next(1.0, 40.0, 0, 0.55).scale == 0.85)
	assert(Logic.dynamic_scale_next(0.55, 20.0, 0, 0.55).scale == 0.55,
		"plancher de qualite normale respecte")
	var dyn1: Dictionary = Logic.dynamic_scale_next(0.70, 60.0, 0, 0.45)
	assert(dyn1.scale == 0.70 and dyn1.good_windows == 1,
		"pas de remontee apres une seule bonne fenetre")
	assert(Logic.dynamic_scale_next(0.70, 60.0, 1, 0.45).scale == 0.85,
		"remontee apres deux bonnes fenetres")
	print("QUALITE basse eau=%d particules=%.2f | normale eau=%d particules=%.2f | haute eau=%d" % [
		basse.water_subdiv, basse.particle_ratio,
		normale.water_subdiv, normale.particle_ratio, haute.water_subdiv])
	print("CREW LOGIC OK roles_joueur=%s" % str(human_roles))
	print("CTF LOGIC TESTS OK")
	quit(0)
