class_name AssetsStations
extends RefCounted
## Fabrique des stations du navire : barre, canon de bord, treuil de
## voiles, cabestan d'ancre, trappe de reparation, tonneau, caisse de
## munitions, caisse de bananes. Low-poly, palette
## docs/DIRECTION-ARTISTIQUE.md (bois chaud, laiton, fer sombre, creme).
##
## CONVENTION D'AXES DU NAVIRE (verifiee dans le code existant) :
## repere local du navire, proue vers -Z, poupe vers +Z
## (fps.gd, commentaire des constantes ST_* ; main.gd, _hull_sections,
## sections de z = 8,2 a la poupe jusqu'a z = -10,3 a la proue).
## Y vers le haut. X transversal : babord -X, tribord +X
## (ST_SAIL = (-1,6 ; -1,9), treuil commente "babord" dans fps.gd ;
## ST_HELM = (0 ; 3,15) a la poupe, ST_ANCHOR = (0 ; -7,4) a la proue).
## Le barreur se tient cote poupe (+Z) et regarde vers la proue (-Z).
##
## Chaque fonction retourne un Node3D dont l'origine est au centre de
## l'empreinte au sol, y = 0 sur le pont. On pose la station par
## position uniquement, sans rotation, sauf canon (voir plus bas).
##
## PIEGE D'ORIENTATION (retour playtest 2026-12-19, manches de barre
## dans tous les sens) : TorusMesh de Godot est dans le plan XZ, axe Y.
## Pour un anneau dans un autre plan, tourner le mesh, jamais les
## rayons seuls. Ici chaque rotor est un Node3D dedie dont l'axe local
## de rotation est l'axe mecanique reel, et toutes ses pieces sont
## construites dans le plan perpendiculaire a cet axe :
## - barre : anneau dans le plan XY (vertical transversal), moyeu sur
##   l'axe Z (longitudinal), manches radiaux coplanaires a z = 0 dans
##   le repere du rotor. Animer wheel_rotor.rotation.z uniquement ;
##   positif = haut de la roue vers babord (-X), donc virage babord
##   vu du barreur. Le pied (pedestal) est un frere non tournant.
## - canon : bouche vers +X en repere canonique. make_cannon(side)
##   pose root.rotation.y = 0 si side > 0 (tribord), PI si side < 0
##   (babord) : ne pas ecraser la rotation du root, passer par un
##   parent si besoin. Elevation : barrel_pivot.rotation.z, positif
##   = bouche qui monte, dans les deux bords.
## - treuil : tambour sur l'axe X (transversal), manivelles dans des
##   plans YZ a x constant. Animer winch_rotor.rotation.x ; positif =
##   haut du tambour vers la poupe (+Z).
## - cabestan : tambour vertical axe Y, barres radiales horizontales
##   dans le plan XZ a y constant. Animer capstan_rotor.rotation.y ;
##   positif = sens antihoraire vu de dessus.
## - trappe : hatch_lid pivote sur sa charniere cote proue (-Z) ;
##   rotation.x negative = couvercle qui s'ouvre vers le haut.
##
## Dimensions approximatives (m, largeur x hauteur x profondeur) :
## barre 1,72 x 1,94 x 0,95 (moyeu a 1,08) ; canon 1,95 x 1,10 x 1,05 ;
## treuil 1,85 x 1,05 x 0,80 ; cabestan barres diametre 2,25, h 1,15 ;
## trappe 1,25 x 0,20 x 1,25 ; tonneau diametre 0,80, h 0,99 ;
## caisses 0,95 x 1,10 x 0,95 et 0,95 x 1,05 x 0,95.
## Proportions esprit Sea of Thieves : pieces epaisses, lisibles en
## silhouette, un manche de barre en laiton (manche roi, en haut au
## repos) comme repere de centre.

const WOOD := Color(0.42, 0.29, 0.16)
const WOOD_LIGHT := Color(0.62, 0.45, 0.26)
const WOOD_DARK := Color(0.28, 0.18, 0.10)
const IRON := Color(0.16, 0.15, 0.17)
const IRON_DARK := Color(0.07, 0.07, 0.09)
const BRASS := Color(0.72, 0.55, 0.20)
const ROPE := Color(0.55, 0.45, 0.30)
const CREAM := Color(0.92, 0.86, 0.72)
const BANANA := Color(0.88, 0.68, 0.16)
const LEAF := Color(0.20, 0.45, 0.24)

static var _mats := {}

static func _mat(col: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := str(col) + "|" + str(rough) + "|" + str(metal)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]

static func _brass_mat() -> StandardMaterial3D:
	return _mat(BRASS, 0.35, 0.55)

static func _node(parent: Node3D, node_name: String,
		pos := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n

static func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color,
		rot := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(col)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float,
		pos: Vector3, col: Color, rot := Vector3.ZERO, seg := 10,
		node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.material = _mat(col)
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Cylindre entre deux points, rayon r_a en a, r_b en b. L'axe du
## cylindre suit exactement a > b, donc aucune piece radiale ne peut
## sortir du plan defini par ses deux extremites.
static func _beam(parent: Node3D, a: Vector3, b: Vector3, r_a: float,
		r_b: float, col: Color, seg := 8, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = r_b
	cm.bottom_radius = r_a
	cm.height = a.distance_to(b)
	cm.radial_segments = seg
	cm.material = _mat(col)
	mi.mesh = cm
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	parent.add_child(mi)
	return mi

static func _sphere(parent: Node3D, r: float, pos: Vector3, col: Color,
		scale := Vector3.ONE, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	sm.material = _mat(col)
	mi.mesh = sm
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi

## Anneau. Rappel : TorusMesh natif dans le plan XZ (axe Y). rot sert
## a placer l'anneau dans son plan mecanique : rotation.x = PI/2 donne
## le plan XY (axe Z), rotation.z = PI/2 donne le plan YZ (axe X).
static func _torus(parent: Node3D, r_inner: float, r_outer: float,
		pos: Vector3, col: Color, rot := Vector3.ZERO,
		node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	var tm := TorusMesh.new()
	tm.inner_radius = r_inner
	tm.outer_radius = r_outer
	tm.rings = 20
	tm.ring_segments = 8
	tm.material = _mat(col)
	mi.mesh = tm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# --- Barre ------------------------------------------------------------

static func make_helm() -> Node3D:
	var root := Node3D.new()
	root.name = "helm"
	# Pied non tournant, cote proue (-Z) : le barreur est en +Z, la
	# roue entre lui et le pied, axe du moyeu longitudinal (Z).
	var ped := _node(root, "pedestal")
	_box(ped, Vector3(0.82, 0.12, 1.00), Vector3(0, 0.06, -0.20), WOOD_DARK)
	for sx in [-1.0, 1.0]:
		_box(ped, Vector3(0.16, 0.16, 1.05), Vector3(sx * 0.30, 0.16, -0.18),
			WOOD)
		_box(ped, Vector3(0.13, 0.92, 0.30), Vector3(sx * 0.21, 0.58, -0.34),
			WOOD, Vector3(0.12, 0, 0))
	_box(ped, Vector3(0.55, 0.14, 0.16), Vector3(0, 0.42, -0.36), WOOD_DARK)
	_box(ped, Vector3(0.42, 0.34, 0.34), Vector3(0, 1.08, -0.32), WOOD_DARK)
	_box(ped, Vector3(0.30, 0.20, 0.04), Vector3(0, 0.78, -0.16), BRASS)
	# Axe fixe du moyeu, le long de Z, traverse la roue.
	_beam(ped, Vector3(0, 1.08, -0.42), Vector3(0, 1.08, 0.18),
		0.045, 0.045, IRON, 8, "axle")
	_torus(ped, 0.055, 0.095, Vector3(0, 1.08, -0.13), BRASS,
		Vector3(PI / 2.0, 0, 0), "bearing_collar")
	# Partie tournante : tout est dans le plan XY a z = 0 local.
	var rotor := _node(root, "wheel_rotor", Vector3(0, 1.08, 0))
	_torus(rotor, 0.52, 0.62, Vector3.ZERO, WOOD,
		Vector3(PI / 2.0, 0, 0), "rim")
	_cyl(rotor, 0.115, 0.115, 0.24, Vector3.ZERO, WOOD_DARK,
		Vector3(PI / 2.0, 0, 0), 10, "hub")
	for sz in [-1.0, 1.0]:
		var cap := _cyl(rotor, 0.075, 0.075, 0.05, Vector3(0, 0, sz * 0.13),
			BRASS, Vector3(PI / 2.0, 0, 0), 10)
		cap.material_override = _brass_mat()
	for i in 8:
		var a := float(i) * PI / 4.0
		var dir := Vector3(cos(a), sin(a), 0)
		# Rayon puis poignee depassant l'anneau, extremites a z = 0.
		_beam(rotor, dir * 0.05, dir * 0.72, 0.036, 0.030, WOOD, 6,
			"spoke_%d" % i)
		var grip_col := BRASS if i == 2 else WOOD_LIGHT
		_beam(rotor, dir * 0.68, dir * 0.84, 0.047, 0.043, grip_col, 8,
			"handle_%d" % i)
		_sphere(rotor, 0.052, dir * 0.86, grip_col, Vector3.ONE,
			"handle_tip_%d" % i)
		_torus(rotor, 0.030, 0.052, dir * 0.57, BRASS,
			Vector3(PI / 2.0, 0, 0))
	return root

# --- Canon de bord ----------------------------------------------------

static func make_cannon(side := 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "cannon"
	# Canonique bouche +X ; babord obtenu par rotation du root, la
	# geometrie n'est jamais miroitee (pas de scale negatif).
	root.rotation.y = 0.0 if side >= 0.0 else PI
	var carriage := _node(root, "carriage")
	for sz in [-1.0, 1.0]:
		_box(carriage, Vector3(1.30, 0.40, 0.14), Vector3(-0.05, 0.56, sz * 0.30),
			WOOD)
		_box(carriage, Vector3(0.88, 0.24, 0.14), Vector3(0.04, 0.86, sz * 0.30),
			WOOD)
		_box(carriage, Vector3(0.34, 0.18, 0.14), Vector3(-0.52, 0.82, sz * 0.30),
			WOOD_DARK)
	_box(carriage, Vector3(0.20, 0.34, 0.48), Vector3(0.48, 0.55, 0), WOOD_DARK)
	_box(carriage, Vector3(0.20, 0.34, 0.48), Vector3(-0.58, 0.55, 0), WOOD_DARK)
	# Coin d'elevation sous la culasse.
	_box(carriage, Vector3(0.42, 0.16, 0.30), Vector3(-0.55, 0.70, 0),
		WOOD_LIGHT, Vector3(0, 0, 0.28))
	# Roues d'affut : l'affut roule selon X (recul), donc disques dans
	# le plan XY, essieux selon Z. Quatre roues, moyeu et jante.
	for fx in [-0.45, 0.45]:
		_beam(carriage, Vector3(fx, 0.24, -0.48), Vector3(fx, 0.24, 0.48),
			0.05, 0.05, WOOD_DARK, 8)
		for sz in [-1.0, 1.0]:
			var c := Vector3(fx, 0.24, sz * 0.42)
			_cyl(carriage, 0.24, 0.24, 0.10, c, WOOD_DARK,
				Vector3(PI / 2.0, 0, 0), 12)
			_torus(carriage, 0.185, 0.25, c, WOOD, Vector3(PI / 2.0, 0, 0))
			_cyl(carriage, 0.075, 0.075, 0.16, c, IRON,
				Vector3(PI / 2.0, 0, 0), 8)
			for k in 3:
				var a := float(k) * PI / 3.0
				var d := Vector3(cos(a), sin(a), 0)
				_beam(carriage, c - d * 0.19 + Vector3(0, 0, sz * 0.055),
					c + d * 0.19 + Vector3(0, 0, sz * 0.055),
					0.028, 0.028, WOOD_LIGHT, 6)
	# Fut pivotant sur ses tourillons (axe Z) : elevation propre.
	var pivot := _node(root, "barrel_pivot", Vector3(0, 0.92, 0))
	_beam(pivot, Vector3(0, 0, -0.40), Vector3(0, 0, 0.40),
		0.075, 0.075, IRON, 8, "trunnion")
	_sphere(pivot, 0.165, Vector3(-0.80, 0, 0), IRON, Vector3.ONE, "cascabel")
	_beam(pivot, Vector3(-0.74, 0, 0), Vector3(-0.34, 0, 0),
		0.20, 0.185, IRON, 12)
	_torus(pivot, 0.165, 0.22, Vector3(-0.34, 0, 0), IRON,
		Vector3(0, 0, PI / 2.0))
	_beam(pivot, Vector3(-0.34, 0, 0), Vector3(0.72, 0, 0),
		0.185, 0.145, IRON, 12)
	_torus(pivot, 0.13, 0.185, Vector3(0.72, 0, 0), IRON,
		Vector3(0, 0, PI / 2.0))
	_beam(pivot, Vector3(0.72, 0, 0), Vector3(1.04, 0, 0),
		0.145, 0.18, IRON, 12)
	_beam(pivot, Vector3(1.04, 0, 0), Vector3(1.12, 0, 0),
		0.19, 0.19, IRON, 12)
	_cyl(pivot, 0.095, 0.095, 0.03, Vector3(1.125, 0, 0), IRON_DARK,
		Vector3(0, 0, PI / 2.0), 12, "bore")
	_cyl(pivot, 0.035, 0.045, 0.09, Vector3(-0.60, 0.20, 0), BRASS,
		Vector3.ZERO, 8, "touch_hole")
	return root

# --- Treuil de voiles -------------------------------------------------

static func make_sail_winch() -> Node3D:
	var root := Node3D.new()
	root.name = "sail_winch"
	var frame := _node(root, "frame")
	_box(frame, Vector3(1.30, 0.12, 0.82), Vector3(0, 0.06, 0), WOOD_DARK)
	for sx in [-1.0, 1.0]:
		_box(frame, Vector3(0.15, 0.80, 0.64), Vector3(sx * 0.50, 0.46, 0), WOOD)
		_box(frame, Vector3(0.19, 0.16, 0.72), Vector3(sx * 0.50, 0.14, 0),
			WOOD_DARK)
		var collar := _torus(frame, 0.06, 0.11, Vector3(sx * 0.59, 0.74, 0),
			BRASS, Vector3(0, 0, PI / 2.0))
		collar.material_override = _brass_mat()
	_box(frame, Vector3(0.90, 0.14, 0.14), Vector3(0, 0.20, 0.30), WOOD_DARK)
	_box(frame, Vector3(0.90, 0.14, 0.14), Vector3(0, 0.20, -0.30), WOOD_DARK)
	# Rotor : tambour axe X, manivelles dans des plans YZ a x constant.
	var rotor := _node(root, "winch_rotor", Vector3(0, 0.74, 0))
	_beam(rotor, Vector3(-0.72, 0, 0), Vector3(0.72, 0, 0),
		0.05, 0.05, IRON, 8, "shaft")
	_beam(rotor, Vector3(-0.39, 0, 0), Vector3(0.39, 0, 0),
		0.20, 0.20, WOOD, 12, "drum")
	for sx in [-1.0, 1.0]:
		_cyl(rotor, 0.31, 0.31, 0.08, Vector3(sx * 0.42, 0, 0), WOOD_DARK,
			Vector3(0, 0, PI / 2.0), 14,
			"flange_r" if sx > 0.0 else "flange_l")
		_torus(rotor, 0.27, 0.325, Vector3(sx * 0.42, 0, 0), BRASS,
			Vector3(0, 0, PI / 2.0))
	for i in 5:
		_torus(rotor, 0.185, 0.23, Vector3(-0.24 + float(i) * 0.12, 0, 0),
			ROPE, Vector3(0, 0, PI / 2.0))
	# Manivelles : bras radial dans le plan YZ, poignee parallele a X.
	var arm_dir := Vector3(0, 0.82, 0.57).normalized()
	for sx in [-1.0, 1.0]:
		var base := Vector3(sx * 0.68, 0, 0)
		var elbow := base + arm_dir * 0.38
		var side_tag := "r" if sx > 0.0 else "l"
		_beam(rotor, base, elbow, 0.038, 0.034, IRON, 8,
			"crank_arm_" + side_tag)
		_beam(rotor, elbow, elbow + Vector3(sx * 0.30, 0, 0),
			0.045, 0.042, WOOD_LIGHT, 8, "crank_handle_" + side_tag)
		_sphere(rotor, 0.055, elbow + Vector3(sx * 0.32, 0, 0), WOOD_LIGHT)
	return root

# --- Cabestan d'ancre -------------------------------------------------

static func make_anchor_capstan() -> Node3D:
	var root := Node3D.new()
	root.name = "anchor_capstan"
	var base := _node(root, "base")
	_cyl(base, 0.64, 0.70, 0.14, Vector3(0, 0.07, 0), WOOD_DARK,
		Vector3.ZERO, 14)
	_torus(base, 0.58, 0.66, Vector3(0, 0.15, 0), IRON)
	# Chaine vers l'etrave (-Z), fixe, hors rotor.
	_beam(base, Vector3(0, 0.40, -0.42), Vector3(0, 0.16, -1.08),
		0.045, 0.045, IRON, 6, "chain")
	for i in 3:
		var t := float(i) / 2.0
		_torus(base, 0.045, 0.085,
			Vector3(0, lerpf(0.36, 0.20, t), lerpf(-0.55, -0.95, t)), IRON,
			Vector3(PI / 2.0, 0, 0) if i % 2 == 0 else Vector3(0, 0, PI / 2.0))
	# Rotor vertical : barres horizontales dans le plan XZ a y constant.
	var rotor := _node(root, "capstan_rotor")
	_cyl(rotor, 0.34, 0.47, 0.84, Vector3(0, 0.56, 0), WOOD,
		Vector3.ZERO, 12, "drum")
	for i in 8:
		var a := float(i) * TAU / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		_box(rotor, Vector3(0.09, 0.78, 0.09), d * 0.425 + Vector3(0, 0.56, 0),
			WOOD_DARK, Vector3(0, -a, 0))
	_torus(rotor, 0.40, 0.49, Vector3(0, 0.34, 0), IRON)
	_torus(rotor, 0.37, 0.46, Vector3(0, 0.48, 0), IRON)
	_cyl(rotor, 0.52, 0.44, 0.16, Vector3(0, 1.04, 0), WOOD_DARK,
		Vector3.ZERO, 12, "cap")
	var dome := _sphere(rotor, 0.20, Vector3(0, 1.12, 0), BRASS,
		Vector3(1, 0.55, 1), "dome")
	dome.material_override = _brass_mat()
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.26
		var d := Vector3(cos(a), 0, sin(a))
		_beam(rotor, d * 0.30 + Vector3(0, 0.88, 0),
			d * 1.10 + Vector3(0, 0.88, 0), 0.045, 0.034, WOOD_LIGHT, 8,
			"bar_%d" % i)
		_sphere(rotor, 0.056, d * 1.12 + Vector3(0, 0.88, 0), WOOD_LIGHT,
			Vector3.ONE, "bar_tip_%d" % i)
		_beam(rotor, d * 0.36 + Vector3(0, 0.88, 0),
			d * 0.48 + Vector3(0, 0.88, 0), 0.065, 0.065, IRON, 8)
	return root

# --- Trappe de reparation ---------------------------------------------

static func make_repair_hatch() -> Node3D:
	var root := Node3D.new()
	root.name = "repair_hatch"
	_box(root, Vector3(1.02, 0.05, 1.02), Vector3(0, 0.025, 0), IRON_DARK)
	for sz in [-1.0, 1.0]:
		_box(root, Vector3(1.28, 0.14, 0.16), Vector3(0, 0.07, sz * 0.56),
			WOOD_DARK)
		_box(root, Vector3(0.16, 0.14, 0.96), Vector3(sz * 0.56, 0.07, 0),
			WOOD_DARK)
	# Couvercle pivote sur la charniere cote proue (-Z).
	var lid := _node(root, "hatch_lid", Vector3(0, 0.14, -0.52))
	for i in 4:
		_box(lid, Vector3(0.26, 0.07, 1.04),
			Vector3(-0.405 + float(i) * 0.27, 0.035, 0.52),
			WOOD if i % 2 == 0 else WOOD_LIGHT)
	for fz in [0.16, 0.88]:
		_box(lid, Vector3(1.06, 0.05, 0.16), Vector3(0, 0.095, fz), WOOD_DARK)
		for nx in [-0.42, 0.0, 0.42]:
			_cyl(lid, 0.028, 0.028, 0.03, Vector3(nx, 0.13, fz), BRASS,
				Vector3.ZERO, 8)
	for sx in [-1.0, 1.0]:
		_beam(lid, Vector3(sx * 0.36 - 0.11, 0, 0), Vector3(sx * 0.36 + 0.11, 0, 0),
			0.04, 0.04, IRON, 8, "hinge_r" if sx > 0.0 else "hinge_l")
	_box(lid, Vector3(0.20, 0.03, 0.20), Vector3(0, 0.09, 0.92), IRON)
	_torus(lid, 0.07, 0.105, Vector3(0, 0.13, 0.92), IRON,
		Vector3(0.5, 0, 0), "ring_handle")
	# Planches de rechange et marteau, poses a cote.
	_box(root, Vector3(1.00, 0.07, 0.30), Vector3(1.10, 0.035, 0.30),
		WOOD_LIGHT, Vector3(0, -0.16, 0))
	_box(root, Vector3(1.00, 0.07, 0.30), Vector3(1.07, 0.11, 0.26),
		WOOD, Vector3(0, -0.05, 0))
	_beam(root, Vector3(-1.02, 0.05, 0.78), Vector3(-0.74, 0.05, 0.56),
		0.032, 0.028, WOOD_LIGHT, 6, "hammer_handle")
	_box(root, Vector3(0.20, 0.10, 0.10), Vector3(-0.70, 0.06, 0.53), IRON,
		Vector3(0, 0.7, 0), "hammer_head")
	return root

# --- Tonneau ----------------------------------------------------------

static func make_barrel() -> Node3D:
	var root := Node3D.new()
	root.name = "supply_barrel"
	_cyl(root, 0.375, 0.30, 0.48, Vector3(0, 0.24, 0), WOOD, Vector3.ZERO, 12)
	_cyl(root, 0.30, 0.375, 0.48, Vector3(0, 0.72, 0), WOOD, Vector3.ZERO, 12)
	for i in 8:
		var a := float(i) * TAU / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		_box(root, Vector3(0.05, 0.64, 0.05), d * 0.365 + Vector3(0, 0.48, 0),
			WOOD_DARK, Vector3(0, -a, 0))
	_torus(root, 0.325, 0.37, Vector3(0, 0.15, 0), IRON)
	_torus(root, 0.355, 0.40, Vector3(0, 0.48, 0), IRON)
	_torus(root, 0.325, 0.37, Vector3(0, 0.81, 0), IRON)
	_cyl(root, 0.30, 0.30, 0.06, Vector3(0, 0.97, 0), WOOD_LIGHT,
		Vector3.ZERO, 12, "lid")
	_box(root, Vector3(0.52, 0.05, 0.14), Vector3(0, 1.02, 0), WOOD_DARK)
	var plaque := _cyl(root, 0.095, 0.095, 0.03, Vector3(0, 0.62, 0.365),
		BRASS, Vector3(PI / 2.0, 0, 0), 12, "plaque")
	plaque.material_override = _brass_mat()
	return root

# --- Caisse de munitions ----------------------------------------------

static func make_ammo_crate() -> Node3D:
	var root := Node3D.new()
	root.name = "ammo_crate"
	_box(root, Vector3(0.92, 0.62, 0.92), Vector3(0, 0.31, 0), WOOD)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.13, 0.70, 0.13),
				Vector3(sx * 0.43, 0.35, sz * 0.43), WOOD_DARK)
	for fy in [0.12, 0.54]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.96, 0.13, 0.06), Vector3(0, fy, sz * 0.47),
				WOOD_DARK)
			_box(root, Vector3(0.06, 0.13, 0.96), Vector3(sz * 0.47, fy, 0),
				WOOD_DARK)
	# Rebords et boulets visibles dans la caisse ouverte.
	for sz in [-1.0, 1.0]:
		_box(root, Vector3(0.98, 0.10, 0.12), Vector3(0, 0.67, sz * 0.44),
			WOOD_LIGHT)
		_box(root, Vector3(0.12, 0.10, 0.98), Vector3(sz * 0.44, 0.67, 0),
			WOOD_LIGHT)
	_box(root, Vector3(0.80, 0.05, 0.80), Vector3(0, 0.62, 0), IRON_DARK)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_sphere(root, 0.165, Vector3(sx * 0.20, 0.74, sz * 0.20), IRON,
				Vector3.ONE, "cannonball_%s%s" % [
					"r" if sx > 0.0 else "l", "a" if sz > 0.0 else "f"])
	_sphere(root, 0.165, Vector3(0, 0.97, 0), IRON, Vector3.ONE, "cannonball_top")
	_box(root, Vector3(0.36, 0.18, 0.04), Vector3(0, 0.34, 0.49), BRASS)
	_sphere(root, 0.065, Vector3(0, 0.34, 0.52), IRON_DARK,
		Vector3(1, 1, 0.4))
	for sx in [-1.0, 1.0]:
		_torus(root, 0.09, 0.13, Vector3(sx * 0.50, 0.42, 0), ROPE,
			Vector3(0, 0, PI / 2.0), "rope_handle")
	return root

# --- Caisse de bananes ------------------------------------------------

static func make_banana_crate() -> Node3D:
	var root := Node3D.new()
	root.name = "banana_crate"
	_box(root, Vector3(0.84, 0.08, 0.84), Vector3(0, 0.04, 0), WOOD_DARK)
	_box(root, Vector3(0.78, 0.42, 0.78), Vector3(0, 0.30, 0), IRON_DARK)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.12, 0.62, 0.12),
				Vector3(sx * 0.43, 0.31, sz * 0.43), WOOD_DARK)
	for fy in [0.16, 0.36, 0.56]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.94, 0.13, 0.06), Vector3(0, fy, sz * 0.46), WOOD)
			_box(root, Vector3(0.06, 0.13, 0.94), Vector3(sz * 0.46, fy, 0), WOOD)
	# Regime : bananes en trois segments courbes, pointes vers l'exterieur.
	var center := Vector3(0, 0.52, 0)
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.35
		var out := Vector3(cos(a), 0, sin(a))
		var p0 := center + out * 0.05
		var p1 := center + out * 0.16 + Vector3(0, 0.32, 0)
		var p2 := center + out * 0.33 + Vector3(0, 0.52, 0)
		var p3 := center + out * 0.46 + Vector3(0, 0.60, 0)
		_beam(root, p0, p1, 0.056, 0.052, BANANA, 7, "banana_%d" % i)
		_beam(root, p1, p2, 0.052, 0.042, BANANA, 7)
		_beam(root, p2, p3, 0.042, 0.026, BANANA, 7)
		_sphere(root, 0.054, p1, BANANA)
		_sphere(root, 0.044, p2, BANANA)
		_sphere(root, 0.030, p3, WOOD_DARK)
	_beam(root, center - Vector3(0, 0.08, 0), center + Vector3(0, 0.16, 0),
		0.06, 0.045, LEAF, 7, "stem")
	for i in 3:
		var a := float(i) * TAU / 3.0 + 0.9
		_box(root, Vector3(0.34, 0.03, 0.13),
			center + Vector3(cos(a) * 0.22, 0.26, sin(a) * 0.22), LEAF,
			Vector3(0.35, -a, 0.15), "leaf_%d" % i)
	return root
