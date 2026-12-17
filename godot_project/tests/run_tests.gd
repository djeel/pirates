extends SceneTree
func _init() -> void:
	var Logic = load("res://scripts/ctf/logic.gd")
	var bases = [Vector2(-190, 0), Vector2(190, 0)]
	var s = Logic.new(bases)
	assert(s.touch_flag(1, 0) == "pickup")
	assert(s.try_score(1, 0))
	assert(s.score[0] == 1)
	assert(s.touch_flag(2, 1) == "pickup")
	assert(s.touch_flag(1, 0) == "pickup")
	assert(not s.try_score(1, 0), "own flag away must block")
	assert(s.drop_flag(2, Vector2.ZERO))
	assert(s.touch_flag(3, 0) == "return")
	assert(s.try_score(1, 0))
	assert(absf(Logic.angle_diff(0.1, TAU - 0.1) - 0.2) < 0.0001)
	# Passe 5 : cycle de lumiere, jamais de nuit noire, boucle continue.
	var min_elev := 999.0
	var max_star := 0.0
	for i in 200:
		var pal = Logic.day_palette(float(i) / 200.0)
		min_elev = minf(min_elev, pal.elevation_deg)
		max_star = maxf(max_star, pal.star_strength)
		assert(pal.sun_energy > 0.7 and pal.ambient_energy > 0.45)
		assert(pal.star_strength >= 0.0 and pal.star_strength <= 1.0)
	assert(min_elev >= 7.9, "elevation min trop basse: %f" % min_elev)
	assert(max_star > 0.7, "crepuscule sans etoiles")
	assert(Logic.day_palette(0.42).elevation_deg > 50.0, "midi doit etre haut")
	assert(Logic.day_palette(0.42).star_strength == 0.0, "pas d'etoiles a midi")
	var wrap_a = Logic.day_palette(0.999)
	var wrap_b = Logic.day_palette(0.001)
	assert(absf(wrap_a.elevation_deg - wrap_b.elevation_deg) < 1.0, "boucle du cycle discontinue")
	print("DAY CYCLE min_elev=%.1f max_star=%.2f" % [min_elev, max_star])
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
	print("CTF LOGIC TESTS OK")
	quit(0)
