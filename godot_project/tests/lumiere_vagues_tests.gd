extends SceneTree
## Lumiere chaude Caraibes et vagues par contexte.
## Sondes de volume scriptees par position : plage, interieur
## d'ile, fort, pont, vigie, mer ouverte.
## Usage : godot --headless --path . -s tests/lumiere_vagues_tests.gd
## Echec = code de sortie 1 et ligne LV FAIL.

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("LV OK ", label)
	else:
		failures += 1
		print("LV FAIL ", label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var Logic = load("res://scripts/ctf/logic.gd")

	# --- Palette chaude, cycle 270 s lisible ---
	var matin = Logic.day_palette(0.12)
	var midi = Logic.day_palette(0.30)
	var soir = Logic.day_palette(0.82)
	for cfg in [["matin", matin], ["midi", midi], ["soir", soir]]:
		var pal: Dictionary = cfg[1]
		print("LV palette ", cfg[0], " soleil=", pal.sun_color,
			" energie=", snappedf(float(pal.sun_energy), 0.01),
			" ambient=", pal.ambient_color, " fog=", pal.fog_color,
			" eau_claire=", pal.water_shallow)
	# Soleil dore meme a midi, jamais blanc froid.
	check(midi.sun_color.g < 0.93 and midi.sun_color.b < 0.78,
		"soleil midi dore, pas blanc froid")
	check(matin.sun_color.b < 0.72, "soleil matin dore")
	check(soir.sun_color.g < 0.65, "soleil soir orange")
	# Ambient rebond sable et eau : rouge present, ecart bleu borne.
	check(midi.ambient_color.r > 0.35
		and midi.ambient_color.b - midi.ambient_color.r < 0.45,
		"ambient midi chaud, pas bleu pur")
	check(matin.ambient_color.r > 0.35, "ambient matin chaud")
	# Fog creme bleute, jamais bleu pur.
	check(midi.fog_color.r > 0.55, "fog midi chaud")
	# Eau turquoise verdie.
	check(midi.water_shallow.g >= midi.water_shallow.b - 0.03,
		"eau midi turquoise verdie")
	check(float(midi.sun_energy) > 1.3, "energie midi franche")

	# --- Contexte vagues pur : monotonie terres, hauteur, murs ---
	var mer: float = Logic.wave_context_db(20.0, 2.0, 0.0)
	var plage: float = Logic.wave_context_db(0.0, 2.0, 0.0)
	var dedans10: float = Logic.wave_context_db(-10.0, 2.0, 0.0)
	var dedans30: float = Logic.wave_context_db(-30.0, 2.0, 0.0)
	var vigie: float = Logic.wave_context_db(20.0, 16.0, 0.0)
	var fort: float = Logic.wave_context_db(-20.0, 7.0, 1.0)
	print("LV contexte mer=", snappedf(mer, 0.1), " plage=",
		snappedf(plage, 0.1), " dedans10=", snappedf(dedans10, 0.1),
		" dedans30=", snappedf(dedans30, 0.1), " vigie=",
		snappedf(vigie, 0.1), " fort=", snappedf(fort, 0.1))
	check(absf(mer) < 0.01 and absf(plage) < 0.01,
		"contexte plein en mer et a la plage")
	check(dedans10 < -4.0 and dedans30 < dedans10 - 6.0,
		"attenuation croissante dans les terres")
	check(vigie < mer - 5.0, "attenuation en hauteur")
	check(fort < dedans30 + 2.0 and fort < -18.0,
		"interieur de fort feutre")
	# Sonde pure : doublement de distance, somme de deux sources.
	var un: float = Logic.wave_probe_db(
		[{"pos": Vector3.ZERO, "db": -16.0, "unit": 7.0, "maxd": 85.0}],
		Vector3(7, 0, 0))
	var loin: float = Logic.wave_probe_db(
		[{"pos": Vector3.ZERO, "db": -16.0, "unit": 7.0, "maxd": 85.0}],
		Vector3(14, 0, 0))
	var deux: float = Logic.wave_probe_db(
		[{"pos": Vector3.ZERO, "db": -16.0, "unit": 7.0, "maxd": 85.0},
		{"pos": Vector3(14, 0, 0), "db": -16.0, "unit": 7.0,
			"maxd": 85.0}], Vector3(7, 0, 0))
	check(absf(un + 16.0) < 0.1, "sonde a unit_size = base")
	check(absf((un - loin) - 6.0) < 0.2, "sonde -6 dB par doublement")
	check(absf((deux - un) - 3.0) < 0.2, "sonde deux sources +3 dB")

	# --- Scene reelle : sondes par position ---
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	check(scene.day_cycle_seconds == 270.0, "cycle 270 s conserve")
	# Rivages places pour un auditeur a la plage de la grande ile.
	scene.cam.position = Vector3(36, 2, -95)
	scene._update_shore_emitters()
	var ship_pos: Vector2 = scene.ships[0].pos
	var probes := {
		"plage": Vector3(36, 2, -95),
		"interieur_ile": Vector3(0, 9, -95),
		"fort": Vector3(scene.bases[0].x, 7.5, scene.bases[0].y),
		"pont": Vector3(ship_pos.x, 4.5, ship_pos.y),
		"vigie": Vector3(ship_pos.x, 16.0, ship_pos.y),
		"mer_ouverte": Vector3(0, 2, -40),
	}
	var db := {}
	for name in probes:
		var res: Dictionary = scene.wave_probe(probes[name])
		db[name] = float(res.db)
		print("LV sonde ", name, " pos=", probes[name],
			" db=", snappedf(float(res.db), 0.1),
			" contexte=", snappedf(float(res.context_db), 0.1),
			" rivage=", snappedf(float(res.shore_dist), 0.1),
			" interieur=", snappedf(float(res.interior), 0.01),
			" audibles=", res.audible)
	check(db.plage > -30.0, "plage : ressac present")
	check(db.interieur_ile < db.plage - 12.0,
		"interieur ile : ressac en fond, pas agressif")
	check(db.fort < db.plage - 12.0, "fort : ressac feutre par les murs")
	check(db.vigie < db.pont - 3.0, "vigie plus calme que le pont")
	check(db.mer_ouverte > -48.0 and db.mer_ouverte < db.plage,
		"mer ouverte : fond present mais sous la plage")
	check(db.interieur_ile < -38.0, "coeur d'ile sous -38 dB effectifs")

	# Ducking contexte en jeu : auditeur au fort, cibles basses.
	scene.cam.position = probes.fort
	scene._update_shore_emitters()
	for i in 30:
		scene._update_ambience(0.1)
	var max_vol := -80.0
	for em in scene.wave_emitters:
		max_vol = maxf(max_vol, em.volume_db)
	print("LV fort volume max emetteur=", snappedf(max_vol, 0.1))
	check(max_vol < -30.0, "au fort, aucun emetteur de vagues agressif")
	# Retour a la plage : le ressac revient.
	scene.cam.position = probes.plage
	scene._update_shore_emitters()
	for i in 30:
		scene._update_ambience(0.1)
	max_vol = -80.0
	for em in scene.wave_emitters:
		max_vol = maxf(max_vol, em.volume_db)
	print("LV plage volume max emetteur=", snappedf(max_vol, 0.1))
	check(max_vol > -20.0, "a la plage, ressac de retour")

	if failures > 0:
		print("LV FAILURES=", failures)
		quit(1)
	else:
		print("LV ALL OK")
		quit(0)
