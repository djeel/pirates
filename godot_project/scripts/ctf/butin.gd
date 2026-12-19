extends Node3D
## Butin et renommee : coffres au tresor facon Sea of Thieves, boucle
## secondaire du CTF. Module autonome branche par hooks minimaux dans
## main.gd et fps.gd (liste complete dans docs/BUTIN.md).
##
## Regles : des coffres apparaissent sur les iles neutres, parfois sur
## un rocher marin ou sur l'epave. Reflet (glint) visible de loin.
## Un seul coffre porte a la fois, mains pleines : pas de sprint, pas
## d'arme, pas de station, nage et grimpe ralenties. X ou V lache le
## coffre, F le prend. Lache sur le pont, il voyage comme cargaison.
## Lache en mer, il flotte un moment puis coule lentement, toujours
## recuperable avant de disparaitre. Livraison au fort de son equipe :
## or et renommee par equipe, banniere contextuelle, son de pieces.
## Le coffre maudit vaut cher, ralentit plus et murmure : les bots
## navires le refusent, c'est un pari pour le joueur.
## Bots : un navire par equipe peut, occasionnellement et seulement
## si le CTF est calme, chasser un coffre puis le rapporter. Les
## gardes de fort rapportent un coffre tombe pres de leur fort et
## defendent plus fort contre un porteur de coffre.
##
## Asset coffre construit uniquement via assets_lib.gd (CtfAssets) :
## pieces explicites chest_parts(), pivot au sol centre, avant +Z
## (serrure face au porteur), haut +Y, droite +X. Aucun Euler compose.

const A := preload("res://scripts/ctf/assets_lib.gd")

const TARGET_ACTIVE := 5
const PICKUP_RADIUS := 2.9
const FLOAT_TIME := 45.0
const SINK_DEPTH := -7.0
const KINDS := {
	"commun": {"label": "Coffre", "or_min": 80, "or_max": 140},
	"rare": {"label": "Coffre rare", "or_min": 220, "or_max": 320},
	"maudit": {"label": "Coffre maudit", "or_min": 450, "or_max": 450},
}
const WRECK_POS := Vector3(40.0, 0.0, -58.0)
const WRECK_YAW := 0.6
const ROCK_SPOTS := [Vector2(-48, 58), Vector2(56, 48),
	Vector2(-58, -48), Vector2(62, -22)]

var m: Node3D  # main.gd
var fps: Node3D  # fps.gd
var rng := RandomNumberGenerator.new()
var chests: Array = []
var spots: Array = []
var or_equipe := [0, 0]
var renommee := [0, 0]
var coffres_livres := [0, 0]
var player_chest_id := -1
var respawn_queue: Array = []
var spawn_count := 0
var next_id := 1
var team_cooldown := [45.0, 60.0]
var bot_check_t := 2.0
var crew_check_t := 1.0
var carry_prompt_t := 0.0
var visual_t := 0.0
var view_nodes := {}  # kind > Node3D attache a la camera
var _glint_tex: Texture2D

# ------------------------------------------------------------------
# Asset coffre (pipeline assets_lib, pieces mesurables)
# ------------------------------------------------------------------

static func _palette(kind: String) -> Dictionary:
	match kind:
		"rare":
			return {"wood": Color(0.30, 0.17, 0.10),
				"wood2": Color(0.40, 0.24, 0.14),
				"band": Color(0.90, 0.72, 0.32),
				"dark": Color(0.16, 0.12, 0.10),
				"gem": Color(0.20, 0.85, 0.80)}
		"maudit":
			return {"wood": Color(0.13, 0.11, 0.16),
				"wood2": Color(0.20, 0.16, 0.24),
				"band": Color(0.42, 0.26, 0.62),
				"dark": Color(0.07, 0.06, 0.09),
				"gem": Color(0.45, 0.95, 0.35)}
		_:
			return {"wood": Color(0.42, 0.27, 0.15),
				"wood2": Color(0.54, 0.36, 0.20),
				"band": Color(0.23, 0.24, 0.27),
				"dark": Color(0.20, 0.14, 0.09),
				"gem": Color(0.90, 0.72, 0.32)}


static func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


## Pieces du coffre. Pivot : sol, centre. Avant +Z (serrure), haut +Y.
## Corps 0,95 x 0,42 x 0,62, couvercle a deux pentes, faitage a 0,72.
static func chest_parts(kind: String) -> Array:
	var pal := _palette(kind)
	var wood: Material = A.mat(pal.wood, 0.85)
	var wood2: Material = A.mat(pal.wood2, 0.85)
	var band: Material = A.mat(pal.band, 0.45, 0.65)
	var dark: Material = A.mat(pal.dark, 0.8)
	var parts := []
	# Corps et planches avant/arriere.
	parts.append(A.box_part(Vector3(0.95, 0.42, 0.62),
		Vector3(0, 0.23, 0), Basis.IDENTITY, wood))
	for side in [-1.0, 1.0]:
		parts.append(A.box_part(Vector3(0.97, 0.07, 0.03),
			Vector3(0, 0.13, side * 0.315), Basis.IDENTITY, wood2))
		parts.append(A.box_part(Vector3(0.97, 0.07, 0.03),
			Vector3(0, 0.34, side * 0.315), Basis.IDENTITY, wood2))
	# Pieds.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			parts.append(A.box_part(Vector3(0.13, 0.06, 0.13),
				Vector3(sx * 0.38, 0.03, sz * 0.22),
				Basis.IDENTITY, dark))
	# Couvercle a deux pentes : bases explicites, normale inclinee.
	# Panneau avant : normale (0, cos, sin), faitage en z=0, y=0,68.
	var slope := deg_to_rad(38.0)
	for side in [-1.0, 1.0]:
		var normal := Vector3(0, cos(slope), side * sin(slope))
		var basis := A.basis_from_axes(Vector3.RIGHT, normal)
		parts.append(A.box_part(Vector3(0.99, 0.07, 0.40),
			Vector3(0, 0.56, side * 0.16), basis, wood2))
	# Pignons aux extremites, sous les pentes : prisme dont l'arete
	# locale Z devient l'axe X du coffre, base explicite directe.
	var gable_basis := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT)
	for sx in [-1.0, 1.0]:
		var prism := PrismMesh.new()
		prism.size = Vector3(0.62, 0.30, 0.07)
		prism.left_to_right = 0.5
		parts.append(A.part(prism, Transform3D(gable_basis,
			Vector3(sx * 0.44, 0.55, 0)), wood))
	# Faitage.
	parts.append(A.box_part(Vector3(1.0, 0.08, 0.15),
		Vector3(0, 0.69, 0), Basis.IDENTITY, wood))
	# Cerclages metalliques : corps, pentes et faitage alignes en x.
	for bx in [-0.32, 0.32]:
		for side in [-1.0, 1.0]:
			parts.append(A.box_part(Vector3(0.09, 0.44, 0.035),
				Vector3(bx, 0.23, side * 0.325),
				Basis.IDENTITY, band))
			var normal := Vector3(0, cos(slope), side * sin(slope))
			var basis := A.basis_from_axes(Vector3.RIGHT, normal)
			parts.append(A.box_part(Vector3(0.09, 0.09, 0.42),
				Vector3(bx, 0.56, side * 0.16), basis, band))
		parts.append(A.box_part(Vector3(0.09, 0.10, 0.17),
			Vector3(bx, 0.69, 0), Basis.IDENTITY, band))
	# Coins bas.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			parts.append(A.box_part(Vector3(0.06, 0.30, 0.06),
				Vector3(sx * 0.475, 0.18, sz * 0.31),
				Basis.IDENTITY, band))
	# Serrure avant (+Z) : plaque, anse verticale plan XY, trou noir,
	# gemme emissive au centre (lisible de loin, nourrit le glint).
	parts.append(A.box_part(Vector3(0.17, 0.22, 0.045),
		Vector3(0, 0.40, 0.335), Basis.IDENTITY, band))
	for p in A.ring_parts(0.055, 0.016, 0, 0.0, 0.01, band):
		var t: Transform3D = p.transform
		t.origin += Vector3(0, 0.53, 0.35)
		parts.append(A.part(p.mesh, t, p.material))
	parts.append(A.box_part(Vector3(0.045, 0.09, 0.02),
		Vector3(0, 0.36, 0.365), Basis.IDENTITY, dark))
	var gem := SphereMesh.new()
	gem.radius = 0.033
	gem.height = 0.066
	gem.radial_segments = 8
	gem.rings = 5
	parts.append(A.part(gem, Transform3D(Basis.IDENTITY,
		Vector3(0, 0.46, 0.365)), _emissive(pal.gem, 1.15)))
	# Poignees laterales : anneaux plan YZ (axe X), transform explicite
	# qui envoie le plan XY de ring_parts sur le plan ZY.
	var side_basis := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT)
	for sx in [-1.0, 1.0]:
		for p in A.ring_parts(0.09, 0.018, 0, 0.0, 0.01, band):
			var t: Transform3D = Transform3D(side_basis,
				Vector3(sx * 0.50, 0.30, 0)) * p.transform
			parts.append(A.part(p.mesh, t, p.material))
		parts.append(A.box_part(Vector3(0.04, 0.10, 0.10),
			Vector3(sx * 0.485, 0.40, 0), Basis.IDENTITY, band))
	return parts


static func make_chest(kind: String) -> Node3D:
	var node := A.merge_node(chest_parts(kind), "Coffre_" + kind)
	return node


## Vue portee : coffre en bas d'ecran, avant-bras et mains sur les
## cotes. Pivot : centre du coffre, serrure +Z vers la camera.
static func make_carried_view(kind: String, team_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CoffrePorte_" + kind
	var chest := make_chest(kind)
	chest.position = Vector3(0, -0.34, 0)
	root.add_child(chest)
	var skin: Material = A.mat(Color(0.78, 0.58, 0.42), 0.8)
	var sleeve: Material = A.mat(team_color, 0.85)
	var cuff: Material = A.mat(Color(0.94, 0.89, 0.76), 0.85)
	var parts := []
	for sx in [-1.0, 1.0]:
		var wrist := Vector3(sx * 0.55, -0.28, 0.14)
		var elbow := Vector3(sx * 0.74, -0.64, 0.50)
		parts.append(A.tube_part(elbow, wrist, 0.088, 0.072, 8, sleeve))
		parts.append(A.tube_part(wrist.lerp(elbow, 0.28),
			wrist.lerp(elbow, 0.05), 0.096, 0.090, 8, cuff))
		var hand := SphereMesh.new()
		hand.radius = 0.085
		hand.height = 0.17
		hand.radial_segments = 8
		hand.rings = 5
		var hand_basis := Basis(Vector3.RIGHT * 0.8, Vector3.UP * 1.15,
			Vector3.BACK * 1.3)
		parts.append(A.part(hand, Transform3D(hand_basis,
			Vector3(sx * 0.545, -0.22, 0.16)), skin))
		# Pouce pose sur le bord superieur du corps.
		parts.append(A.tube_part(Vector3(sx * 0.54, -0.15, 0.20),
			Vector3(sx * 0.42, -0.08, 0.30), 0.030, 0.026, 6, skin))
	root.add_child(A.merge_node(parts, "Mains"))
	return root


# ------------------------------------------------------------------
# Sons synthetises : pieces et murmure du coffre maudit
# ------------------------------------------------------------------

static func synth_coins() -> AudioStreamWAV:
	var sr := 22050
	var dur := 0.95
	var frames := int(sr * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var notes := [1568.0, 2093.0, 2637.0, 3136.0, 2093.0, 2637.0]
	var r := RandomNumberGenerator.new()
	r.seed = 19
	for i in frames:
		var t := float(i) / sr
		var v := 0.0
		for n in notes.size():
			var start := float(n) * 0.085
			if t < start:
				continue
			var lt := t - start
			var f: float = notes[n]
			v += (sin(TAU * f * lt) * 0.34
				+ sin(TAU * f * 2.76 * lt) * 0.16
				+ sin(TAU * f * 5.4 * lt) * 0.06) * exp(-lt * 9.0)
			if lt < 0.012:
				v += r.randf_range(-0.25, 0.25) * (1.0 - lt / 0.012)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.data = data
	return stream


static func synth_murmur() -> AudioStreamWAV:
	var sr := 22050
	var dur := 1.7
	var frames := int(sr * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var r := RandomNumberGenerator.new()
	r.seed = 23
	var lp := 0.0
	var lp2 := 0.0
	for i in frames:
		var t := float(i) / sr
		var swell := sin(PI * clampf(t / dur, 0.0, 1.0))
		swell *= 0.65 + 0.35 * sin(TAU * 2.3 * t)
		lp += 0.06 * (r.randf_range(-1.0, 1.0) - lp)
		lp2 += 0.012 * (lp - lp2)
		var voice := sin(TAU * (72.0 - 14.0 * t) * t) * 0.16
		var v := ((lp - lp2) * 2.6 + voice) * swell
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.data = data
	return stream


# ------------------------------------------------------------------
# Mise en place
# ------------------------------------------------------------------

func setup(main_node: Node3D, fps_node: Node3D) -> void:
	m = main_node
	fps = fps_node
	rng.seed = 20261219
	name = "Butin"
	if not m.sounds.has("coins"):
		m.sounds["coins"] = synth_coins()
	if not m.sounds.has("murmur"):
		m.sounds["murmur"] = synth_murmur()
	_build_wreck()
	_build_spots()
	_build_views()
	reset()


func _build_views() -> void:
	if not m.cam:
		return
	# La fusion statique de main regroupe les viewmodels en meshes
	# anonymes sous la camera : les rattacher a l'ancre de main pour
	# pouvoir masquer toutes les armes quand un coffre est porte.
	# Sans effet si la fusion preserve un jour les noeuds d'items.
	if fps and fps.hand_anchor:
		for child in m.cam.get_children():
			if child is MeshInstance3D:
				child.reparent(fps.hand_anchor, true)
	for kind in KINDS:
		var view := make_carried_view(kind, m.TEAM_COLORS[0])
		view.position = Vector3(0, -0.50, -0.80)
		view.scale = Vector3.ONE * 0.58
		view.rotation.x = 0.10
		view.visible = false
		_no_shadow(view)
		m.cam.add_child(view)
		view_nodes[kind] = view


func _no_shadow(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = \
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_no_shadow(child)


func _build_wreck() -> void:
	# Epave en eau peu profonde au sud-est de l'ile centrale : coque
	# brisee, membrures, mat penche, voile dechiree, pont partiel ou
	# un coffre peut apparaitre. Construite via assets_lib.
	var wood: Material = A.mat(Color(0.34, 0.22, 0.13), 0.9)
	var wood2: Material = A.mat(Color(0.46, 0.32, 0.19), 0.9)
	var dark: Material = A.mat(Color(0.20, 0.14, 0.09), 0.9)
	var parts := []
	# Quille inclinee, proue relevee vers +X local.
	var keel_basis := A.basis_from_axes(
		Vector3(cos(0.14), sin(0.14), 0), Vector3(-sin(0.14), cos(0.14), 0))
	parts.append(A.box_part(Vector3(8.4, 0.4, 0.55),
		Vector3(0, 0.45, 0), keel_basis, dark))
	# Bordes bas, un cote effondre.
	for side in [-1.0, 1.0]:
		var h := 1.15 if side > 0.0 else 0.55
		var tilt: float = 0.30 * side
		var basis := A.basis_from_axes(Vector3.RIGHT,
			Vector3(0, cos(tilt), sin(tilt)))
		parts.append(A.box_part(Vector3(7.6, h, 0.16),
			Vector3(-0.2, 0.55 + h * 0.4, side * 1.55), basis, wood))
	# Membrures en arc, tubes segment par segment.
	for rx in [-3.2, -1.8, -0.4, 1.0, 2.4]:
		var prev := Vector3(rx, 0.35, -1.7)
		for i in range(1, 7):
			var a := PI * float(i) / 6.0
			var p := Vector3(rx, 0.35 + sin(a) * 1.55, -cos(a) * 1.7)
			parts.append(A.tube_part(prev, p, 0.09, -1.0, 6, wood2))
			prev = p
	# Pont partiel : planches a 1,5 m, trous assumes.
	for i in 7:
		if i == 3:
			continue
		var basis := A.basis_from_axes(
			Vector3(cos(0.05), 0, -sin(0.05)), Vector3.UP)
		parts.append(A.box_part(Vector3(0.92, 0.10, 3.1),
			Vector3(-3.0 + float(i) * 0.98, 1.52, 0), basis,
			wood2 if i % 2 == 0 else wood))
	# Mat brise penche et vergue.
	parts.append(A.tube_part(Vector3(0.9, 1.1, 0), Vector3(2.9, 6.4, 0.9),
		0.15, 0.09, 8, dark))
	parts.append(A.tube_part(Vector3(1.6, 4.6, -1.7), Vector3(2.5, 5.3, 1.9),
		0.07, 0.05, 6, dark))
	# Tonneaux et caisse renverses.
	for bp in [Vector3(-2.6, 0.75, 2.3), Vector3(3.4, 0.55, -2.2)]:
		parts.append(A.tube_part(bp - Vector3(0, 0.42, 0),
			bp + Vector3(0, 0.42, 0), 0.36, 0.36, 10, wood2))
	var crate_basis := Basis(Vector3.UP, 0.7)
	parts.append(A.box_part(Vector3(0.85, 0.85, 0.85),
		Vector3(-3.6, 0.7, -1.9), crate_basis, wood))
	var root := A.merge_node(parts, "Epave")
	root.transform = Transform3D(Basis(Vector3.UP, WRECK_YAW), WRECK_POS)
	add_child(root)
	# Voile dechiree, double face, base explicite.
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color(0.88, 0.82, 0.68)
	sail_mat.roughness = 0.95
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(2.7, 2.3)
	quad.material = sail_mat
	var sail := MeshInstance3D.new()
	sail.mesh = quad
	sail.transform = Transform3D(
		A.basis_from_axes(Vector3(0.25, 0.18, 1.0), Vector3(-0.35, 1.0, 0.1)),
		Vector3(2.15, 4.15, 0.15))
	root.add_child(sail)
	# Collision franchissable (support_height) et obstacle de coque.
	m.colliders.append({"pos": Vector2(WRECK_POS.x, WRECK_POS.z),
		"r": 5.2, "top": 1.62, "bottom": -1.2, "base": 0.15,
		"climb": true, "kind": "epave"})
	m.ship_obstacles.append({"a": Vector2(WRECK_POS.x, WRECK_POS.z),
		"b": Vector2(WRECK_POS.x, WRECK_POS.z), "r": 6.0})


func _build_spots() -> void:
	spots.clear()
	# Iles neutres : cfg present et loin des deux forts.
	var idx := 0
	for isl in m.islands:
		if not isl.has("cfg"):
			continue
		var pos: Vector2 = isl.pos
		if pos.distance_to(m.bases[0]) < 80.0 \
				or pos.distance_to(m.bases[1]) < 80.0:
			continue
		var best := Vector3.ZERO
		var best_score := -1.0e9
		# Le coffre vit au point d'interet, au bout du chemin :
		# vigie, ruine ou campement, jamais un point au hasard.
		for poi in m.island_pois:
			if poi.ile == pos:
				var pp: Vector3 = poi.pos
				# Decale du centre de la structure, toujours au sol.
				var off_p := Vector2(pp.x - pos.x, pp.z - pos.y)
				var side := Vector2(-off_p.y, off_p.x).normalized() \
					if off_p.length() > 0.5 else Vector2.RIGHT
				var cand2 := Vector2(pp.x, pp.z) + side * 3.4
				var cy: float = m.ground_height_world(cand2)
				if cy > 0.8:
					best = Vector3(cand2.x, cy, cand2.y)
					best_score = 100.0
		for frac in [0.18, 0.30, 0.42, 0.55, 0.68]:
			for i in 16:
				var ang := float(idx) * 2.39996 + float(i) * TAU / 16.0
				var off: Vector2 = Vector2(cos(ang), sin(ang)) \
					* float(isl.r) * frac
				var y: float = m._island_height(isl.cfg, off)
				var slope: float = m._island_slope(isl.cfg, off)
				if y < 1.1 or slope > 0.85:
					continue
				var score := y - slope * 4.0
				if score > best_score:
					best_score = score
					best = Vector3(pos.x + off.x, y, pos.y + off.y)
		if best_score > -1.0e8:
			var dir_out := Vector2(best.x - pos.x, best.z - pos.y)
			dir_out = dir_out.normalized() if dir_out.length() > 0.01 \
				else Vector2.RIGHT
			var spot_nom := "ile neutre"
			for poi in m.island_pois:
				if poi.ile == pos:
					spot_nom = String(poi.nom)
			spots.append({"pos": best, "genre": "ile",
				"shore": float(isl.r) + 24.0, "nom": spot_nom,
				"approach": pos + dir_out * (float(isl.r) + 16.0)})
		idx += 1
	# Rochers marins : sommet mesure par support_height.
	for rp in ROCK_SPOTS:
		var best_p: Vector2 = rp
		var best_y := -99.0
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				var p: Vector2 = rp + Vector2(float(dx), float(dz))
				var y: float = m.support_height(p, 30.0)
				if y > best_y:
					best_y = y
					best_p = p
		if best_y > 0.8:
			spots.append({"pos": Vector3(best_p.x, best_y, best_p.y),
				"genre": "rocher", "shore": 34.0, "nom": "rocher marin"})
	# Epave : sur le pont partiel.
	var wreck_local := Vector3(-1.4, 1.62, 0.2)
	var wreck_world := Transform3D(Basis(Vector3.UP, WRECK_YAW),
		WRECK_POS) * wreck_local
	spots.append({"pos": wreck_world, "genre": "epave",
		"shore": 34.0, "nom": "epave"})


func reset() -> void:
	# Registre carte : aucun coffre de rumeur, seulement les vrais
	# coffres spawnes ci-dessous, via butin_register_chest.
	if m and m.has_method("butin_clear_chests"):
		m.butin_clear_chests()
	for chest in chests:
		if is_instance_valid(chest.node):
			(chest.node as Node).queue_free()
	chests.clear()
	or_equipe = [0, 0]
	renommee = [0, 0]
	coffres_livres = [0, 0]
	player_chest_id = -1
	respawn_queue.clear()
	spawn_count = 0
	team_cooldown = [45.0, 60.0]
	carry_prompt_t = 0.0
	for ship in m.ships:
		ship.erase("butin_cible")
		ship.erase("butin_coffre")
	if fps:
		for c in fps.crew:
			c.erase("butin_cible")
			c.erase("butin_coffre")
	for kind in view_nodes:
		(view_nodes[kind] as Node3D).visible = false
	# Ouverture lisible : centre, nord, sud, epave, est. Pas de maudit
	# dans les premiers coffres, la boucle s'apprend sans punition.
	var anchors := [Vector2(0, 0), Vector2(0, -95), Vector2(0, 105),
		Vector2(WRECK_POS.x, WRECK_POS.z), Vector2(90, -80)]
	var used := {}
	var kinds := ["commun", "commun", "rare", "commun", "commun"]
	for i in anchors.size():
		var best := -1
		var best_d := 1.0e9
		for s in spots.size():
			if used.has(s):
				continue
			var sp: Vector3 = spots[s].pos
			var d := Vector2(sp.x, sp.z).distance_to(anchors[i])
			if d < best_d:
				best_d = d
				best = s
		if best >= 0:
			used[best] = true
			spawn_chest(best, kinds[i])


# ------------------------------------------------------------------
# Apparition
# ------------------------------------------------------------------

func _roll_kind() -> String:
	if spawn_count < 4:
		return "commun" if rng.randf() < 0.75 else "rare"
	var maudit_active := false
	for chest in chests:
		if chest.kind == "maudit" and chest.state not in ["livre", "perdu"]:
			maudit_active = true
	var roll := rng.randf()
	if roll < 0.08 and not maudit_active:
		return "maudit"
	if roll < 0.32:
		return "rare"
	return "commun"


func _glint_texture() -> Texture2D:
	if _glint_tex:
		return _glint_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(float(x) - 31.5, float(y) - 31.5).length() / 31.5
			var core := pow(clampf(1.0 - d, 0.0, 1.0), 3.0)
			var cross := pow(clampf(1.0 - absf(float(x) - 31.5) / 3.0,
				0.0, 1.0), 2.0) * clampf(1.0 - d, 0.0, 1.0)
			cross += pow(clampf(1.0 - absf(float(y) - 31.5) / 3.0,
				0.0, 1.0), 2.0) * clampf(1.0 - d, 0.0, 1.0)
			var a := clampf(core + cross * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_glint_tex = ImageTexture.create_from_image(img)
	return _glint_tex


func _make_glint(kind: String) -> MeshInstance3D:
	var pal := _palette(kind)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = _glint_texture()
	mat.albedo_color = Color(pal.gem.r, pal.gem.g, pal.gem.b, 0.0)
	mat.no_depth_test = false
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Glint"
	mi.mesh = quad
	mi.position = Vector3(0, 0.95, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func spawn_chest(spot_idx: int, kind_override := "") -> Dictionary:
	var spot: Dictionary = spots[spot_idx]
	var chest := _spawn_at(spot.pos, kind_override, "sol", spot_idx,
		float(spot.shore))
	chest["approach"] = spot.get("approach",
		Vector2(spot.pos.x, spot.pos.z))
	return chest


func spawn_chest_at(pos: Vector3, kind: String,
		state := "sol") -> Dictionary:
	return _spawn_at(pos, kind, state, -1, 34.0)


func _spawn_at(pos: Vector3, kind_override: String, state: String,
		spot_idx: int, shore: float) -> Dictionary:
	var kind := kind_override if kind_override != "" else _roll_kind()
	var cfg: Dictionary = KINDS[kind]
	var value := rng.randi_range(int(cfg.or_min), int(cfg.or_max))
	var node := make_chest(kind)
	node.position = pos
	add_child(node)
	var glint := _make_glint(kind)
	node.add_child(glint)
	var chest := {
		"id": next_id, "kind": kind, "value": value,
		"renown": maxi(1, int(round(float(value) / 50.0))),
		"state": state, "pos": pos, "vel": Vector3.ZERO,
		"node": node, "glint": glint, "spot": spot_idx,
		"shore": shore, "yaw": rng.randf() * TAU,
		"phase": rng.randf() * TAU, "float_t": FLOAT_TIME,
		"noise_t": rng.randf_range(3.0, 6.0),
		"reserve_ship": -1, "hunt_t": 0.0, "aboard": -1,
		"local": Vector3.ZERO, "equipage": {},
		"approach": Vector2(pos.x, pos.z),
	}
	next_id += 1
	spawn_count += 1
	chests.append(chest)
	_sync_node(chest)
	_sync_registry(chest)
	return chest


# Couture carte et renommee : chaque coffre physique est enregistre
# sous coffre_<id>, position et valeur reelles. Actif pour la croix
# seulement quand il est prenable (sol, flotte, coule recuperable) ;
# porte, en cargaison ou livre, la croix vise un autre coffre.
# Le maudit est marque : la croix le signale en priorite, c'est le
# gros pari de la manche.
func _registry_id(chest: Dictionary) -> String:
	return "coffre_%d" % int(chest.id)


func _sync_registry(chest: Dictionary) -> void:
	if not m or not m.has_method("butin_register_chest"):
		return
	var active: bool = String(chest.state) in ["sol", "flotte", "coule"]
	m.butin_register_chest(_registry_id(chest),
		Vector2(chest.pos.x, chest.pos.z), int(chest.value),
		String(chest.kind) == "maudit", active)


# Miroir lecture seule des totaux d'equipe : la source unique est
# renommee.gd (coffres, secrets, captures). or_equipe et renommee
# restent lisibles pour les tests et les suffixes, jamais comptes ici.
func _sync_totals() -> void:
	if m and m.renommee:
		or_equipe = m.renommee.gold.duplicate()
		renommee = m.renommee.renown.duplicate()


# Objectif secondaire equilibrage : coffres prenables, point
# d'approche en eau libre pour ceux a terre, taken si deja reserve
# ou maudit (les bots navires refusent le maudit).
func loot_points() -> Array:
	var out: Array = []
	for chest in chests:
		if String(chest.state) not in ["sol", "flotte"]:
			continue
		var taken: bool = int(chest.reserve_ship) >= 0 \
			or not (chest.equipage as Dictionary).is_empty() \
			or String(chest.kind) == "maudit"
		out.append({
			"pos": chest.approach if String(chest.state) == "sol"
				else Vector2(chest.pos.x, chest.pos.z),
			"value": float(chest.value),
			"taken": taken,
			"id": int(chest.id),
		})
	return out


func get_chest(id: int) -> Dictionary:
	for chest in chests:
		if int(chest.id) == id:
			return chest
	return {}


func active_count() -> int:
	var n := 0
	for chest in chests:
		if chest.state not in ["livre", "perdu"]:
			n += 1
	return n


func _spot_free(spot_idx: int) -> bool:
	for chest in chests:
		if int(chest.spot) == spot_idx \
				and chest.state not in ["livre", "perdu"]:
			return false
	return true


func _schedule_respawn(delay := -1.0) -> void:
	respawn_queue.append(rng.randf_range(32.0, 55.0)
		if delay < 0.0 else delay)


func _try_respawn() -> void:
	if active_count() >= TARGET_ACTIVE:
		return
	var ppos := Vector2.ZERO
	if fps and fps.active:
		var pp: Vector3 = fps.player_world_pos()
		ppos = Vector2(pp.x, pp.z)
	var candidates := []
	for s in spots.size():
		if not _spot_free(s):
			continue
		var sp: Vector3 = spots[s].pos
		if fps and fps.active \
				and Vector2(sp.x, sp.z).distance_to(ppos) < 55.0:
			continue
		candidates.append(s)
	if candidates.is_empty():
		respawn_queue.append(6.0)
		return
	spawn_chest(candidates[rng.randi_range(0, candidates.size() - 1)])


# ------------------------------------------------------------------
# Joueur : portage, prompts, limites
# ------------------------------------------------------------------

func player_carrying() -> bool:
	return player_chest_id != -1


func player_chest() -> Dictionary:
	return get_chest(player_chest_id)


func blocks_weapons() -> bool:
	return player_carrying()


func speed_cap(mode: String) -> float:
	if not player_carrying():
		return 999.0
	var maudit: bool = player_chest().kind == "maudit"
	if mode == "swim":
		return 2.0 if maudit else 2.7
	return 2.9 if maudit else 3.7


func climb_factor() -> float:
	if not player_carrying():
		return 1.0
	return 0.45 if player_chest().kind == "maudit" else 0.55


func nearest_player_chest() -> Dictionary:
	if not fps or fps.dead_t > 0.0 or fps.station != "":
		return {}
	if fps.mode not in ["world", "swim", "deck"]:
		return {}
	var ppos: Vector3 = fps.player_world_pos()
	var best := {}
	var best_d := PICKUP_RADIUS
	for chest in chests:
		if chest.state not in ["sol", "flotte", "coule", "pont"]:
			continue
		if chest.state == "coule" and float(chest.pos.y) < -3.5:
			continue
		var d := ppos.distance_to(chest.pos)
		if d < best_d:
			best_d = d
			best = chest
	return best


func prompt_text() -> String:
	if player_carrying():
		if carry_prompt_t <= 0.0:
			return ""
		if player_chest().kind == "maudit":
			return "Coffre maudit porté · il murmure · X lâcher"
		return "Coffre porté · X lâcher · cap sur ton fort"
	var chest := nearest_player_chest()
	if chest.is_empty():
		return ""
	if fps.carrying:
		return "Mains pleines : le drapeau d'abord"
	match String(chest.kind):
		"maudit":
			return "F > coffre maudit · %d or · il murmure" % int(chest.value)
		"rare":
			return "F > coffre rare · %d or" % int(chest.value)
		_:
			return "F > prendre le coffre · %d or" % int(chest.value)


func try_interact() -> bool:
	if not fps or fps.dead_t > 0.0 or fps.station != "" \
			or fps.mode == "climb":
		return false
	if player_carrying():
		# Mains pleines : pas de station, pas de pickup. L'echelle de
		# coque reste possible, grimpe ralentie.
		if not fps.nearest_station().is_empty() \
				or not fps.nearest_pickup().is_empty():
			m._show_msg("Mains pleines : X pour lâcher le coffre d'abord.")
			return true
		return false
	var chest := nearest_player_chest()
	if chest.is_empty():
		return false
	if fps.carrying:
		m._show_msg("Mains pleines : tu portes déjà le drapeau.")
		return true
	_pickup_player(chest)
	return true


func _pickup_player(chest: Dictionary) -> void:
	_clear_reserve(chest)
	chest.state = "porte_joueur"
	chest.aboard = -1
	player_chest_id = int(chest.id)
	carry_prompt_t = 7.0
	fps.item_raised = false
	(chest.node as Node3D).visible = false
	m._play("hit", fps.player_world_pos() + Vector3(0, 1, 0), -13.0)
	match String(chest.kind):
		"maudit":
			m._show_msg("Coffre maudit pris (%d or). Il murmure et te ralentit. Cap sur ton fort." % int(chest.value))
			m._play("murmur", fps.player_world_pos(), -7.0)
		"rare":
			m._show_msg("Coffre rare pris (%d or). Mains pleines : pas de sprint, pas d'arme. X pour lâcher." % int(chest.value))
		_:
			m._show_msg("Coffre pris (%d or). Mains pleines : pas de sprint, pas d'arme. X pour lâcher." % int(chest.value))
	m._show_hud_banner(3.5)


func drop_player_chest() -> bool:
	if not player_carrying() or not fps:
		return false
	var chest := player_chest()
	player_chest_id = -1
	carry_prompt_t = 0.0
	var fwd := Vector3(-sin(fps.yaw), 0, -cos(fps.yaw))
	(chest.node as Node3D).visible = true
	if fps.mode == "deck":
		var ship: Dictionary = m.ships[fps.deck_ship]
		var world: Vector3 = fps.player_world_pos() + fwd * 0.95
		var local: Vector3 = (ship.node as Node3D).to_local(world)
		local.x = clampf(local.x, -2.6, 2.6)
		local.z = clampf(local.z, -8.6, 4.2)
		local.y = fps.deck_y(local.z)
		chest.state = "pont"
		chest.aboard = int(ship.id)
		chest.local = local
		m._show_msg("Coffre posé sur le pont. Il voyage avec le navire.")
	else:
		chest.state = "tombe"
		chest.pos = fps.player_world_pos() + fwd * 0.9 + Vector3(0, 0.9, 0)
		chest.vel = fwd * 1.3 + Vector3(0, 0.4, 0)
		chest.yaw = fps.yaw + PI
	_sync_node(chest)
	return true


func on_player_death() -> void:
	if not player_carrying():
		return
	var chest := player_chest()
	player_chest_id = -1
	(chest.node as Node3D).visible = true
	if fps.mode == "deck":
		var ship: Dictionary = m.ships[fps.deck_ship]
		chest.state = "pont"
		chest.aboard = int(ship.id)
		chest.local = Vector3(clampf(fps.local_pos.x, -2.6, 2.6),
			fps.deck_y(fps.local_pos.z), clampf(fps.local_pos.z, -8.6, 4.2))
	else:
		chest.state = "tombe"
		chest.pos = fps.player_world_pos() + Vector3(0, 0.8, 0)
		chest.vel = Vector3.ZERO
	_sync_node(chest)


# ------------------------------------------------------------------
# Livraison, or et renommee
# ------------------------------------------------------------------

func title_for(renown: int) -> String:
	# Meme echelle que renommee.gd : Mousse, Flibustier, Capitaine,
	# Legende. Une seule echelle de titres dans tout le jeu.
	if renown >= 200:
		return "Légende"
	if renown >= 100:
		return "Capitaine"
	if renown >= 40:
		return "Flibustier"
	return "Mousse"


func banner_suffix() -> String:
	if or_equipe[0] == 0 and or_equipe[1] == 0:
		return ""
	return " · OR %d : %d" % [or_equipe[0], or_equipe[1]]


func pause_suffix() -> String:
	return "\nButin : or %d : %d, renommée %d : %d (%s)." % [
		or_equipe[0], or_equipe[1], renommee[0], renommee[1],
		title_for(renommee[0])]


func end_suffix() -> String:
	return " · or %d : %d · renommée %d : %d" % [
		or_equipe[0], or_equipe[1], renommee[0], renommee[1]]


func objective_override() -> String:
	if not player_carrying():
		return ""
	var chest := player_chest()
	if chest.kind == "maudit":
		return "Coffre maudit porté : il murmure, cap sur ton fort violet !"
	return "Coffre porté (%d or) : cap sur ton fort violet, X pour lâcher." % int(chest.value)


func deliver(chest: Dictionary, team: int, source: String) -> void:
	if chest.state in ["livre", "perdu"]:
		return
	_clear_reserve(chest)
	if int(chest.id) == player_chest_id:
		player_chest_id = -1
	for ship in m.ships:
		if int(ship.get("butin_coffre", -1)) == int(chest.id):
			ship.erase("butin_coffre")
		if int(ship.get("butin_cible", -1)) == int(chest.id):
			ship.erase("butin_cible")
	if fps:
		for c in fps.crew:
			if int(c.get("butin_coffre", -1)) == int(chest.id):
				c.erase("butin_coffre")
			if int(c.get("butin_cible", -1)) == int(chest.id):
				c.erase("butin_cible")
	chest.state = "livre"
	chest.aboard = -1
	(chest.node as Node3D).visible = false
	# Or et renommee comptes une seule fois, dans renommee.gd, via
	# le hook de livraison. Repli butin_add_gold si le coffre n'etait
	# pas au registre (spawn de test hors registre, par exemple).
	var detail: Dictionary = m.butin_deliver_chest(team,
		_registry_id(chest))
	var renown_gain := 25 + int(chest.value) / 20
	if detail.is_empty():
		m.butin_add_gold(team, int(chest.value), renown_gain)
	else:
		renown_gain = int(detail.renown_gain)
	chest.renown = renown_gain
	_sync_totals()
	coffres_livres[team] += 1
	_schedule_respawn()
	var fort := Vector3(m.bases[team].x, 8.0, m.bases[team].y)
	m._burst(fort, Color(0.95, 0.78, 0.30), 46, 11.0)
	m._burst(fort, m.TEAM_COLORS[team], 30, 9.0)
	if source == "joueur":
		m._play_ui("coins")
		m._show_msg("Coffre livré : +%d or, renommée +%d. Or des violets : %d." % [
			int(chest.value), renown_gain, or_equipe[0]])
	elif team == 0:
		m._play("coins", fort, -4.0)
		m._show_msg("Un équipage violet livre un coffre : +%d or. Or des violets : %d." % [
			int(chest.value), or_equipe[0]])
	else:
		m._play("coins", fort, -4.0)
		m._show_msg("Les rouges livrent un coffre : +%d or. À toi de répondre." % int(chest.value))
	m._show_hud_banner(4.5)


func _clear_reserve(chest: Dictionary) -> void:
	if int(chest.reserve_ship) >= 0:
		var ship: Dictionary = m.ships[int(chest.reserve_ship)]
		if int(ship.get("butin_cible", -1)) == int(chest.id):
			ship.erase("butin_cible")
	chest.reserve_ship = -1
	chest.equipage = {}


# ------------------------------------------------------------------
# Bots navires : chasse occasionnelle, CTF toujours prioritaire
# ------------------------------------------------------------------

func ship_speed_factor(ship: Dictionary) -> float:
	return 0.94 if ship.has("butin_coffre") else 1.0


func bot_target_override(ship: Dictionary) -> Dictionary:
	if ship.has("butin_coffre"):
		return {"active": true, "pos": m.bases[int(ship.team)]}
	if ship.has("butin_cible"):
		var chest := get_chest(int(ship.butin_cible))
		if not chest.is_empty() and chest.state in ["sol", "flotte"]:
			# Cap sur le point d'approche en eau libre, pas sur le
			# coffre a terre : eviter l'orbite d'evitement d'ile.
			return {"active": true, "pos": chest.approach
				if chest.state == "sol"
				else Vector2(chest.pos.x, chest.pos.z)}
	return {"active": false, "pos": Vector2.ZERO}


func force_assign_bot(ship: Dictionary, chest: Dictionary) -> void:
	ship["butin_cible"] = int(chest.id)
	chest.reserve_ship = int(ship.id)
	chest.hunt_t = 90.0


func _ctf_calm(team: int) -> bool:
	var own: Dictionary = m.logic.flags[team]
	var enemy: Dictionary = m.logic.flags[1 - team]
	if own.carrier != -1 or own.dropped:
		return false
	if enemy.carrier != -1 and int(m.ships[int(enemy.carrier)].team) == team:
		return false
	return true


func _update_bot_ships(dt: float) -> void:
	for team in 2:
		team_cooldown[team] = maxf(0.0, team_cooldown[team] - dt)
	# Couture equilibrage : le role butin de Logic.assign_roles
	# (loot_points, drapeaux a la maison, equipe au complet) devient
	# un vrai chasseur ici, avec prise, retour et livraison. Sans
	# coffre eligible ou si un coequipier chasse deja, attaquant.
	for ship in m.ships:
		if String(ship.role) != "butin" or ship.has("butin_cible") \
				or ship.has("butin_coffre"):
			continue
		var busy: bool = team_cooldown[int(ship.team)] > 0.0
		for other in m.ships:
			if other.id != ship.id and other.team == ship.team \
					and (other.has("butin_cible")
					or other.has("butin_coffre")):
				busy = true
		var best: Dictionary = {}
		var best_d := 1.0e9
		if not busy:
			for chest in chests:
				if String(chest.state) not in ["sol", "flotte"] \
						or String(chest.kind) == "maudit" \
						or int(chest.reserve_ship) >= 0 \
						or not (chest.equipage as Dictionary).is_empty():
					continue
				var d: float = ship.pos.distance_to(
					Vector2(chest.pos.x, chest.pos.z))
				if d < best_d:
					best_d = d
					best = chest
		if best.is_empty():
			ship.role = "attaquant"
		else:
			force_assign_bot(ship, best)
	# Chasse en cours : abandon si le CTF reprend la main, prise a
	# portee de chaloupe, livraison au fort, perte si coque basse.
	for ship in m.ships:
		if ship.has("butin_coffre"):
			var chest := get_chest(int(ship.butin_coffre))
			if chest.is_empty():
				ship.erase("butin_coffre")
				continue
			if float(ship.sinking) > 0.3 or float(ship.hp) < 28.0:
				ship.erase("butin_coffre")
				chest.state = "flotte"
				chest.float_t = FLOAT_TIME
				chest.pos = Vector3(ship.pos.x, 0, ship.pos.y)
				(chest.node as Node3D).visible = true
				m._show_msg("Un coffre passe par-dessus bord !")
				team_cooldown[int(ship.team)] = 40.0
			elif ship.pos.distance_to(m.bases[int(ship.team)]) < 52.0:
				deliver(chest, int(ship.team), "bot")
				team_cooldown[int(ship.team)] = rng.randf_range(150.0, 210.0)
			continue
		if not ship.has("butin_cible"):
			continue
		var cible := get_chest(int(ship.butin_cible))
		if cible.is_empty() or cible.state not in ["sol", "flotte"] \
				or String(ship.role) in ["porteur", "reparation",
					"intercepteur", "retour"] \
				or float(ship.sinking) > 0.0 or float(ship.hp) < 40.0:
			ship.erase("butin_cible")
			if not cible.is_empty():
				cible.reserve_ship = -1
			team_cooldown[int(ship.team)] = 25.0
			continue
		cible.hunt_t = float(cible.hunt_t) - dt
		if float(cible.hunt_t) <= 0.0:
			ship.erase("butin_cible")
			cible.reserve_ship = -1
			team_cooldown[int(ship.team)] = 30.0
			continue
		var chest2 := Vector2(cible.pos.x, cible.pos.z)
		var reach: float = float(cible.shore) if cible.state == "sol" else 30.0
		if ship.pos.distance_to(chest2) < reach:
			ship.erase("butin_cible")
			ship["butin_coffre"] = int(cible.id)
			cible.reserve_ship = -1
			cible.state = "porte_navire"
			cible.aboard = int(ship.id)
			cible.local = Vector3(0.9, 0, 3.4)
			if fps:
				cible.local.y = fps.deck_y(3.4)
			if int(ship.team) == 0:
				m._show_msg("Un équipage violet a pris un coffre, cap sur ton fort.")
			else:
				m._show_msg("Les rouges ont pris un coffre. Intercepte-les !")
			m._show_hud_banner(3.5)
	# Nouvelle chasse, occasionnelle : une par equipe, CTF calme,
	# jamais le coffre maudit, jamais sous le nez du joueur.
	bot_check_t -= dt
	if bot_check_t > 0.0:
		return
	bot_check_t = 1.0
	var ppos := Vector2(9999, 9999)
	if fps and fps.active:
		var pp: Vector3 = fps.player_world_pos()
		ppos = Vector2(pp.x, pp.z)
	for team in 2:
		if team_cooldown[team] > 0.0 or not _ctf_calm(team):
			continue
		var busy := false
		for ship in m.ships:
			if int(ship.team) == team and (ship.has("butin_cible")
					or ship.has("butin_coffre")):
				busy = true
		if busy:
			continue
		var best_ship: Dictionary = {}
		var best_chest: Dictionary = {}
		var best_score := 1.0e9
		for ship in m.ships:
			if int(ship.team) != team or float(ship.sinking) > 0.0:
				continue
			if bool(ship.player) and not m.player_is_bot:
				continue
			if String(ship.role) not in ["attaquant", "defenseur"]:
				continue
			if float(ship.hp) < 55.0:
				continue
			for chest in chests:
				if chest.state not in ["sol", "flotte"]:
					continue
				if chest.kind == "maudit" or int(chest.reserve_ship) >= 0:
					continue
				if not (chest.equipage as Dictionary).is_empty():
					continue
				var chest2 := Vector2(chest.pos.x, chest.pos.z)
				var d: float = ship.pos.distance_to(chest2)
				if d > 150.0:
					continue
				if chest2.distance_to(ppos) < (40.0 if team == 1 else 25.0):
					continue
				var score := d - float(chest.value) * 0.15
				if score < best_score:
					best_score = score
					best_ship = ship
					best_chest = chest
		if not best_ship.is_empty() and rng.randf() < 0.15:
			force_assign_bot(best_ship, best_chest)
			team_cooldown[team] = 20.0


# ------------------------------------------------------------------
# Equipages : garde porteur et defense
# ------------------------------------------------------------------

func crew_goal(c: Dictionary) -> Dictionary:
	if c.has("butin_coffre"):
		var chest := get_chest(int(c.butin_coffre))
		if not chest.is_empty():
			return {"active": true,
				"pos": fps.fort_local_to_world(int(c.fort), Vector2(10, 0))}
	if c.has("butin_cible"):
		var cible := get_chest(int(c.butin_cible))
		if not cible.is_empty() and cible.state == "sol":
			return {"active": true, "pos": cible.pos}
	return {"active": false, "pos": Vector3.ZERO}


func crew_speed_factor(c: Dictionary) -> float:
	if not c.has("butin_coffre"):
		return 1.0
	var chest := get_chest(int(c.butin_coffre))
	return 0.62 if not chest.is_empty() and chest.kind == "maudit" else 0.74


func on_crew_death(c: Dictionary) -> void:
	if c.has("butin_coffre"):
		var chest := get_chest(int(c.butin_coffre))
		c.erase("butin_coffre")
		if not chest.is_empty():
			chest.state = "tombe"
			chest.pos = fps.crew_world_pos(c) + Vector3(0, 0.8, 0)
			chest.vel = Vector3.ZERO
			(chest.node as Node3D).visible = true
			_sync_node(chest)
	if c.has("butin_cible"):
		var cible := get_chest(int(c.butin_cible))
		c.erase("butin_cible")
		if not cible.is_empty():
			cible.equipage = {}


func _update_crew(dt: float) -> void:
	if not fps:
		return
	# Porteur en cours : prise puis livraison au mat du fort.
	for c in fps.crew:
		if c.has("butin_cible"):
			var cible := get_chest(int(c.butin_cible))
			if cible.is_empty() or cible.state != "sol" \
					or float(c.hp) <= 0.0 or float(c.alert) > 0.6:
				c.erase("butin_cible")
				if not cible.is_empty():
					cible.equipage = {}
			elif fps.crew_world_pos(c).distance_to(cible.pos) < 1.9:
				c.erase("butin_cible")
				c["butin_coffre"] = int(cible.id)
				cible.equipage = {}
				cible.state = "porte_equipage"
				(cible.node as Node3D).visible = true
		if c.has("butin_coffre"):
			var chest := get_chest(int(c.butin_coffre))
			if chest.is_empty():
				c.erase("butin_coffre")
			elif float(c.hp) > 0.0:
				var mast: Vector3 = fps.fort_local_to_world(
					int(c.fort), Vector2(10, 0))
				if fps.crew_world_pos(c).distance_to(mast) < 3.4:
					deliver(chest, int(c.team), "equipage")
	# Assignation : un garde rapporte un coffre tombe pres du fort.
	crew_check_t -= dt
	if crew_check_t > 0.0:
		return
	crew_check_t = 0.6
	for chest in chests:
		if chest.state != "sol" or int(chest.reserve_ship) >= 0:
			continue
		if not (chest.equipage as Dictionary).is_empty():
			continue
		var chest2 := Vector2(chest.pos.x, chest.pos.z)
		for team in 2:
			if chest2.distance_to(m.bases[team]) > 32.0:
				continue
			var best: Dictionary = {}
			var best_d := 1.0e9
			for c in fps.crew:
				if int(c.fort) != team or float(c.hp) <= 0.0:
					continue
				if c.has("butin_cible") or c.has("butin_coffre"):
					continue
				if float(c.alert) > 0.4:
					continue
				var d: float = fps.crew_world_pos(c).distance_to(chest.pos)
				if d < best_d:
					best_d = d
					best = c
			if not best.is_empty():
				best["butin_cible"] = int(chest.id)
				chest.equipage = best
			break


# ------------------------------------------------------------------
# Physique des coffres et boucle de jeu
# ------------------------------------------------------------------

func ground_height(p: Vector2, feet_y: float) -> float:
	# Source unique main.gd, fond marin compris.
	var best: float = m.ground_height_world(p)
	for team in 2:
		var bp: Vector2 = m.bases[team]
		if p.distance_to(bp) < 12.5:
			best = maxf(best, 5.95)
		var dir_c := 1.0 if team == 0 else -1.0
		var u := dir_c * (p.x - bp.x)
		var v := p.y - bp.y
		if u > 13.0 and u < 45.5 and absf(v - 15.0) < 3.8:
			best = maxf(best, 1.95)
	return maxf(best, m.support_height(p, feet_y))


func _sync_node(chest: Dictionary) -> void:
	var node := chest.node as Node3D
	match String(chest.state):
		"porte_joueur", "livre", "perdu":
			node.visible = false
			if fps and chest.state == "porte_joueur":
				chest.pos = fps.player_world_pos()
		"pont", "porte_navire":
			var ship: Dictionary = m.ships[int(chest.aboard)]
			chest.pos = (ship.node as Node3D).to_global(chest.local)
			node.visible = true
			node.position = chest.pos
			node.basis = (ship.node as Node3D).global_transform.basis \
				* Basis(Vector3.UP, float(chest.yaw))
		"porte_equipage":
			node.visible = true
			node.position = chest.pos
			node.basis = Basis(Vector3.UP, float(chest.yaw))
		_:
			node.visible = true
			node.position = chest.pos
			var tilt_x := 0.0
			var tilt_z := 0.0
			if chest.state in ["flotte", "coule"]:
				tilt_x = sin(visual_t * 1.3 + float(chest.phase)) * 0.08
				tilt_z = cos(visual_t * 1.1 + float(chest.phase)) * 0.08
				if chest.state == "coule":
					tilt_x += clampf(-float(chest.pos.y) * 0.05, 0.0, 0.35)
			node.basis = Basis(Vector3.UP, float(chest.yaw)) \
				* Basis(Vector3.RIGHT, tilt_x) \
				* Basis(Vector3.BACK, tilt_z)


func _update_chest(chest: Dictionary, dt: float) -> void:
	match String(chest.state):
		"tombe":
			chest.vel.y = float(chest.vel.y) - 18.0 * dt
			chest.pos = chest.pos + chest.vel * dt
			var p2 := Vector2(chest.pos.x, chest.pos.z)
			var ground := ground_height(p2, float(chest.pos.y))
			var water: float = m.wave_height(p2, m.time)
			if float(chest.pos.y) <= ground and ground > water - 0.15:
				chest.pos.y = ground
				chest.state = "sol"
				chest.shore = 34.0
				m._play("hit", chest.pos + Vector3(0, 0.5, 0), -11.0)
				m._burst(chest.pos + Vector3(0, 0.3, 0),
					Color(0.62, 0.55, 0.44), 8, 3.5)
			elif float(chest.pos.y) <= water - 0.05 and ground < water - 0.4:
				chest.state = "flotte"
				chest.float_t = FLOAT_TIME
				chest.pos.y = water - 0.18
				m._play("splash", chest.pos + Vector3(0, 0.4, 0), -8.0)
				m._burst(chest.pos + Vector3(0, 0.5, 0),
					Color(0.82, 0.94, 0.98), 14, 5.0)
				m._show_msg("Le coffre flotte. Il coulera bientôt, récupère-le !")
		"flotte":
			chest.float_t = float(chest.float_t) - dt
			var drift: Vector2 = m.wind_vector() * 0.35
			chest.pos.x = float(chest.pos.x) + drift.x * dt
			chest.pos.z = float(chest.pos.z) + drift.y * dt
			var p2 := Vector2(chest.pos.x, chest.pos.z)
			var ground := ground_height(p2, float(chest.pos.y) + 1.0)
			var water: float = m.wave_height(p2, m.time)
			if ground > water + 0.1:
				chest.pos.y = ground
				chest.state = "sol"
			elif float(chest.float_t) <= 0.0:
				chest.state = "coule"
				m._show_msg("Le coffre coule lentement. Encore récupérable !")
			else:
				chest.pos.y = water - 0.18 \
					+ sin(visual_t * 1.6 + float(chest.phase)) * 0.05
		"coule":
			chest.pos.y = float(chest.pos.y) - 0.38 * dt
			var bed := ground_height(
				Vector2(chest.pos.x, chest.pos.z), float(chest.pos.y))
			if bed > SINK_DEPTH and float(chest.pos.y) <= bed + 0.15:
				# Repose sur le sable du tablier : recuperable en
				# plongee, au lieu de disparaitre a -7 m.
				chest.pos.y = bed
				chest.state = "sol"
			elif float(chest.pos.y) < SINK_DEPTH:
				chest.state = "perdu"
				_schedule_respawn()
				m._show_msg("Le coffre a disparu dans les profondeurs.")
		"pont":
			var ship: Dictionary = m.ships[int(chest.aboard)]
			if float(ship.sinking) > 0.8:
				chest.state = "flotte"
				chest.float_t = FLOAT_TIME
				chest.aboard = -1
				chest.pos = (ship.node as Node3D).to_global(chest.local)
			elif ship.pos.distance_to(m.bases[int(ship.team)]) < 46.0:
				deliver(chest, int(ship.team),
					"joueur" if int(ship.team) == 0 else "bot")
		"porte_equipage":
			# Position suivie dans _update_crew via le porteur retrouve.
			for c in fps.crew:
				if int(c.get("butin_coffre", -1)) == int(chest.id):
					var cpos: Vector3 = fps.crew_world_pos(c)
					var node := c.node as Node3D
					var fwd := -node.global_transform.basis.z
					fwd.y = 0.0
					fwd = fwd.normalized() if fwd.length() > 0.01 \
						else Vector3.FORWARD
					chest.pos = cpos + fwd * 0.55 + Vector3(0, 0.72, 0)
					chest.yaw = node.rotation.y + PI
					break
	# Murmure du maudit : porte, il signale son porteur aux alentours.
	if chest.kind == "maudit" and chest.state in [
			"porte_joueur", "porte_equipage", "porte_navire", "sol"]:
		chest.noise_t = float(chest.noise_t) - dt
		if float(chest.noise_t) <= 0.0:
			chest.noise_t = rng.randf_range(5.5, 8.5)
			var near := true
			if chest.state == "sol" and fps and fps.active:
				near = fps.player_world_pos().distance_to(chest.pos) < 48.0
			if near:
				m._play("murmur", chest.pos + Vector3(0, 1.0, 0), -8.0)
	_sync_node(chest)


func update(dt: float) -> void:
	if not m:
		return
	carry_prompt_t = maxf(0.0, carry_prompt_t - dt)
	for i in range(respawn_queue.size() - 1, -1, -1):
		respawn_queue[i] = float(respawn_queue[i]) - dt
		if float(respawn_queue[i]) <= 0.0:
			respawn_queue.remove_at(i)
			_try_respawn()
	if active_count() < TARGET_ACTIVE and respawn_queue.is_empty():
		_schedule_respawn(30.0)
	_update_bot_ships(dt)
	_update_crew(dt)
	for chest in chests:
		_update_chest(chest, dt)
		_sync_registry(chest)
	_sync_totals()
	# Livraison joueur : a pied au mat du fort, ou a bord du navire
	# violet au mouillage pres du fort, comme la capture du drapeau.
	if player_carrying() and fps and fps.dead_t <= 0.0:
		var ppos: Vector3 = fps.player_world_pos()
		var p2 := Vector2(ppos.x, ppos.z)
		var mast := Vector2(m.bases[0].x + 10.0, m.bases[0].y)
		var at_fort: bool = p2.distance_to(mast) < 7.0 and fps.mode == "world"
		var ship_near: bool = m.ships[0].pos.distance_to(m.bases[0]) < 46.0 \
			and fps.mode == "deck" and fps.deck_ship == 0
		if at_fort or ship_near:
			deliver(player_chest(), 0, "joueur")


# ------------------------------------------------------------------
# Visuel : glint de loin, vue portee
# ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not m or m.game_state == "paused":
		return
	visual_t += delta
	update_visual()


func update_visual() -> void:
	if not m or not m.cam:
		return
	var cam_pos: Vector3 = m.cam.global_position
	for chest in chests:
		var glint := chest.glint as MeshInstance3D
		if not glint:
			continue
		var show: bool = chest.state in ["sol", "tombe", "flotte",
			"coule", "pont", "porte_navire", "porte_equipage"]
		glint.visible = show
		if not show:
			continue
		var dist := cam_pos.distance_to(chest.pos)
		# Taille angulaire quasi constante : visible de loin facon
		# Sea of Thieves, discret de pres. Eclat periodique.
		var s := clampf(dist * 0.028, 0.45, 5.5)
		if chest.state in ["pont", "porte_navire", "porte_equipage"]:
			s *= 0.45
		glint.scale = Vector3.ONE * s
		var pulse := pow(maxf(sin(visual_t * 1.7 + float(chest.phase)),
			0.0), 8.0)
		var alpha := 0.28 + pulse * 0.72
		if chest.state == "coule":
			alpha *= clampf(1.0 + float(chest.pos.y) / 6.0, 0.0, 1.0)
		var mat := (glint.mesh as QuadMesh).material as StandardMaterial3D
		mat.albedo_color.a = alpha
	# Vue portee : un seul coffre visible, balancement de marche.
	var carrying := player_carrying()
	for kind in view_nodes:
		var view := view_nodes[kind] as Node3D
		view.visible = carrying and player_chest().kind == kind \
			and m.game_state == "playing" and fps and fps.dead_t <= 0.0
		if view.visible:
			var bob: float = fps.bob_t
			view.position = Vector3(sin(bob * 0.5) * 0.012,
				-0.50 + absf(sin(bob)) * 0.014, -0.80)
			view.rotation.z = sin(bob * 0.5) * 0.02
