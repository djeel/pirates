class_name AssetsItems
extends RefCounted
## Fabrique de modeles 3D des items en main (viewmodels et poses monde).
##
## Orientation de reference unique, valable pour tous les items :
## - avant = -Z (bout du canon, pointe du sabre, objectif, nord boussole)
## - haut = +Y, droite = +X
## - l'origine est le pivot de prise en main, documente par fonction
##   (poignee pour les armes et outils, centre du cadran pour la boussole,
##   centre de la carte, axe de l'anse pour le seau, sommet de l'anse
##   pour la lanterne, base de la tige pour la banane, centre de la planche)
## Exceptions assumees, pour la lisibilite en main :
## - carte : face lisible tournee vers +Z (vers le porteur), haut = +Y
## - banane : courbe dans le plan XY, visible en silhouette depuis +Z
## - boussole : cadran a plat, face vers +Y, nord vers -Z
##
## Echelle : metres, calee sur les viewmodels actuels de fps.gd
## (ancre de main a 0,5 m de la camera). Proportions type Sea of Thieves :
## formes epaisses, silhouettes lisibles, low-poly a facettes assumees
## (cylindres 6 a 12 segments), palette de docs/DIRECTION-ARTISTIQUE.md :
## bois chaud, laiton, creme, cyan, encre marine, or en filet seulement.
## Aucun asset externe : primitives uniquement, materiaux partages via cache.
## Les stats d'origine (WeaponStats) ne sont pas concernees par ce fichier.
##
## Noeuds nommes animables par l'appelant :
## - boussole : "needle" (Node3D, rotation.y = cap)
## - lanterne : "flame" (Node3D, visible / scale pour allumer et vaciller)
## - seau : "handle" (Node3D, rotation.x = balancement de l'anse),
##          "water" (MeshInstance3D, visible = seau plein)
##
## Usage : var node := AssetsItems.make_pistol() puis add_child(node).
## Ou par nom, cles identiques a view_nodes de fps.gd plus "plank" :
## AssetsItems.make_item("pistol"), alias "eye_of_reach" et "banana" acceptes.

const ITEM_NAMES: Array[String] = [
	"pistol", "sniper", "saber", "spyglass", "compass",
	"lantern", "bucket", "map", "fruit", "plank",
]

# Palette DA (bois chaud, laiton, creme, cyan, encre marine, or en filet).
const WOOD := Color(0.55, 0.36, 0.20)
const WOOD_DARK := Color(0.34, 0.21, 0.12)
const WOOD_LIGHT := Color(0.74, 0.54, 0.33)
const LEATHER := Color(0.30, 0.18, 0.10)
const BRASS := Color(0.78, 0.58, 0.22)
const GOLD := Color(0.90, 0.72, 0.32)
const IRON := Color(0.23, 0.24, 0.27)
const STEEL := Color(0.70, 0.76, 0.82)
const STEEL_LIGHT := Color(0.93, 0.95, 0.97)
const CREAM := Color(0.94, 0.89, 0.76)
const PARCHMENT := Color(0.87, 0.78, 0.57)
const PARCHMENT_DARK := Color(0.72, 0.60, 0.40)
const INK := Color(0.25, 0.20, 0.14)
const NAVY := Color(0.10, 0.16, 0.32)
const RED := Color(0.82, 0.16, 0.13)
const CYAN := Color(0.25, 0.74, 0.82)
const WATER := Color(0.13, 0.55, 0.70)
const GREEN := Color(0.36, 0.56, 0.26)
const BANANA := Color(0.98, 0.80, 0.16)
const BANANA_DARK := Color(0.88, 0.68, 0.12)
const GLASS := Color(0.95, 0.80, 0.45, 0.28)
const FLAME_OUT := Color(1.00, 0.55, 0.12)
const FLAME_IN := Color(1.00, 0.85, 0.35)

static var _mat_cache := {}


static func make_item(item_name: String) -> Node3D:
	match item_name:
		"pistol":
			return make_pistol()
		"sniper", "eye_of_reach":
			return make_eye_of_reach()
		"saber":
			return make_saber()
		"spyglass":
			return make_spyglass()
		"compass":
			return make_compass()
		"lantern":
			return make_lantern()
		"bucket":
			return make_bucket()
		"map":
			return make_map()
		"fruit", "banana":
			return make_banana()
		"plank":
			return make_plank()
	push_warning("AssetsItems : item inconnu " + item_name)
	return Node3D.new()


# --- Helpers internes -------------------------------------------------------

static func _mat(col: Color, rough := 0.85, metallic := 0.0,
		emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f" % [col, rough, metallic, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	_mat_cache[key] = m
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color,
		rot := Vector3.ZERO, rough := 0.85, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(col, rough, metallic)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


# Cylindre axe Y par defaut ; rot.x = PI/2 l'aligne sur Z (avant -Z si
# r_top est cote bouche : apres rotation x +90 deg, +Y devient +Z, donc
# r_top regarde vers l'arriere et r_bottom vers l'avant).
static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float,
		pos: Vector3, col: Color, rot := Vector3.ZERO, seg := 10,
		rough := 0.85, metallic := 0.0, caps := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.cap_top = caps
	cm.cap_bottom = caps
	cm.radial_segments = seg
	cm.material = _mat(col, rough, metallic)
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _sph(parent: Node3D, r: float, pos: Vector3, col: Color,
		scl := Vector3.ONE, rough := 0.85, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = _mat(col, rough, metallic)
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


# Barre cylindrique entre deux points (anses, gardes, arcs).
static func _beam(parent: Node3D, a: Vector3, b: Vector3, r: float,
		col: Color, seg := 6, rough := 0.7, metallic := 0.3) -> MeshInstance3D:
	var dir := b - a
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = dir.length()
	cm.radial_segments = seg
	cm.material = _mat(col, rough, metallic)
	mi.mesh = cm
	var q := Quaternion(Vector3.UP, dir.normalized())
	mi.transform = Transform3D(Basis(q), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


# Arc dans le plan XY, angles en radians depuis +X, sens antihoraire vu de +Z.
static func _arc_xy(parent: Node3D, center: Vector3, radius: float,
		a0: float, a1: float, steps: int, r: float, col: Color,
		rough := 0.7, metallic := 0.3) -> void:
	var prev := center + Vector3(cos(a0), sin(a0), 0.0) * radius
	for i in range(1, steps + 1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		var p := center + Vector3(cos(a), sin(a), 0.0) * radius
		_beam(parent, prev, p, r, col, 6, rough, metallic)
		prev = p


# Arc dans le plan YZ (gardes de sabre et de detente), angles depuis +Y
# vers +Z. x fixe le plan lateral.
static func _arc_yz(parent: Node3D, center: Vector3, radius: float,
		a0: float, a1: float, steps: int, r: float, col: Color,
		rough := 0.7, metallic := 0.3) -> void:
	var prev := center + Vector3(0.0, cos(a0), sin(a0)) * radius
	for i in range(1, steps + 1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		var p := center + Vector3(0.0, cos(a), sin(a)) * radius
		_beam(parent, prev, p, r, col, 6, rough, metallic)
		prev = p


# --- Armes ------------------------------------------------------------------

## Pistolet a silex. Pivot : haut de la poignee (prise en main).
## Canon vers -Z, axe du canon a y = +0,035, bouche a z = -0,36,
## poignee descend en reculant vers +Z, pommeau vers y = -0,16.
static func make_pistol() -> Node3D:
	var root := Node3D.new()
	root.name = "pistol"
	# Poignee courbe en 3 segments bois, de plus en plus couchee.
	_box(root, Vector3(0.042, 0.072, 0.052), Vector3(0, -0.028, 0.010),
		WOOD_DARK, Vector3(-0.20, 0, 0))
	_box(root, Vector3(0.044, 0.072, 0.054), Vector3(0, -0.082, 0.030),
		WOOD, Vector3(-0.42, 0, 0))
	_box(root, Vector3(0.046, 0.068, 0.056), Vector3(0, -0.128, 0.062),
		WOOD_DARK, Vector3(-0.64, 0, 0))
	# Pommeau laiton, filet d'or.
	_sph(root, 0.034, Vector3(0, -0.165, 0.095), BRASS,
		Vector3(0.75, 0.65, 1.0), 0.45, 0.55)
	# Futs bois sous le canon, jusqu'a la bouche.
	_box(root, Vector3(0.040, 0.038, 0.300), Vector3(0, 0.008, -0.150), WOOD)
	_box(root, Vector3(0.034, 0.030, 0.070), Vector3(0, 0.012, -0.325),
		WOOD_DARK, Vector3(-0.10, 0, 0))
	# Canon octogonal, bouche evasee (r_bottom cote avant apres rot x 90).
	_cyl(root, 0.026, 0.023, 0.330, Vector3(0, 0.038, -0.165), IRON,
		Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.65)
	_cyl(root, 0.023, 0.036, 0.045, Vector3(0, 0.038, -0.350), IRON,
		Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.65)
	_cyl(root, 0.020, 0.020, 0.006, Vector3(0, 0.038, -0.374), NAVY,
		Vector3(PI / 2.0, 0, 0), 8, 0.9, 0.0)
	# Anneaux de canon et baguette dessous.
	for z in [-0.090, -0.240]:
		_cyl(root, 0.030, 0.030, 0.016, Vector3(0, 0.038, z), BRASS,
			Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.55)
	_cyl(root, 0.006, 0.006, 0.280, Vector3(0, -0.016, -0.170), WOOD_LIGHT,
		Vector3(PI / 2.0, 0, 0), 6)
	# Platine laiton cote droit (+X), chien et bassinet.
	_box(root, Vector3(0.010, 0.040, 0.110), Vector3(0.024, 0.018, -0.010),
		BRASS, Vector3.ZERO, 0.45, 0.55)
	_box(root, Vector3(0.012, 0.048, 0.018), Vector3(0.026, 0.058, 0.024),
		IRON, Vector3(0.50, 0, 0), 0.45, 0.65)
	_box(root, Vector3(0.014, 0.016, 0.026), Vector3(0.026, 0.080, 0.040),
		STEEL, Vector3(0.50, 0, 0), 0.4, 0.7)
	_box(root, Vector3(0.012, 0.038, 0.014), Vector3(0.026, 0.058, -0.028),
		STEEL, Vector3(-0.35, 0, 0), 0.4, 0.7)
	# Queue de detente et sous-garde en arc.
	_arc_yz(root, Vector3(0, -0.018, -0.005), 0.042, 2.55, 4.35, 5, 0.006,
		BRASS, 0.45, 0.55)
	_box(root, Vector3(0.008, 0.034, 0.010), Vector3(0, -0.032, 0.008),
		IRON, Vector3(0.3, 0, 0), 0.45, 0.65)
	# Guidon.
	_box(root, Vector3(0.008, 0.018, 0.010), Vector3(0, 0.068, -0.345), BRASS,
		Vector3.ZERO, 0.45, 0.55)
	return root


## Eye of Reach, long fusil a lunette. Pivot : poignee sous le boitier.
## Canon vers -Z, bouche a z = -0,95, crosse vers +Z jusqu'a z = +0,36,
## lunette au-dessus, axe a y = +0,115, objectif vers -Z.
static func make_eye_of_reach() -> Node3D:
	var root := Node3D.new()
	root.name = "sniper"
	# Crosse : boitier, poignee, busc et plaque de couche.
	_box(root, Vector3(0.048, 0.062, 0.300), Vector3(0, 0.010, 0.060), WOOD)
	_box(root, Vector3(0.044, 0.110, 0.060), Vector3(0, -0.055, 0.105),
		WOOD_DARK, Vector3(-0.35, 0, 0))
	_box(root, Vector3(0.046, 0.085, 0.210), Vector3(0, -0.012, 0.255),
		WOOD, Vector3(0.22, 0, 0))
	_box(root, Vector3(0.048, 0.130, 0.030), Vector3(0, -0.038, 0.352),
		WOOD_DARK, Vector3(0.22, 0, 0))
	_box(root, Vector3(0.050, 0.134, 0.010), Vector3(0, -0.040, 0.370),
		BRASS, Vector3(0.22, 0, 0), 0.45, 0.55)
	# Fut avant effile sous le canon.
	_box(root, Vector3(0.040, 0.042, 0.340), Vector3(0, 0.006, -0.260), WOOD)
	_box(root, Vector3(0.032, 0.032, 0.160), Vector3(0, 0.012, -0.500),
		WOOD_DARK, Vector3(-0.05, 0, 0))
	# Canon long octogonal et bouche.
	_cyl(root, 0.017, 0.015, 0.880, Vector3(0, 0.045, -0.500), IRON,
		Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.65)
	_cyl(root, 0.020, 0.020, 0.035, Vector3(0, 0.045, -0.925), IRON,
		Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.65)
	_cyl(root, 0.011, 0.011, 0.006, Vector3(0, 0.045, -0.945), NAVY,
		Vector3(PI / 2.0, 0, 0), 8, 0.9, 0.0)
	for z in [-0.180, -0.460]:
		_cyl(root, 0.021, 0.021, 0.018, Vector3(0, 0.045, z), BRASS,
			Vector3(PI / 2.0, 0, 0), 8, 0.45, 0.55)
	# Platine, chien, detente.
	_box(root, Vector3(0.010, 0.042, 0.120), Vector3(0.027, 0.020, 0.040),
		BRASS, Vector3.ZERO, 0.45, 0.55)
	_box(root, Vector3(0.012, 0.050, 0.018), Vector3(0.028, 0.062, 0.085),
		IRON, Vector3(0.55, 0, 0), 0.45, 0.65)
	_arc_yz(root, Vector3(0, -0.022, 0.045), 0.040, 2.55, 4.35, 5, 0.006,
		BRASS, 0.45, 0.55)
	# Lunette : tube epais, objectif evase devant, oculaire derriere.
	_cyl(root, 0.021, 0.021, 0.330, Vector3(0, 0.115, -0.150), LEATHER,
		Vector3(PI / 2.0, 0, 0), 10, 0.7, 0.1)
	_cyl(root, 0.021, 0.033, 0.070, Vector3(0, 0.115, -0.345), BRASS,
		Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	_cyl(root, 0.028, 0.028, 0.008, Vector3(0, 0.115, -0.382), CYAN,
		Vector3(PI / 2.0, 0, 0), 10, 0.25, 0.0)
	_cyl(root, 0.026, 0.018, 0.060, Vector3(0, 0.115, 0.045), BRASS,
		Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	_cyl(root, 0.014, 0.014, 0.006, Vector3(0, 0.115, 0.078), NAVY,
		Vector3(PI / 2.0, 0, 0), 10, 0.25, 0.0)
	for z in [-0.260, -0.040]:
		_cyl(root, 0.025, 0.025, 0.020, Vector3(0, 0.115, z), BRASS,
			Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
		_box(root, Vector3(0.016, 0.055, 0.020), Vector3(0, 0.075, z), IRON,
			Vector3.ZERO, 0.45, 0.65)
	return root


## Sabre d'abordage. Pivot : garde, a l'avant de la poignee.
## Lame courbe vers -Z, pointe a z = -0,82 environ, tranchant en bas (-Y),
## poignee vers +Z, garde en D laiton sous la poignee.
static func make_saber() -> Node3D:
	var root := Node3D.new()
	root.name = "saber"
	# Poignee cuir avec anneaux, pommeau laiton.
	_cyl(root, 0.021, 0.021, 0.150, Vector3(0, 0, 0.085), LEATHER,
		Vector3(PI / 2.0, 0, 0), 8, 0.9, 0.0)
	for z in [0.035, 0.085, 0.135]:
		_cyl(root, 0.024, 0.024, 0.012, Vector3(0, 0, z), WOOD_DARK,
			Vector3(PI / 2.0, 0, 0), 8)
	_sph(root, 0.030, Vector3(0, 0, 0.172), BRASS,
		Vector3(0.85, 0.85, 1.0), 0.45, 0.55)
	# Garde : coquille plate et arc en D jusqu'au pommeau.
	_cyl(root, 0.052, 0.052, 0.014, Vector3(0, 0, 0.004), BRASS,
		Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	_arc_yz(root, Vector3(0, 0, 0.088), 0.088, 4.71, 1.57, 7, 0.009,
		BRASS, 0.45, 0.55)
	# Lame courbe en 5 segments, dos en haut, fil clair en bas.
	var pos := Vector3(0, 0.004, -0.010)
	var ang := 0.0
	var widths := [0.058, 0.056, 0.052, 0.046, 0.038]
	for i in 5:
		var seg_len := 0.155
		var dir := Vector3(0, sin(ang), -cos(ang))
		var center := pos + dir * (seg_len * 0.5)
		_box(root, Vector3(0.011, widths[i], seg_len + 0.030), center, STEEL,
			Vector3(ang, 0, 0), 0.35, 0.7)
		var edge_off := Vector3(0, -widths[i] * 0.5 + 0.006, 0).rotated(
			Vector3.RIGHT, ang)
		_box(root, Vector3(0.012, 0.012, seg_len + 0.030), center + edge_off,
			STEEL_LIGHT, Vector3(ang, 0, 0), 0.3, 0.7)
		pos += dir * seg_len
		ang += 0.045
	# Pointe effilee dans le prolongement du dernier segment.
	var tip_dir := Vector3(0, sin(ang), -cos(ang))
	var tip := _cyl(root, 0.001, 0.020, 0.090, pos + tip_dir * 0.040, STEEL,
		Vector3(ang - PI / 2.0, 0, 0), 6, 0.35, 0.7)
	tip.scale = Vector3(0.32, 1.0, 1.0)
	return root


# --- Outils -----------------------------------------------------------------

## Longue-vue telescopique. Pivot : centre de la section de prise.
## Axe sur Z, objectif large vers -Z (z = -0,24), oculaire vers +Z (z = +0,20).
static func make_spyglass() -> Node3D:
	var root := Node3D.new()
	root.name = "spyglass"
	# Trois sections emboitees, diametre decroissant vers l'oeil.
	_cyl(root, 0.034, 0.037, 0.170, Vector3(0, 0, -0.115), LEATHER,
		Vector3(PI / 2.0, 0, 0), 10, 0.8, 0.0)
	_cyl(root, 0.028, 0.030, 0.130, Vector3(0, 0, 0.030), WOOD,
		Vector3(PI / 2.0, 0, 0), 10)
	_cyl(root, 0.021, 0.023, 0.110, Vector3(0, 0, 0.140), LEATHER,
		Vector3(PI / 2.0, 0, 0), 10, 0.8, 0.0)
	# Cerclages laiton aux jonctions.
	for spec in [[0.040, -0.195], [0.034, -0.028], [0.027, 0.092]]:
		_cyl(root, spec[0], spec[0], 0.022, Vector3(0, 0, spec[1]), BRASS,
			Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	# Objectif : cloche laiton et lentille cyan.
	_cyl(root, 0.037, 0.045, 0.045, Vector3(0, 0, -0.218), BRASS,
		Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	_cyl(root, 0.038, 0.038, 0.008, Vector3(0, 0, -0.242), CYAN,
		Vector3(PI / 2.0, 0, 0), 10, 0.25, 0.0)
	# Oculaire.
	_cyl(root, 0.016, 0.021, 0.035, Vector3(0, 0, 0.208), BRASS,
		Vector3(PI / 2.0, 0, 0), 10, 0.45, 0.55)
	_cyl(root, 0.012, 0.012, 0.006, Vector3(0, 0, 0.228), NAVY,
		Vector3(PI / 2.0, 0, 0), 10, 0.25, 0.0)
	return root


## Boussole. Pivot : centre du cadran. Cadran a plat, face vers +Y,
## nord vers -Z. Noeud animable "needle" (rotation.y = cap, 0 = nord -Z).
## Couvercle ouvert bascule vers l'avant (-Z), face interne vers +Z.
static func make_compass() -> Node3D:
	var root := Node3D.new()
	root.name = "compass"
	# Boitier laiton et fond.
	_cyl(root, 0.066, 0.060, 0.024, Vector3(0, -0.006, 0), BRASS,
		Vector3.ZERO, 12, 0.45, 0.55)
	_cyl(root, 0.070, 0.070, 0.010, Vector3(0, 0.008, 0), BRASS,
		Vector3.ZERO, 12, 0.45, 0.55)
	# Cadran creme et graduations, cardinales plus longues.
	_cyl(root, 0.058, 0.058, 0.006, Vector3(0, 0.012, 0), CREAM,
		Vector3.ZERO, 12, 0.9, 0.0)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var cardinal := i % 2 == 0
		var tick_len := 0.016 if cardinal else 0.010
		_box(root, Vector3(0.005, 0.004, tick_len),
			Vector3(sin(a) * 0.049, 0.016, -cos(a) * 0.049),
			INK, Vector3(0, a, 0), 0.9, 0.0)
	# Fleur de nord rouge au bord -Z.
	var north := _cyl(root, 0.001, 0.009, 0.020, Vector3(0, 0.017, -0.040),
		RED, Vector3(-PI / 2.0, 0, 0), 4, 0.8, 0.0)
	north.scale = Vector3(1.0, 1.0, 0.35)
	# Aiguille animable : moitie nord rouge vers -Z, moitie sud encre.
	var needle := Node3D.new()
	needle.name = "needle"
	needle.position = Vector3(0, 0.019, 0)
	root.add_child(needle)
	var n_half := _cyl(needle, 0.001, 0.008, 0.048, Vector3(0, 0, -0.024),
		RED, Vector3(-PI / 2.0, 0, 0), 4, 0.7, 0.0)
	n_half.scale = Vector3(1.0, 1.0, 0.40)
	var s_half := _cyl(needle, 0.008, 0.001, 0.048, Vector3(0, 0, 0.024),
		NAVY, Vector3(-PI / 2.0, 0, 0), 4, 0.7, 0.0)
	s_half.scale = Vector3(1.0, 1.0, 0.40)
	_sph(needle, 0.008, Vector3(0, 0.002, 0), GOLD,
		Vector3(1.0, 0.7, 1.0), 0.4, 0.6)
	# Vitre fine au-dessus du cadran.
	_cyl(root, 0.060, 0.060, 0.003, Vector3(0, 0.026, 0),
		Color(0.85, 0.95, 1.0, 0.18), Vector3.ZERO, 12, 0.2, 0.0)
	# Couvercle ouvert vers l'avant, charniere axe X au bord nord (-Z) :
	# la face interne creme regarde le porteur (+Z), cadran degage.
	_cyl(root, 0.008, 0.008, 0.050, Vector3(0, 0.006, -0.068), BRASS,
		Vector3(0, 0, PI / 2.0), 8, 0.45, 0.55)
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.006, -0.068)
	lid.rotation.x = deg_to_rad(-108.0)
	root.add_child(lid)
	_cyl(lid, 0.064, 0.064, 0.008, Vector3(0, 0.004, 0.064), BRASS,
		Vector3.ZERO, 12, 0.45, 0.55)
	_cyl(lid, 0.050, 0.050, 0.004, Vector3(0, -0.002, 0.064), CREAM,
		Vector3.ZERO, 12, 0.9, 0.0)
	_sph(lid, 0.011, Vector3(0, -0.006, 0.064), GOLD,
		Vector3(1.0, 0.6, 1.0), 0.4, 0.6)
	# Anneau de suspension cote porteur.
	_arc_yz(root, Vector3(0, 0.004, 0.078), 0.016, -0.4, PI + 0.4, 6,
		0.004, BRASS, 0.45, 0.55)
	return root


## Lanterne. Pivot : sommet de l'anse (prise en main), corps suspendu
## en dessous, base vers y = -0,27. Noeud animable "flame" (Node3D) :
## visible = allumee, scale = vacillement. Aucune lumiere incluse,
## l'appelant branche son OmniLight3D sur "flame" si besoin.
static func make_lantern() -> Node3D:
	var root := Node3D.new()
	root.name = "lantern"
	# Anse en arc dans le plan XY, sommet a l'origine.
	_arc_xy(root, Vector3(0, -0.085, 0), 0.085, 0.35, PI - 0.35, 7, 0.007,
		IRON, 0.5, 0.6)
	for side in [-1.0, 1.0]:
		_beam(root, Vector3(side * 0.080, -0.056, 0),
			Vector3(side * 0.060, -0.128, 0), 0.006, IRON, 6, 0.5, 0.6)
	_sph(root, 0.013, Vector3(0, 0.0, 0), BRASS,
		Vector3(1.0, 0.8, 1.0), 0.45, 0.55)
	# Chapeau conique, cheminee et anneau haut.
	_cyl(root, 0.020, 0.068, 0.045, Vector3(0, -0.105, 0), IRON,
		Vector3.ZERO, 10, 0.55, 0.5)
	_cyl(root, 0.018, 0.022, 0.035, Vector3(0, -0.072, 0), BRASS,
		Vector3.ZERO, 8, 0.45, 0.55)
	_cyl(root, 0.070, 0.070, 0.012, Vector3(0, -0.130, 0), BRASS,
		Vector3.ZERO, 10, 0.45, 0.55)
	# Vitre ambree et bougie.
	_cyl(root, 0.052, 0.056, 0.105, Vector3(0, -0.190, 0), GLASS,
		Vector3.ZERO, 10, 0.25, 0.0, false)
	_cyl(root, 0.020, 0.024, 0.045, Vector3(0, -0.222, 0), CREAM,
		Vector3.ZERO, 8, 0.9, 0.0)
	# Flamme animable : goutte externe orange, coeur jaune.
	var flame := Node3D.new()
	flame.name = "flame"
	flame.position = Vector3(0, -0.195, 0)
	root.add_child(flame)
	var outer := _sph(flame, 0.020, Vector3(0, 0.012, 0), FLAME_OUT,
		Vector3(0.8, 1.5, 0.8), 0.6, 0.0)
	outer.material_override = _mat(FLAME_OUT, 0.6, 0.0, 1.6)
	var inner := _sph(flame, 0.011, Vector3(0, 0.006, 0), FLAME_IN,
		Vector3(0.8, 1.4, 0.8), 0.6, 0.0)
	inner.material_override = _mat(FLAME_IN, 0.6, 0.0, 2.2)
	# Montants verticaux et base.
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI / 4.0
		_cyl(root, 0.006, 0.006, 0.115,
			Vector3(cos(a) * 0.060, -0.190, sin(a) * 0.060), IRON,
			Vector3.ZERO, 6, 0.5, 0.6)
	_cyl(root, 0.072, 0.066, 0.016, Vector3(0, -0.252, 0), BRASS,
		Vector3.ZERO, 10, 0.45, 0.55)
	_cyl(root, 0.058, 0.064, 0.018, Vector3(0, -0.268, 0), IRON,
		Vector3.ZERO, 10, 0.55, 0.5)
	return root


## Carte parchemin legerement courbee. Pivot : centre de la carte.
## Face lisible vers +Z, haut = +Y, taille 0,44 x 0,32, bords recourbes
## vers le porteur (+Z). Dessins en geometrie posee sur la face :
## iles, croix rouge, route en pointilles, rose des vents.
static func make_map() -> Node3D:
	var root := Node3D.new()
	root.name = "map"
	var strips := 5
	var width := 0.44
	var height := 0.32
	var radius := 0.55
	var strips_nodes: Array[Node3D] = []
	for i in strips:
		var t := (float(i) + 0.5) / float(strips) - 0.5
		var theta := t * width / radius
		var holder := Node3D.new()
		holder.position = Vector3(sin(theta) * radius, 0,
			(1.0 - cos(theta)) * radius)
		holder.rotation.y = -theta
		root.add_child(holder)
		strips_nodes.append(holder)
		var shade := PARCHMENT if i % 2 == 0 else PARCHMENT.darkened(0.05)
		_box(holder, Vector3(width / strips + 0.004, height, 0.006),
			Vector3.ZERO, shade, Vector3.ZERO, 0.95, 0.0)
		# Bordures encre haut et bas.
		for sy in [-1.0, 1.0]:
			_box(holder, Vector3(width / strips + 0.004, 0.010, 0.003),
				Vector3(0, sy * (height * 0.5 - 0.012), 0.004), INK,
				Vector3.ZERO, 0.95, 0.0)
	# Rouleaux sur les bords lateraux.
	for side in [-1.0, 1.0]:
		var theta: float = side * 0.5 * width / radius
		_cyl(root, 0.014, 0.014, height + 0.020,
			Vector3(sin(theta) * radius, 0, (1.0 - cos(theta)) * radius),
			PARCHMENT_DARK, Vector3.ZERO, 8, 0.95, 0.0)
	# Iles : disques aplatis verts et sable, poses sur les bandes.
	var islands := [
		[0, -0.010, 0.070, 0.045], [1, 0.015, -0.055, 0.038],
		[3, -0.020, 0.045, 0.050], [4, 0.010, -0.075, 0.034],
		[2, 0.020, -0.105, 0.030],
	]
	for isl in islands:
		var holder: Node3D = strips_nodes[int(isl[0])]
		var p := Vector3(isl[1], isl[2], 0.005)
		_sph(holder, isl[3], p, Color(0.80, 0.72, 0.48),
			Vector3(1.15, 0.85, 0.10), 0.95, 0.0)
		_sph(holder, isl[3] * 0.72, p + Vector3(0, 0, 0.002), GREEN,
			Vector3(1.15, 0.85, 0.10), 0.95, 0.0)
	# Route en pointilles d'encre, en arc sur les bandes centrales.
	var route := [
		[0, 0.020, -0.020], [1, -0.025, 0.005], [1, 0.028, 0.035],
		[2, -0.020, 0.055], [2, 0.030, 0.075], [3, -0.015, 0.095],
	]
	for pt in route:
		_box(strips_nodes[int(pt[0])], Vector3(0.016, 0.006, 0.003),
			Vector3(pt[1], pt[2], 0.005), INK, Vector3(0, 0, 0.5), 0.95, 0.0)
	# Croix rouge du tresor sur l'ile de la bande 3.
	var cross_holder: Node3D = strips_nodes[3]
	for rz in [0.7, -0.7]:
		_box(cross_holder, Vector3(0.045, 0.009, 0.004),
			Vector3(-0.020, 0.045, 0.009), RED, Vector3(0, 0, rz), 0.9, 0.0)
	# Rose des vents en bas a droite : croix encre et pointe nord rouge.
	var rose: Node3D = strips_nodes[4]
	var rp := Vector3(-0.005, 0.105, 0.005)
	_box(rose, Vector3(0.006, 0.055, 0.003), rp, INK,
		Vector3.ZERO, 0.95, 0.0)
	_box(rose, Vector3(0.055, 0.006, 0.003), rp, INK,
		Vector3.ZERO, 0.95, 0.0)
	var rp_tip := _cyl(rose, 0.001, 0.008, 0.024, rp + Vector3(0, 0.038, 0),
		RED, Vector3.ZERO, 4, 0.9, 0.0)
	rp_tip.scale = Vector3(1.0, 1.0, 0.3)
	return root


## Seau de bois cerclé. Pivot : centre de l'ouverture, axe de l'anse.
## Corps sous l'origine (base a y = -0,20), anse au-dessus.
## Noeuds animables : "handle" (Node3D, rotation.x = balancement),
## "water" (MeshInstance3D, visible = plein, a masquer si vide).
static func make_bucket() -> Node3D:
	var root := Node3D.new()
	root.name = "bucket"
	# Corps conique et douves verticales en relief, teintes alternees.
	_cyl(root, 0.112, 0.088, 0.200, Vector3(0, -0.100, 0), WOOD,
		Vector3.ZERO, 12, 0.85, 0.0, false)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var stave_col := WOOD_LIGHT if i % 2 == 0 else WOOD.darkened(0.12)
		var stave := _box(root, Vector3(0.063, 0.184, 0.008),
			Vector3(sin(a) * 0.100, -0.108, cos(a) * 0.100), stave_col,
			Vector3(0, a, 0))
		stave.rotate_object_local(Vector3.RIGHT, 0.105)
	# Cerclages fer, rayon suivant la conicite.
	_cyl(root, 0.122, 0.118, 0.024, Vector3(0, -0.040, 0), IRON,
		Vector3.ZERO, 12, 0.55, 0.5, false)
	_cyl(root, 0.110, 0.106, 0.024, Vector3(0, -0.168, 0), IRON,
		Vector3.ZERO, 12, 0.55, 0.5, false)
	# Fond plein et rebord, interieur sombre sous l'eau.
	_cyl(root, 0.090, 0.090, 0.010, Vector3(0, -0.197, 0), WOOD_DARK,
		Vector3.ZERO, 12)
	_cyl(root, 0.119, 0.115, 0.024, Vector3(0, -0.008, 0), WOOD_DARK,
		Vector3.ZERO, 12, 0.85, 0.0, false)
	_cyl(root, 0.110, 0.110, 0.006, Vector3(0, -0.045, 0), NAVY,
		Vector3.ZERO, 12, 0.95, 0.0)
	# Eau animable, surface cyan juste sous le rebord.
	var water := _cyl(root, 0.108, 0.108, 0.008, Vector3(0, -0.030, 0),
		WATER, Vector3.ZERO, 12, 0.35, 0.0)
	water.name = "water"
	# Oreilles laterales et anse pivotante dans le plan XY.
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.018, 0.045, 0.030),
			Vector3(side * 0.116, -0.012, 0), IRON, Vector3.ZERO, 0.55, 0.5)
	var handle := Node3D.new()
	handle.name = "handle"
	root.add_child(handle)
	_arc_xy(handle, Vector3.ZERO, 0.118, 0.0, PI, 8, 0.008, IRON, 0.5, 0.6)
	_cyl(handle, 0.013, 0.013, 0.070, Vector3(0, 0.118, 0), WOOD_DARK,
		Vector3(0, 0, PI / 2.0), 8)
	return root


## Banane. Pivot : base de la tige, en haut. Courbe dans le plan XY,
## ouverture vers +Y, pointe en bas a gauche, tige vers +X en haut.
## Segments capsules a facettes, arete claire cote +Z.
static func make_banana() -> Node3D:
	var root := Node3D.new()
	root.name = "fruit"
	# Tige verte couchee vers +X.
	_beam(root, Vector3(0.0, 0.0, 0.0), Vector3(0.038, 0.024, 0.0), 0.009,
		Color(0.42, 0.48, 0.20), 6, 0.9, 0.0)
	_sph(root, 0.016, Vector3(0, 0, 0), BANANA_DARK,
		Vector3(1.0, 0.85, 1.0), 0.85, 0.0)
	# Corps : arc de cercle rayon 0,095, depart a l'origine (tige)
	# (angle 80 deg) a la pointe (angle 235 deg), segments effiles.
	var center := Vector3(-0.016, -0.094, 0)
	var radius := 0.095
	var steps := 6
	var prev := center + Vector3(cos(1.40), sin(1.40), 0) * radius
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var a := lerpf(1.40, 4.10, t)
		var p := center + Vector3(cos(a), sin(a), 0) * radius
		var r := lerpf(0.026, 0.014, t) * (1.0 + 0.18 * sin(t * PI))
		var seg_col := BANANA if i % 2 == 1 else BANANA_DARK.lightened(0.06)
		_beam(root, prev, p, r, seg_col, 6, 0.8, 0.0)
		_sph(root, r * 0.98, p, seg_col, Vector3.ONE, 0.8, 0.0)
		# Arete claire sur la face +Z.
		_beam(root, prev + Vector3(0, 0, r * 0.82), p + Vector3(0, 0, r * 0.82),
			0.005, Color(1.0, 0.92, 0.45), 5, 0.8, 0.0)
		prev = p
	# Pointe brune.
	var tip_dir := Vector3(-sin(4.10), cos(4.10), 0)
	_beam(root, prev, prev + tip_dir * 0.028, 0.008, WOOD_DARK, 6, 0.9, 0.0)
	return root


## Planche de reparation. Pivot : centre de la planche (prise en main).
## Longueur sur Z (0,72), largeur X (0,16), epaisseur Y (0,035),
## face de travail vers +Y : grain, noeuds et clous visibles dessus.
static func make_plank() -> Node3D:
	var root := Node3D.new()
	root.name = "plank"
	_box(root, Vector3(0.160, 0.035, 0.720), Vector3.ZERO, WOOD)
	# Chanfreins clairs sur les aretes longues.
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.016, 0.016, 0.716),
			Vector3(side * 0.078, 0.016, 0), WOOD_LIGHT,
			Vector3(0, 0, side * PI / 4.0))
	# Grain : filets sombres sur la face +Y.
	for gx in [-0.052, -0.018, 0.020, 0.054]:
		_box(root, Vector3(0.005, 0.004, 0.640), Vector3(gx, 0.019, 0),
			WOOD.darkened(0.28), Vector3.ZERO, 0.95, 0.0)
	# Noeuds du bois.
	for kp in [Vector3(-0.035, 0.019, -0.200), Vector3(0.040, 0.019, 0.150)]:
		_cyl(root, 0.016, 0.016, 0.005, kp, WOOD_DARK, Vector3.ZERO, 8,
			0.95, 0.0)
		_cyl(root, 0.007, 0.007, 0.007, kp, INK, Vector3.ZERO, 6, 0.95, 0.0)
	# Extremites coupees plus claires et clous fer pres des bouts.
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.158, 0.033, 0.012), Vector3(0, 0, side * 0.362),
			WOOD_LIGHT)
		for nx in [-0.052, 0.052]:
			_cyl(root, 0.009, 0.009, 0.008,
				Vector3(nx, 0.020, side * 0.310), IRON, Vector3.ZERO, 6,
				0.5, 0.6)
	return root
