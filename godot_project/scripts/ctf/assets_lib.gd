class_name CtfAssets
extends RefCounted
## Bibliotheque de generation d'assets 3D fiable, orientee conventions.
##
## CONVENTIONS D'AXES (Godot 4.4, verifiees par AABB mesurees le
## 2026-12-19, voir tests/orientation_tests.gd) :
## - Monde : -Z = avant, +Z = arriere, +Y = haut, +X = droite.
##   Un objet "face au joueur place derriere lui" regarde vers +Z.
## - CylinderMesh : axe Y, centre a l'origine. top_radius au bout
##   +Y (y = +height/2), bottom_radius au bout -Y. Pour un tube
##   de a vers b, top_radius est donc du cote de b.
## - CapsuleMesh : axe Y, centre a l'origine, height = hauteur
##   totale calottes comprises.
## - TorusMesh : anneau dans le plan XZ, axe Y (comme une roue
##   posee a plat). inner_radius / outer_radius : le rayon moyen
##   vaut (inner + outer) / 2, le rayon du tube (outer - inner) / 2.
##   Un anneau vertical transversal (plan XY, axe Z, type barre de
##   navire) exige une rotation de PI/2 autour de X. Sans elle,
##   l'anneau est horizontal et les rayons dessines dans le plan XY
##   ne sont pas coplanaires avec lui : c'est le bug vu au playtest.
## - BoxMesh : size = (x, y, z), centre a l'origine.
## - SphereMesh : radius dans le plan XZ, height le long de Y,
##   centre a l'origine. Pour une sphere, height = 2 * radius.
## - QuadMesh : plan XY, face vers +Z par defaut (FACE_Z),
##   size = (x, y). Visible de face depuis +Z.
## - PlaneMesh : plan XZ, face vers +Y par defaut (FACE_Y),
##   size = (x, z). C'est un sol, pas un mur.
## - PrismMesh : size = (x, y, z), centre a l'origine. L'arete
##   haute court le long de Z a y = +size.y/2, decalee en x par
##   (left_to_right - 0.5) * size.x. Les pentes sont dans le
##   plan XY, les faces triangulaires regardent vers +Z et -Z.
##
## REGLES DE LA BIBLIOTHEQUE :
## - Jamais d'angles d'Euler composes a la main pour orienter une
##   piece : on construit une Basis explicite dont on connait les
##   trois axes, ou on passe par tube_between / radial_*.
## - Chaque helper documente son pivot et l'orientation de sortie.
## - Les pieces a fusionner sont des Dictionary {"mesh", "transform",
##   "material"} : le transform est explicite et testable avant
##   fusion, contrairement a un append_from avec Euler.
## - Usage : var A = preload("res://scripts/ctf/assets_lib.gd")
##   puis A.tube_between(...), ou CtfAssets.tube_between(...).

static var _mat_cache := {}


## Materiau plat mis en cache. Meme (couleur, rugosite, metal)
## donne toujours la meme instance : les fusions par materiau et
## les draw calls en profitent. Pivot sans objet.
static func mat(color: Color, roughness := 0.85, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.3f|%.3f" % [str(color), roughness, metallic]
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		# Reponse au soleil dore, meme reglage que main.gd mat().
		m.roughness = clampf(roughness * 0.92, 0.08, 1.0)
		m.metallic = metallic
		m.metallic_specular = 0.45
		_mat_cache[key] = m
	return _mat_cache[key]


## Basis orthonormee directe (determinant +1) dont l'axe Y vaut
## dir normalise. Robuste pour dir vertical : l'axe de reference
## est choisi parmi les axes du monde les moins alignes avec dir,
## donc jamais de produit vectoriel quasi nul ni de NaN.
## reference, si fourni et non parallele a dir, sert d'axe Z
## approxime (projete orthogonalement a dir).
static func basis_y_along(dir: Vector3, reference := Vector3.ZERO) -> Basis:
	if dir.length_squared() < 1e-12:
		return Basis.IDENTITY
	var y := dir.normalized()
	var ref := reference
	if ref.length_squared() < 1e-12 or absf(ref.normalized().dot(y)) > 0.95:
		# Axe du monde le moins aligne avec y.
		var candidates := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		ref = candidates[0]
		for c in candidates:
			if absf(c.dot(y)) < absf(ref.dot(y)):
				ref = c
	var z := (ref - y * ref.dot(y)).normalized()
	var x := y.cross(z).normalized()
	z = x.cross(y).normalized()
	return Basis(x, y, z)


## Basis orthonormee directe construite depuis des axes explicites.
## x_axis et y_axis sont normalises, y est rendu orthogonal a x,
## z = x cross y. Si les entrees sont paralleles ou nulles,
## retombe sur basis_y_along(y_axis) puis sur l'identite.
## Sortie : les colonnes de la Basis sont les axes locaux X, Y, Z
## exprimes dans le repere parent.
static func basis_from_axes(x_axis: Vector3, y_axis: Vector3) -> Basis:
	if x_axis.length_squared() < 1e-12 or y_axis.length_squared() < 1e-12:
		return basis_y_along(y_axis)
	var x := x_axis.normalized()
	var y := y_axis - x * x.dot(y_axis)
	if y.length_squared() < 1e-12:
		return basis_y_along(y_axis)
	y = y.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


## Piece fusionnable : mesh + transform explicite + materiau.
static func part(mesh: Mesh, transform: Transform3D, material: Material = null) -> Dictionary:
	return {"mesh": mesh, "transform": transform, "material": material}


## Boite orientee par base explicite.
## Pivot : centre de la boite. Sortie : les cotes size.x, size.y,
## size.z suivent respectivement basis.x, basis.y, basis.z.
static func box_part(size: Vector3, center: Vector3, basis := Basis.IDENTITY,
		material: Material = null) -> Dictionary:
	var bm := BoxMesh.new()
	bm.size = size
	return part(bm, Transform3D(basis.orthonormalized(), center), material)


## Boite orientee par axes explicites (voir basis_from_axes).
## Pivot : centre. size suit les axes donnes, dans l'ordre.
static func oriented_box(size: Vector3, center: Vector3, x_axis: Vector3,
		y_axis: Vector3, material: Material = null) -> MeshInstance3D:
	var p := box_part(size, center, basis_from_axes(x_axis, y_axis), material)
	return instance(p)


## Transform d'un tube de a vers b : origine au milieu du segment,
## axe Y local aligne sur (b - a). Cas vertical inclus, cas a == b
## donne l'identite translatee en a (longueur nulle, pas de NaN).
static func tube_transform(a: Vector3, b: Vector3) -> Transform3D:
	return Transform3D(basis_y_along(b - a), (a + b) * 0.5)


## Piece tube de a vers b. radius_a au bout a, radius_b au bout b
## (radius_b negatif = meme rayon que radius_a). Pivot du
## transform : milieu du segment, axe Y local de a vers b.
static func tube_part(a: Vector3, b: Vector3, radius_a: float,
		radius_b := -1.0, radial_segments := 8,
		material: Material = null) -> Dictionary:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius_a
	cm.top_radius = radius_a if radius_b < 0.0 else radius_b
	cm.height = maxf(a.distance_to(b), 0.001)
	cm.radial_segments = maxi(radial_segments, 3)
	return part(cm, tube_transform(a, b), material)


## Tube de a vers b pret a ajouter a la scene.
## Pivot : milieu du segment. L'axe Y local pointe de a vers b,
## donc faire tourner le noeud autour de son Y fait rouler le tube.
static func tube_between(a: Vector3, b: Vector3, radius_a: float,
		material: Material = null, radius_b := -1.0,
		radial_segments := 8) -> MeshInstance3D:
	return instance(tube_part(a, b, radius_a, radius_b, radial_segments, material))


## Transform d'une piece radiale numero index parmi count, autour
## de l'axe quelconque axis passant par center, a distance radius.
## Sortie : origine sur le cercle, axe Y local = direction radiale
## sortante, axe Z local = axis normalise, axe X local = tangent.
## phase decale l'angle de depart (radians).
static func radial_transform(center: Vector3, axis: Vector3, radius: float,
		index: int, count: int, phase := 0.0) -> Transform3D:
	var ax := axis.normalized() if axis.length_squared() > 1e-12 else Vector3.UP
	# Repere du plan du cercle : u et v orthogonaux a ax.
	var seed := basis_y_along(ax)
	var u := seed.x
	var v := seed.z
	var angle := phase + TAU * float(index) / float(maxi(count, 1))
	var radial := (u * cos(angle) + v * sin(angle)).normalized()
	var x := radial.cross(ax).normalized()
	return Transform3D(Basis(x, radial, ax), center + radial * radius)


## Copies radiales d'une piece autour d'un axe quelconque.
## La piece source est supposee dessinee autour de l'origine avec
## +Y = sortant radial et +Z = axe de rotation ; chaque copie
## recoit radial_transform compose avec le transform source.
## Pivot de l'ensemble : center, sur l'axe.
static func radial_copies(source: Dictionary, center: Vector3, axis: Vector3,
		radius: float, count: int, phase := 0.0) -> Array:
	var out := []
	for i in count:
		var t := radial_transform(center, axis, radius, i, count, phase)
		out.append(part(source.mesh, t * source.transform, source.material))
	return out


## Pieces d'un anneau vertical transversal avec manches radiaux.
## Plan de l'anneau : XY, axe Z (face vers +Z et -Z, comme une
## barre de navire devant un joueur debout derriere, en +Z).
## Pivot : centre de l'anneau. Tous les manches sont coplanaires
## (z = 0), radiaux, et depassent la jante de handle_len.
## radius = rayon moyen de la jante, tube_radius = rayon du tube.
## spoke_count manches diametraux : spoke_count = 4 donne 8 poignees.
static func ring_parts(radius: float, tube_radius: float, spoke_count := 4,
		handle_len := 0.18, spoke_radius := 0.035,
		material: Material = null, phase := 0.0) -> Array:
	var parts := []
	var torus := TorusMesh.new()
	torus.inner_radius = radius - tube_radius
	torus.outer_radius = radius + tube_radius
	torus.rings = 24
	torus.ring_segments = 8
	# TorusMesh est dans le plan XZ (axe Y) : rotation X de PI/2
	# pour le mettre dans le plan XY (axe Z). Basis explicite,
	# pas d'Euler compose : Y local du tore devient Z du parent.
	var ring_basis := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	parts.append(part(torus, Transform3D(ring_basis, Vector3.ZERO), material))
	var reach := radius + handle_len
	for i in spoke_count:
		var angle := phase + PI * float(i) / float(maxi(spoke_count, 1))
		var dir := Vector3(cos(angle), sin(angle), 0.0)
		parts.append(tube_part(-dir * reach, dir * reach, spoke_radius,
				-1.0, 6, material))
	return parts


## Anneau vertical transversal fusionne, pret a ajouter.
## Pivot : centre de l'anneau, plan XY, axe Z. Faire tourner le
## noeud autour de Z fait tourner la barre ; autour de Y elle
## bascule comme une porte. Pour une barre de navire face a
## l'arriere (+Z), aucun rotation supplementaire n'est requise.
static func ring_vertical(radius: float, tube_radius: float,
		material: Material = null, spoke_count := 4,
		handle_len := 0.18, spoke_radius := 0.035) -> MeshInstance3D:
	var parts := ring_parts(radius, tube_radius, spoke_count, handle_len,
			spoke_radius, material)
	var mi := MeshInstance3D.new()
	mi.mesh = merge_parts(parts)
	if material != null:
		mi.material_override = material
	return mi


## Fusionne des pieces en un seul ArrayMesh via SurfaceTool.
## Chaque piece est placee par son transform explicite, sans
## aucune rotation implicite. Le materiau des pieces est ignore
## ici : utiliser merge_node pour grouper par materiau.
## Pivot du mesh fusionne : origine du repere des transforms.
static func merge_parts(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		st.append_from(p.mesh, 0, p.transform)
	return st.commit()


## Fusionne des pieces en un Node3D, un MeshInstance3D par
## materiau distinct (un draw call par materiau). Les pieces
## sans materiau forment leur propre groupe.
## Pivot : origine du repere des transforms, enfants a l'origine.
static func merge_node(parts: Array, node_name := "Merged") -> Node3D:
	var groups := {}
	for p in parts:
		var key: Variant = p.material
		if not groups.has(key):
			groups[key] = []
		groups[key].append(p)
	var root := Node3D.new()
	root.name = node_name
	for key in groups:
		var mi := MeshInstance3D.new()
		mi.mesh = merge_parts(groups[key])
		if key != null:
			mi.material_override = key
		root.add_child(mi)
	return root


## MeshInstance3D depuis une piece : transform et materiau repris
## tels quels. Pivot : celui du transform de la piece.
static func instance(p: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = p.mesh
	mi.transform = p.transform
	if p.material != null:
		mi.material_override = p.material
	return mi
