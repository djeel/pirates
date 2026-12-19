extends SceneTree
## Tests chiffres des helpers d'orientation de scripts/ctf/assets_lib.gd.
## Usage : godot --headless --path . -s tests/orientation_tests.gd
## Sortie : une ligne par mesure, "ORIENTATION TESTS OK" et exit 0
## si tout passe, exit 1 sinon.

const A = preload("res://scripts/ctf/assets_lib.gd")

var failures := 0
var checks := 0

func check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("ORIENT OK ", label)
	else:
		failures += 1
		print("ORIENT FAIL ", label)

func _init() -> void:
	_test_tubes()
	_test_ring()
	_test_radial()
	_test_box_and_merge()
	_test_material_cache()
	if failures == 0:
		print("ORIENTATION TESTS OK checks=%d" % checks)
		quit(0)
	else:
		print("ORIENTATION TESTS FAILURES %d/%d" % [failures, checks])
		quit(1)


func _test_tubes() -> void:
	# Directions : horizontale, verticale haut, verticale bas,
	# diagonale quelconque, quasi verticale.
	var cases := [
		[Vector3.ZERO, Vector3(3, 0, 0)],
		[Vector3(1, 0, 1), Vector3(1, 5, 1)],
		[Vector3(0, 4, 0), Vector3(0, -2, 0)],
		[Vector3(-2, 1, 0.5), Vector3(3, 4, -2.5)],
		[Vector3.ZERO, Vector3(0.001, 10, -0.002)],
		[Vector3(2, 2, 2), Vector3(2, 2, -6)],
	]
	var worst_dot := 1.0
	var worst_end := 0.0
	for c in cases:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var t := A.tube_transform(a, b)
		var dir := (b - a).normalized()
		worst_dot = minf(worst_dot, t.basis.y.normalized().dot(dir))
		var half := a.distance_to(b) * 0.5
		worst_end = maxf(worst_end, (t * Vector3(0, -half, 0)).distance_to(a))
		worst_end = maxf(worst_end, (t * Vector3(0, half, 0)).distance_to(b))
		# Base orthonormee directe, aucun NaN.
		check(absf(t.basis.determinant() - 1.0) < 1e-5,
				"tube base directe det=%.6f" % t.basis.determinant())
	print("ORIENT tube worst_dot=%.6f worst_endpoint_err=%.6f" % [worst_dot, worst_end])
	check(worst_dot > 0.999999, "axe Y du tube aligne sur la direction, verticale incluse")
	check(worst_end < 1e-4, "bouts du tube exactement en a et b")

	# Degenerate a == b : pas de NaN, origine en a.
	var t0 := A.tube_transform(Vector3(1, 2, 3), Vector3(1, 2, 3))
	check(t0.origin == Vector3(1, 2, 3) and t0.basis.y.is_finite(),
			"tube degenere sans NaN")

	# Rayons : top_radius cote b, bottom_radius cote a.
	var p := A.tube_part(Vector3.ZERO, Vector3(0, 2, 0), 0.10, 0.30)
	var cm := p.mesh as CylinderMesh
	check(absf(cm.bottom_radius - 0.10) < 1e-6 and absf(cm.top_radius - 0.30) < 1e-6,
			"radius_a en bas (a), radius_b en haut (b)")

	# Pivot du noeud tube : milieu du segment.
	var mi := A.tube_between(Vector3(0, 0, 0), Vector3(0, 4, 0), 0.1)
	check(mi.position.distance_to(Vector3(0, 2, 0)) < 1e-6,
			"pivot tube au milieu du segment")
	mi.free()


func _test_ring() -> void:
	var radius := 0.57
	var tube_r := 0.05
	var handle := 0.18
	var parts := A.ring_parts(radius, tube_r, 4, handle, 0.035)
	check(parts.size() == 5, "anneau : 1 jante + 4 manches diametraux")

	# Axe de la jante : Y local du tore doit valoir Z du parent
	# (anneau dans le plan XY, pas couche dans le plan XZ).
	var ring_basis: Basis = parts[0].transform.basis
	var axis_dot := ring_basis.y.normalized().dot(Vector3.BACK)
	print("ORIENT ring axis_dot_z=%.6f det=%.6f" % [axis_dot, ring_basis.determinant()])
	check(axis_dot > 0.999999, "jante dans le plan XY, axe Z")
	check(absf(ring_basis.determinant() - 1.0) < 1e-5, "jante base directe")
	check(parts[0].transform.origin == Vector3.ZERO, "pivot jante a l'origine")

	# Coplanarite des manches : les deux bouts de chaque manche
	# a z = 0, direction dans le plan XY, longueur = 2 * reach.
	var reach := radius + handle
	var worst_z := 0.0
	var worst_len := 0.0
	var worst_radial := 1.0
	for i in range(1, parts.size()):
		var t: Transform3D = parts[i].transform
		var half := (parts[i].mesh as CylinderMesh).height * 0.5
		var e1 := t * Vector3(0, -half, 0)
		var e2 := t * Vector3(0, half, 0)
		worst_z = maxf(worst_z, maxf(absf(e1.z), absf(e2.z)))
		worst_len = maxf(worst_len, absf(e1.distance_to(e2) - 2.0 * reach))
		# Manche diametral centre : milieu a l'origine, bouts
		# opposes a distance reach du centre.
		check(((e1 + e2) * 0.5).length() < 1e-5, "manche %d centre a l'origine" % i)
		worst_radial = minf(worst_radial,
				absf(e2.normalized().dot(t.basis.y.normalized())))
	print("ORIENT ring worst_spoke_z=%.6f worst_len_err=%.6f radial_dot=%.6f"
			% [worst_z, worst_len, worst_radial])
	check(worst_z < 1e-5, "manches coplanaires avec la jante (z=0)")
	check(worst_len < 1e-4, "manches de longueur 2*(radius+handle)")
	check(worst_radial > 0.999999, "manches radiaux")

	# AABB du mesh fusionne : plat en Z (epaisseur du tube),
	# large en X et Y (diametre + poignees). C'est le test qui
	# aurait attrape l'ancien bug (plat en Y, epais en Z).
	var mi := A.ring_vertical(radius, tube_r, null, 4, handle, 0.035)
	var aabb := mi.mesh.get_aabb()
	print("ORIENT ring aabb size=%s center=%s" % [str(aabb.size), str(aabb.get_center())])
	check(aabb.size.z < 2.0 * tube_r + 0.02, "anneau plat en Z")
	check(aabb.size.x > 2.0 * reach - 0.02 and aabb.size.y > 2.0 * reach - 0.02,
			"anneau plein diametre en X et Y")
	check(aabb.get_center().length() < 0.02, "pivot anneau au centre de son AABB")
	check(mi.position == Vector3.ZERO, "pivot noeud anneau a l'origine")
	mi.free()


func _test_radial() -> void:
	# Axe quelconque non aligne sur le monde.
	var center := Vector3(1, 2, 3)
	var axis := Vector3(1, 2, 3).normalized()
	var radius := 2.5
	var count := 6
	var worst_plane := 0.0
	var worst_dist := 0.0
	var worst_y := 1.0
	var worst_z := 1.0
	var prev_radial := Vector3.ZERO
	var worst_step := 0.0
	for i in count:
		var t := A.radial_transform(center, axis, radius, i, count)
		var rel := t.origin - center
		worst_plane = maxf(worst_plane, absf(rel.dot(axis)))
		worst_dist = maxf(worst_dist, absf(rel.length() - radius))
		worst_y = minf(worst_y, t.basis.y.normalized().dot(rel.normalized()))
		worst_z = minf(worst_z, t.basis.z.normalized().dot(axis))
		check(absf(t.basis.determinant() - 1.0) < 1e-5,
				"radial %d base directe" % i)
		if i > 0:
			worst_step = maxf(worst_step,
					absf(prev_radial.dot(rel.normalized()) - cos(TAU / count)))
		prev_radial = rel.normalized()
	print("ORIENT radial worst_plane=%.6f worst_dist_err=%.6f y_dot=%.6f z_dot=%.6f step_err=%.6f"
			% [worst_plane, worst_dist, worst_y, worst_z, worst_step])
	check(worst_plane < 1e-5, "origines radiales dans le plan orthogonal a l'axe")
	check(worst_dist < 1e-5, "origines radiales a distance radius de l'axe")
	check(worst_y > 0.999999, "Y local radial sortant")
	check(worst_z > 0.999999, "Z local aligne sur l'axe")
	check(worst_step < 1e-5, "pas angulaire regulier")

	# Axe vertical (cas piege classique) et copies fusionnables.
	var src := A.box_part(Vector3(0.2, 0.5, 0.2), Vector3(0, 0.25, 0))
	var copies := A.radial_copies(src, Vector3.ZERO, Vector3.UP, 1.0, 4)
	check(copies.size() == 4, "4 copies radiales autour de Y")
	var merged := A.merge_parts(copies)
	var aabb := merged.get_aabb()
	print("ORIENT radial copies aabb size=%s" % str(aabb.size))
	# Boites de 0.5 de haut radialement, centrees a 1.0 + 0.25 :
	# diametre attendu 2 * 1.5 = 3.0 en X et Z, 0.2 en Y.
	check(absf(aabb.size.x - 3.0) < 0.01 and absf(aabb.size.z - 3.0) < 0.01,
			"copies radiales : diametre 3.0 en X et Z")
	check(absf(aabb.size.y - 0.2) < 0.01, "copies radiales : epaisseur 0.2 en Y")


func _test_box_and_merge() -> void:
	# Axes non orthogonaux en entree : sortie orthonormee directe.
	var b := A.basis_from_axes(Vector3(1, 0.2, 0), Vector3(0.3, 1, 0.1))
	var ortho := maxf(absf(b.x.dot(b.y)),
			maxf(absf(b.y.dot(b.z)), absf(b.x.dot(b.z))))
	print("ORIENT box basis ortho_err=%.6f det=%.6f" % [ortho, b.determinant()])
	check(ortho < 1e-5, "basis_from_axes orthonormalise")
	check(absf(b.determinant() - 1.0) < 1e-5, "basis_from_axes directe")

	# Boite orientee : pivot au centre demande, cote long sur X.
	var mi := A.oriented_box(Vector3(2, 0.5, 0.5), Vector3(5, 1, 0),
			Vector3(0, 0, -1), Vector3.UP)
	check(mi.position == Vector3(5, 1, 0), "pivot boite au centre")
	check(mi.transform.basis.x.normalized().dot(Vector3(0, 0, -1)) > 0.999999,
			"cote X de la boite sur l'axe demande")
	mi.free()

	# Fusion : deux boites connues, AABB resultant exact.
	var parts := [
		A.box_part(Vector3.ONE, Vector3(-2, 0, 0)),
		A.box_part(Vector3.ONE, Vector3(2, 0, 0)),
	]
	var aabb := A.merge_parts(parts).get_aabb()
	print("ORIENT merge aabb pos=%s size=%s" % [str(aabb.position), str(aabb.size)])
	check(aabb.position.distance_to(Vector3(-2.5, -0.5, -0.5)) < 1e-4,
			"AABB fusionne : coin min exact")
	check(aabb.size.distance_to(Vector3(5, 1, 1)) < 1e-4,
			"AABB fusionne : taille exacte")

	# Fusion par materiau : 2 materiaux, 3 pieces, 2 enfants.
	var red := A.mat(Color(1, 0, 0))
	var blue := A.mat(Color(0, 0, 1))
	var node := A.merge_node([
		A.box_part(Vector3.ONE, Vector3.ZERO, Basis.IDENTITY, red),
		A.box_part(Vector3.ONE, Vector3(2, 0, 0), Basis.IDENTITY, red),
		A.box_part(Vector3.ONE, Vector3(4, 0, 0), Basis.IDENTITY, blue),
	], "TestMerge")
	check(node.get_child_count() == 2, "merge_node : un enfant par materiau")
	check(node.position == Vector3.ZERO, "pivot merge_node a l'origine")
	node.free()


func _test_material_cache() -> void:
	var m1 := A.mat(Color(0.5, 0.25, 0.1))
	var m2 := A.mat(Color(0.5, 0.25, 0.1))
	var m3 := A.mat(Color(0.5, 0.25, 0.1), 0.4)
	check(m1 == m2, "cache materiau : meme instance pour meme cle")
	check(m1 != m3, "cache materiau : rugosite differente, instance differente")
