extends SceneTree
## Tests iles tropicales et fond marin : hauteur analytique unique,
## archetypes, lagon, falaise, baie, chemins, points d'interet,
## colliders, navmesh de fort, butin replace, nage et plongee,
## brouillard sous-marin, coherence mesh et sol.
## Usage : godot --headless --path . -s tests/iles_fond_tests.gd

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok ", label)
	else:
		failures += 1
		printerr("  ECHEC ", label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	root.add_child(scene)
	await create_timer(0.4).timeout
	var fps: Node = scene.fps

	var cfg_islands: Array = []
	for isl in scene.islands:
		if isl.has("cfg"):
			cfg_islands.append(isl)
	check(cfg_islands.size() == 11, "11 iles avec cfg, forts compris")
	var archetypes := {}
	for isl in cfg_islands:
		archetypes[String(isl.archetype)] = true
	for a in ["cretes", "lagon", "baie", "falaise", "caye", "crique",
			"jungle", "rocheuse", "fort"]:
		check(archetypes.has(a), "archetype present : " + a)
	check(scene.island_pois.size() == 9, "9 points d'interet neutres")

	# Terre emergee contenue dans le cercle gameplay, cote irreguliere.
	var irregular := 0
	for isl in cfg_islands:
		var worst := -99.0
		for i in 36:
			var a := TAU * float(i) / 36.0
			var dir := Vector2(cos(a), sin(a))
			for frac in [1.03, 1.12, 1.3]:
				worst = maxf(worst, scene._island_height(isl.cfg,
					dir * float(isl.r) * frac))
		check(worst <= 0.05,
			"pas de terre hors cercle %s (max %.2f)" % [isl.archetype, worst])
		var rmin := 1.0e9
		var rmax := 0.0
		for pt in isl.outline:
			rmin = minf(rmin, pt.length())
			rmax = maxf(rmax, pt.length())
			var oh: float = scene._island_height(isl.cfg, pt)
			if oh > 0.4 or oh < -2.2:
				check(false, "contour a hauteur 0 %s" % isl.archetype)
				break
		if rmax > rmin * 1.18:
			irregular += 1
	check(irregular >= 7, "cotes irregulieres, pas des cercles (%d/11)"
		% irregular)

	# Continuite et raccord au fond marin, aucune coupe de bord.
	for isl in cfg_islands:
		var max_jump := 0.0
		for i in 24:
			var a := TAU * float(i) / 24.0
			var dir := Vector2(cos(a), sin(a))
			var prev: float = scene._island_height(isl.cfg, Vector2.ZERO)
			var d := 1.0
			while d < float(isl.r) * 2.3:
				var y: float = scene._island_height(isl.cfg, dir * d)
				max_jump = maxf(max_jump, absf(y - prev))
				prev = y
				d += 1.0
			# Bord du mesh de cette ile contre le fond global. Le
			# sol monde peut etre plus haut : tablier voisin, seuil
			# naturel entre deux iles, ce n'est pas une coupe.
			var edge_local: Vector2 = dir * float(isl.cfg.r) * 2.3
			var gap: float = absf(scene._island_height(isl.cfg, edge_local)
				- scene.seabed_height(isl.pos + edge_local))
			if gap > 1.2:
				check(false, "raccord fond %s ecart %.2f"
					% [isl.archetype, gap])
		check(max_jump < 2.6, "profil continu %s (saut max %.2f/m)"
			% [isl.archetype, max_jump])
	var far_ground: float = scene.ground_height_world(Vector2(420, 420))
	check(far_ground < -10.5 and far_ground > -17.0,
		"fond marin profond au large (%.2f)" % far_ground)
	check(absf(far_ground - scene.seabed_height(Vector2(420, 420))) < 0.01,
		"sol du large egal au fond analytique")
	var seabed_node: Node = scene.get_node_or_null("FondMarin")
	check(seabed_node != null, "mesh de fond marin present")
	if seabed_node:
		check((seabed_node as MeshInstance3D).cast_shadow
			== GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"fond marin sans ombre portee")

	# Coherence mesh et hauteur analytique, sommets echantillonnes.
	var mesh_ok := true
	for child in scene.get_children():
		if not String(child.name).begins_with("Ile_"):
			continue
		var terrain := child.get_child(0) as MeshInstance3D
		var arrays := terrain.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var isl_pos := Vector2(child.position.x, child.position.z)
		var cfg: Dictionary = {}
		for isl in cfg_islands:
			if isl.pos == isl_pos:
				cfg = isl.cfg
		var step := maxi(1, verts.size() / 60)
		var vi := 0
		while vi < verts.size():
			var v := verts[vi]
			var expected: float = scene._island_height(cfg,
				Vector2(v.x, v.z))
			if absf(v.y - expected) > 0.02:
				mesh_ok = false
			vi += step
	check(mesh_ok, "sommets de terrain egaux a la hauteur analytique")

	# Lagon : cuvette, bourrelet, passe vers la plage.
	var lagon: Dictionary = {}
	var falaise: Dictionary = {}
	var baie: Dictionary = {}
	for isl in cfg_islands:
		match String(isl.archetype):
			"lagon":
				lagon = isl
			"falaise":
				falaise = isl
			"baie":
				baie = isl
	var lc: Vector2 = lagon.cfg.lagoon.center
	check(scene._island_height(lagon.cfg, lc) < -0.6,
		"lagon immerge au centre (%.2f)"
		% scene._island_height(lagon.cfg, lc))
	var rim_max := -99.0
	for i in 36:
		var a := TAU * float(i) / 36.0
		var p: Vector2 = lc + Vector2(cos(a), sin(a)) \
			* float(lagon.cfg.lagoon.rad) * 1.06
		rim_max = maxf(rim_max, scene._island_height(lagon.cfg, p))
	check(rim_max > 0.2, "bourrelet de lagon emerge par endroits (%.2f)"
		% rim_max)

	# Falaise raide, plage douce, baie creusee.
	var cliff_slope := 0.0
	var ca: float = falaise.cfg.cliff_angle
	for frac in [0.72, 0.8, 0.86, 0.92]:
		var p: Vector2 = Vector2(cos(ca), sin(ca)) * float(falaise.cfg.r) * frac
		cliff_slope = maxf(cliff_slope,
			scene._island_slope(falaise.cfg, p))
	check(cliff_slope > 0.85, "falaise raide (pente %.2f)" % cliff_slope)
	var ba: float = baie.cfg.beach_angle
	var bay_coast := 0.0
	var d := 0.3
	while d < 1.2:
		if scene._island_height(baie.cfg,
				Vector2(cos(ba), sin(ba)) * float(baie.cfg.r) * d) <= 0.0:
			bay_coast = d
			break
		d += 0.02
	check(bay_coast > 0.0 and bay_coast < 0.80,
		"baie creusee, cote a %.2f r" % bay_coast)

	# Chemins praticables et points d'interet au sol.
	for isl in cfg_islands:
		if String(isl.archetype) == "fort":
			continue
		var pts: Array = isl.cfg.path_points
		var worst_grade := 0.0
		for i in pts.size() - 1:
			var seg_len: float = (pts[i + 1] as Vector2).distance_to(pts[i])
			for k in 8:
				var p: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1],
					float(k) / 8.0)
				var p2: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1],
					float(k + 1) / 8.0)
				var grade: float = absf(scene._island_height(isl.cfg, p2)
					- scene._island_height(isl.cfg, p)) \
					/ maxf(seg_len / 8.0, 0.01)
				worst_grade = maxf(worst_grade, grade)
		check(worst_grade < 0.95, "chemin praticable %s (pente %.2f)"
			% [isl.archetype, worst_grade])
	for poi in scene.island_pois:
		var pp: Vector3 = poi.pos
		var g: float = scene.ground_height_world(Vector2(pp.x, pp.z))
		check(absf(pp.y - g) < 0.05 and pp.y > 0.7,
			"poi au sol sec : %s" % poi.nom)

	# Biomes varies sur l'ensemble des iles.
	var biomes := {}
	for isl in cfg_islands:
		for i in 200:
			var a := TAU * float(i % 40) / 40.0
			var frac := 0.15 + 0.85 * float(i / 40) / 4.0
			var p := Vector2(cos(a), sin(a)) * float(isl.cfg.r) * frac
			var y: float = scene._island_height(isl.cfg, p)
			var biome: Array = scene._island_biome(isl.cfg, p, y,
				scene._island_slope(isl.cfg, p))
			biomes[String(biome[0])] = true
	for bname in ["plage", "jungle", "roche"]:
		check(biomes.has(bname), "biome present : " + bname)
	check(biomes.has("sec") or biomes.has("palmeraie"),
		"biome sec ou palmeraie present")

	# Colliders coherents : poi, palmiers, rochers franchissables.
	var kinds := {}
	for c in scene.colliders:
		kinds[String(c.get("kind", ""))] = int(kinds.get(
			String(c.get("kind", "")), 0)) + 1
	for kname in ["vigie", "ruine", "camp", "palmier", "rocher"]:
		check(int(kinds.get(kname, 0)) > 0, "colliders " + kname)

	# Navmesh de fort : porte vers cour, chemin non vide.
	check(fps.nav_polygon_count > 80,
		"navmesh fort (%d polygones)" % fps.nav_polygon_count)
	var gate: Vector3 = fps.fort_local_to_world(0, Vector2(12.6, -5.5))
	var court: Vector3 = fps.fort_local_to_world(0, Vector2(0.5, 0.5))
	var path: PackedVector3Array = fps.nav_path(gate, court)
	check(path.size() >= 2, "chemin navmesh porte vers cour")

	# Butin replace sur les points d'interet, au sol.
	var ile_spots := 0
	for spot in scene.butin.spots:
		if String(spot.genre) == "ile":
			ile_spots += 1
			var sp: Vector3 = spot.pos
			var g2: float = scene.ground_height_world(
				Vector2(sp.x, sp.z))
			check(absf(sp.y - g2) < 0.25 and sp.y > 0.7,
				"spot butin au sol : %s" % spot.nom)
	check(ile_spots == 9, "9 spots butin d'iles (%d)" % ile_spots)

	# Sol joueur egal au sol monde hors constructions.
	for p in [Vector2(0, -60), Vector2(40, 40), Vector2(-120, 30),
			Vector2(0, 105), Vector2(200, -200)]:
		check(absf(fps.ground_height(p)
			- scene.ground_height_world(p)) < 0.01,
			"sol joueur coherent en %s" % str(p))

	# Plongee reelle dans le lagon, puis remontee.
	scene.touch_mode = true
	scene.joy_value = Vector2.ZERO
	fps.mode = "swim"
	var lagoon_world := Vector2(60, 0)
	fps.world_pos = Vector3(lagoon_world.x, -0.55, lagoon_world.y)
	fps.touch_dive = true
	for i in 40:
		fps._move_player(0.1)
	var bed: float = scene.ground_height_world(lagoon_world)
	check(fps.world_pos.y < -5.0,
		"plongee sous la surface (y %.2f)" % fps.world_pos.y)
	check(fps.world_pos.y >= bed + 0.3,
		"plongee bornee par le fond (y %.2f fond %.2f)"
		% [fps.world_pos.y, bed])
	fps.touch_dive = false
	for i in 40:
		fps.touch_jump = true
		fps._move_player(0.1)
	check(fps.world_pos.y > -1.2, "remontee en surface (y %.2f)"
		% fps.world_pos.y)

	# Brouillard sous-marin puis restauration exacte.
	scene.cam.position = Vector3(0, -5.0, 40)
	for i in 10:
		scene._update_underwater(0.2)
	check(scene.underwater_factor > 0.9, "facteur sous-marin monte")
	check(scene.env_ref.fog_depth_end < 80.0,
		"brouillard sous-marin resserre (%.0f m)"
		% scene.env_ref.fog_depth_end)
	scene.cam.position = Vector3(0, 30.0, 40)
	for i in 10:
		scene._update_underwater(0.2)
	check(scene.underwater_factor < 0.01, "facteur sous-marin retombe")
	check(absf(scene.env_ref.fog_depth_end
		- scene.quality_fog_end) < 0.5,
		"brouillard de surface restaure")

	# Falaise infranchissable a pied, plage franchissable.
	var cliff_dir := Vector2(cos(ca), sin(ca))
	var foot: Vector2 = falaise.pos + cliff_dir * float(falaise.r) * 0.99
	fps.mode = "world"
	fps.vel_y = 0.0
	fps.world_pos = Vector3(foot.x,
		scene.ground_height_world(foot), foot.y)
	var to_center := -cliff_dir
	fps.yaw = atan2(-to_center.x, -to_center.y)
	scene.joy_value = Vector2(0, -1)
	var start_y: float = fps.world_pos.y
	for i in 120:
		fps._move_player(1.0 / 30.0)
	var gained: float = fps.world_pos.y - start_y
	check(gained < 3.2,
		"falaise non remontee a pied (gain %.2f m)" % gained)
	scene.joy_value = Vector2.ZERO
	scene.touch_mode = false

	if failures == 0:
		print("ILES_FOND OK")
		quit(0)
	else:
		printerr("ILES_FOND ECHECS=", failures)
		quit(1)
