extends RefCounted
## Modeles low-poly de la mer vivante et des secrets d'iles.
##
## Pipeline : geometrie fusionnee en un seul ArrayMesh par modele,
## couleurs de sommet, normales plates par face. Un materiau unique
## par modele, donc un draw call par modele et instanciation
## MultiMesh possible pour mouettes et poissons.
##
## Conventions d'axes, identiques a assets_lib.gd : -Z = avant
## (bec, museau, tete), +Z = arriere (queue), +Y = haut, +X =
## droite. Pivot a l'origine, au centre du corps. Les tests
## tests/mer_vivante_smoke.gd verifient les AABB : envergure des
## mouettes sur X, longueur des poissons et tortues sur Z, objets
## secrets poses au sol avec base a y = 0.

const Lib := preload("res://scripts/ctf/assets_lib.gd")

# Palette DA : blanc casse, gris bleute, turquoise d'eau claire,
# or chaud, violet de l'equipe et des gemmes.
const BLANC := Color(0.96, 0.95, 0.92)
const GRIS_AILE := Color(0.58, 0.64, 0.72)
const GRIS_POINTE := Color(0.16, 0.17, 0.20)
const ORANGE := Color(0.95, 0.55, 0.12)
const POISSON_DOS := Color(0.07, 0.34, 0.52)
const POISSON_FLANC := Color(0.30, 0.72, 0.80)
const POISSON_VENTRE := Color(0.90, 0.95, 0.92)
const TORTUE_CARAPACE := Color(0.42, 0.58, 0.34)
const TORTUE_CARAPACE_2 := Color(0.56, 0.67, 0.39)
const TORTUE_PEAU := Color(0.45, 0.62, 0.42)
const TORTUE_VENTRE := Color(0.85, 0.82, 0.62)
const OR := Color(1.0, 0.72, 0.18)
const OR_SOMBRE := Color(0.72, 0.50, 0.16)
const ARGENT := Color(0.82, 0.85, 0.88)
const GEMME := Color(0.58, 0.30, 0.95)
const GEMME_CLAIR := Color(0.78, 0.55, 1.0)
const VERRE := Color(0.20, 0.55, 0.38, 0.55)
const LIEGE := Color(0.76, 0.60, 0.38)
const PARCHEMIN := Color(0.92, 0.86, 0.68)
const CIRE := Color(0.72, 0.16, 0.14)
const PERLE := Color(0.16, 0.13, 0.24)
const PERLE_REFLET := Color(0.45, 0.32, 0.62)
const COQUILLE := Color(0.88, 0.78, 0.70)
const ROCHER := Color(0.62, 0.58, 0.52)
const ROCHER_SOMBRE := Color(0.50, 0.46, 0.42)
const BOIS := Color(0.48, 0.34, 0.20)
const OS_COL := Color(0.90, 0.86, 0.74)
const NOIR := Color(0.05, 0.05, 0.07)


# ------------------------------------------------------------------
# Constructeur de geometrie fusionnee, couleurs de sommet.
# ------------------------------------------------------------------
class B:
	var verts: Array = []
	var normals: Array = []
	var colors: Array = []

	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-10:
			return
		n = n.normalized()
		for p in [a, b, c]:
			verts.append(p)
			normals.append(n)
			colors.append(col)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			col: Color) -> void:
		tri(a, b, c, col)
		tri(a, c, d, col)

	func box(center: Vector3, size: Vector3, col: Color,
			basis := Basis.IDENTITY) -> void:
		var h := size * 0.5
		var faces := [
			[Vector3.RIGHT, Vector3(0, 0, -1), Vector3.UP, h.x, h.z, h.y],
			[Vector3.LEFT, Vector3(0, 0, 1), Vector3.UP, h.x, h.z, h.y],
			[Vector3.UP, Vector3.RIGHT, Vector3(0, 0, -1), h.y, h.x, h.z],
			[Vector3.DOWN, Vector3.RIGHT, Vector3(0, 0, 1), h.y, h.x, h.z],
			[Vector3.BACK, Vector3.RIGHT, Vector3.UP, h.z, h.x, h.y],
			[Vector3.FORWARD, Vector3.LEFT, Vector3.UP, h.z, h.x, h.y],
		]
		for f in faces:
			var n: Vector3 = f[0]
			var u: Vector3 = f[1]
			var v: Vector3 = f[2]
			var c := center + basis * (n * float(f[3]))
			var hu := basis * (u * float(f[4]))
			var hv := basis * (v * float(f[5]))
			quad(c - hu - hv, c + hu - hv, c + hu + hv, c - hu + hv, col)

	# Ellipsoide basse definition. shade_alt, si alpha > 0, alterne
	# avec col en damier de facettes, facon carapace ou rocher.
	func ellipsoid(center: Vector3, radii: Vector3, col: Color,
			seg := 8, rings := 4, basis := Basis.IDENTITY,
			col_alt := Color(0, 0, 0, 0)) -> void:
		var pts: Array = []
		for ri in rings + 1:
			var phi := -PI * 0.5 + PI * float(ri) / float(rings)
			var row: Array = []
			for si in seg:
				var th := TAU * float(si) / float(seg)
				var local := Vector3(cos(phi) * cos(th) * radii.x,
					sin(phi) * radii.y, cos(phi) * sin(th) * radii.z)
				row.append(center + basis * local)
			pts.append(row)
		for ri in rings:
			for si in seg:
				var sj := (si + 1) % seg
				var c := col
				if col_alt.a > 0.0 and (ri + si) % 2 == 0:
					c = col_alt
				quad(pts[ri][si], pts[ri][sj], pts[ri + 1][sj],
					pts[ri + 1][si], c)

	# Tube tronconique de a vers b, facettes seg. Pivot sans objet,
	# geometrie en place. Base de a fermee si cap_a.
	func tube(a: Vector3, b: Vector3, r_a: float, r_b: float,
			col: Color, seg := 6, cap_a := false) -> void:
		var basis := Lib.basis_y_along(b - a)
		var ring_a: Array = []
		var ring_b: Array = []
		for si in seg:
			var th := TAU * float(si) / float(seg)
			var dir := basis.x * cos(th) + basis.z * sin(th)
			ring_a.append(a + dir * r_a)
			ring_b.append(b + dir * r_b)
		for si in seg:
			var sj := (si + 1) % seg
			quad(ring_a[si], ring_a[sj], ring_b[sj], ring_b[si], col)
			if cap_a:
				tri(a, ring_a[sj], ring_a[si], col)

	# Octaedre allonge vertical, facon gemme taillee.
	func gem(center: Vector3, r: float, h_top: float, h_bot: float,
			col: Color, col_clair: Color) -> void:
		var top := center + Vector3(0, h_top, 0)
		var bot := center + Vector3(0, -h_bot, 0)
		var ring: Array = []
		for si in 6:
			var th := TAU * float(si) / 6.0 + PI / 6.0
			ring.append(center + Vector3(cos(th) * r, 0, sin(th) * r))
		for si in 6:
			var sj := (si + 1) % 6
			tri(ring[si], ring[sj], top,
				col_clair if si % 2 == 0 else col)
			tri(ring[sj], ring[si], bot, col.darkened(0.25))

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray(colors)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	func tri_count() -> int:
		return verts.size() / 3


static func mat_vertex(rough := 0.85, metal := 0.0,
		alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


# ------------------------------------------------------------------
# Mouette. Envergure 2,1 m sur X, bec vers -Z. Les ailes sont des
# quads double face : dessus gris, dessous blanc. Le battement est
# fait par le shader mer_vivante.gdshader, qui plie les sommets
# selon |x|, donc les ailes doivent partir de x = 0,10 environ.
# ------------------------------------------------------------------
static func gull_mesh() -> ArrayMesh:
	var b := B.new()
	b.ellipsoid(Vector3(0, 0, 0.02), Vector3(0.15, 0.13, 0.40), BLANC, 8, 4)
	b.ellipsoid(Vector3(0, 0.09, -0.40), Vector3(0.12, 0.11, 0.13), BLANC, 8, 4)
	b.tube(Vector3(0, 0.06, -0.50), Vector3(0, 0.02, -0.76),
		0.040, 0.004, ORANGE, 5)
	for side in [-1.0, 1.0]:
		b.box(Vector3(side * 0.085, 0.13, -0.46),
			Vector3(0.035, 0.035, 0.035), NOIR)
		# Aile : racine, coude, pointe noire.
		var rf := Vector3(side * 0.10, 0.06, -0.20)
		var rb := Vector3(side * 0.10, 0.06, 0.24)
		var mf := Vector3(side * 0.60, 0.11, -0.12)
		var mb := Vector3(side * 0.60, 0.11, 0.22)
		var tip := Vector3(side * 1.05, 0.17, 0.06)
		var tipb := Vector3(side * 0.98, 0.16, 0.20)
		if side > 0.0:
			b.quad(rb, rf, mf, mb, GRIS_AILE)
			b.quad(rf, rb, mb, mf, BLANC)
			b.quad(mb, mf, tip, tipb, GRIS_POINTE)
			b.quad(mf, mb, tipb, tip, GRIS_AILE)
		else:
			b.quad(rf, rb, mb, mf, GRIS_AILE)
			b.quad(rb, rf, mf, mb, BLANC)
			b.quad(mf, mb, tipb, tip, GRIS_POINTE)
			b.quad(mb, mf, tip, tipb, GRIS_AILE)
	# Queue en eventail plat, bout gris.
	b.box(Vector3(0, 0.02, 0.48), Vector3(0.30, 0.025, 0.26), BLANC,
		Basis(Vector3.RIGHT, Vector3(0, 0.98, 0.20).normalized(),
			Vector3(0, -0.20, 0.98).normalized()))
	b.box(Vector3(0, 0.045, 0.60), Vector3(0.32, 0.025, 0.07), GRIS_AILE,
		Basis(Vector3.RIGHT, Vector3(0, 0.98, 0.20).normalized(),
			Vector3(0, -0.20, 0.98).normalized()))
	return b.finish()


# ------------------------------------------------------------------
# Poisson de banc. Longueur 0,8 m sur Z, museau vers -Z, queue en
# +Z. Le shader ondule les sommets selon z, queue plus ample.
# ------------------------------------------------------------------
static func fish_mesh() -> ArrayMesh:
	var b := B.new()
	var nose := Vector3(0, 0, -0.34)
	var top := Vector3(0, 0.13, -0.02)
	var bot := Vector3(0, -0.12, -0.02)
	var left := Vector3(-0.085, 0, -0.02)
	var right := Vector3(0.085, 0, -0.02)
	var tail := Vector3(0, 0, 0.26)
	b.tri(nose, top, right, POISSON_DOS)
	b.tri(nose, left, top, POISSON_DOS)
	b.tri(nose, right, bot, POISSON_FLANC)
	b.tri(nose, bot, left, POISSON_FLANC)
	b.tri(top, tail, right, POISSON_DOS)
	b.tri(left, tail, top, POISSON_DOS)
	b.tri(right, tail, bot, POISSON_VENTRE)
	b.tri(bot, tail, left, POISSON_VENTRE)
	# Nageoire caudale verticale et dorsale, double face.
	var t_top := Vector3(0, 0.17, 0.46)
	var t_mid := Vector3(0, 0, 0.40)
	var t_bot := Vector3(0, -0.17, 0.46)
	b.tri(tail, t_top, t_mid, POISSON_FLANC)
	b.tri(tail, t_mid, t_bot, POISSON_FLANC)
	b.tri(tail, t_mid, t_top, POISSON_DOS)
	b.tri(tail, t_bot, t_mid, POISSON_DOS)
	var d_a := Vector3(0, 0.11, -0.12)
	var d_b := Vector3(0, 0.24, 0.06)
	var d_c := Vector3(0, 0.09, 0.14)
	b.tri(d_a, d_b, d_c, POISSON_DOS)
	b.tri(d_a, d_c, d_b, POISSON_FLANC)
	for side in [-1.0, 1.0]:
		b.box(Vector3(side * 0.055, 0.035, -0.24),
			Vector3(0.03, 0.03, 0.03), NOIR)
	return b.finish()


# ------------------------------------------------------------------
# Tortue lente. Corps 1,5 m sur Z, tete vers -Z. Retourne
# {body, flipper} : les nageoires sont des noeuds separes pour
# battre lentement, le corps reste un seul draw call.
# ------------------------------------------------------------------
static func turtle_meshes() -> Dictionary:
	var b := B.new()
	b.ellipsoid(Vector3(0, 0.05, 0), Vector3(0.55, 0.30, 0.75),
		TORTUE_CARAPACE, 10, 5, Basis.IDENTITY, TORTUE_CARAPACE_2)
	b.ellipsoid(Vector3(0, -0.14, 0), Vector3(0.48, 0.18, 0.66),
		TORTUE_VENTRE, 8, 4)
	b.tube(Vector3(0, -0.02, -0.68), Vector3(0, 0.02, -0.92),
		0.11, 0.09, TORTUE_PEAU, 6)
	b.ellipsoid(Vector3(0, 0.03, -1.0), Vector3(0.13, 0.11, 0.15),
		TORTUE_PEAU, 8, 4)
	for side in [-1.0, 1.0]:
		b.box(Vector3(side * 0.09, 0.08, -1.08),
			Vector3(0.035, 0.035, 0.035), NOIR)
	b.tube(Vector3(0, -0.05, 0.70), Vector3(0, -0.08, 0.88),
		0.07, 0.01, TORTUE_PEAU, 5)
	var f := B.new()
	# Nageoire : pale plate vers +X, pivot a la racine.
	f.quad(Vector3(0, 0, -0.16), Vector3(0.52, -0.03, -0.05),
		Vector3(0.58, -0.03, 0.10), Vector3(0, 0, 0.20), TORTUE_PEAU)
	f.quad(Vector3(0, 0, 0.20), Vector3(0.58, -0.03, 0.10),
		Vector3(0.52, -0.03, -0.05), Vector3(0, 0, -0.16),
		TORTUE_VENTRE)
	return {"body": b.finish(), "flipper": f.finish()}


# ------------------------------------------------------------------
# Secrets ramassables. Base a y = 0, face vers -Z, taille 0,35 a
# 0,55 m : lisibles a 3 m, discrets a 30 m, le glint fait le reste.
# ------------------------------------------------------------------
static func secret_mesh(kind: String) -> ArrayMesh:
	var b := B.new()
	match kind:
		"crane_dore":
			b.ellipsoid(Vector3(0, 0.30, 0), Vector3(0.17, 0.19, 0.20),
				OR, 8, 5, Basis.IDENTITY, OR_SOMBRE)
			b.box(Vector3(0, 0.10, -0.05), Vector3(0.20, 0.13, 0.24), OR)
			for side in [-1.0, 1.0]:
				b.box(Vector3(side * 0.075, 0.32, -0.175),
					Vector3(0.085, 0.10, 0.05), NOIR)
				b.box(Vector3(side * 0.075, 0.32, -0.205),
					Vector3(0.045, 0.045, 0.02), GEMME)
			b.tri(Vector3(-0.035, 0.20, -0.19), Vector3(0.035, 0.20, -0.19),
				Vector3(0, 0.27, -0.20), NOIR)
			for i in 4:
				b.box(Vector3(-0.06 + float(i) * 0.04, 0.055, -0.175),
					Vector3(0.018, 0.07, 0.02), OR_SOMBRE)
		"gemme":
			b.tube(Vector3(0, 0.0, 0), Vector3(0, 0.10, 0),
				0.16, 0.11, OR_SOMBRE, 8, true)
			b.gem(Vector3(0, 0.30, 0), 0.17, 0.24, 0.20,
				GEMME, GEMME_CLAIR)
		"bouteille":
			b.tube(Vector3(0, 0.02, 0), Vector3(0, 0.34, 0),
				0.11, 0.11, VERRE, 8, true)
			b.tube(Vector3(0, 0.34, 0), Vector3(0, 0.46, 0),
				0.11, 0.045, VERRE, 8)
			b.tube(Vector3(0, 0.46, 0), Vector3(0, 0.58, 0),
				0.045, 0.05, VERRE, 8)
			b.tube(Vector3(0, 0.05, 0), Vector3(0, 0.30, 0),
				0.055, 0.055, PARCHEMIN, 6, true)
			b.tube(Vector3(0, 0.56, 0), Vector3(0, 0.65, 0),
				0.05, 0.045, LIEGE, 6, true)
			b.ellipsoid(Vector3(0, 0.50, -0.045), Vector3(0.045, 0.055, 0.02),
				CIRE, 6, 4)
		"calice":
			b.tube(Vector3(0, 0.0, 0), Vector3(0, 0.05, 0),
				0.15, 0.10, ARGENT, 10, true)
			b.tube(Vector3(0, 0.05, 0), Vector3(0, 0.20, 0),
				0.035, 0.035, ARGENT, 6)
			b.ellipsoid(Vector3(0, 0.13, 0), Vector3(0.07, 0.05, 0.07),
				OR, 8, 4)
			b.tube(Vector3(0, 0.20, 0), Vector3(0, 0.46, 0),
				0.055, 0.16, ARGENT, 10)
			b.tube(Vector3(0, 0.46, 0), Vector3(0, 0.50, 0),
				0.165, 0.165, OR, 10)
			for i in 5:
				var th := TAU * float(i) / 5.0
				b.box(Vector3(cos(th) * 0.125, 0.36, sin(th) * 0.125),
					Vector3(0.045, 0.045, 0.045), GEMME)
		"perle_noire":
			# Coquille ouverte : valve basse, valve haute relevee
			# vers +Z, perle noire au centre.
			b.ellipsoid(Vector3(0, 0.09, 0), Vector3(0.26, 0.09, 0.24),
				COQUILLE, 10, 4, Basis.IDENTITY, COQUILLE.darkened(0.15))
			var tilt := Basis(Vector3.RIGHT,
				Vector3(0, 0.55, -0.83).normalized(),
				Vector3(0, 0.83, 0.55).normalized())
			b.ellipsoid(Vector3(0, 0.30, 0.17), Vector3(0.26, 0.08, 0.24),
				COQUILLE, 10, 4, tilt, COQUILLE.darkened(0.15))
			b.ellipsoid(Vector3(0, 0.23, -0.02), Vector3(0.14, 0.14, 0.14),
				PERLE, 10, 6, Basis.IDENTITY, PERLE_REFLET)
	return b.finish()


static func secret_material(kind: String) -> StandardMaterial3D:
	match kind:
		"crane_dore", "calice":
			return mat_vertex(0.42, 0.15)
		"gemme":
			var m := mat_vertex(0.18, 0.25)
			m.emission_enabled = true
			m.emission = GEMME
			m.emission_energy_multiplier = 0.55
			m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			return m
		"bouteille":
			return mat_vertex(0.25, 0.0, true)
		"perle_noire":
			return mat_vertex(0.22, 0.45)
	return mat_vertex()


# Recoin de secret : rochers, planches cassees, ossements. Un seul
# mesh fusionne, pose au sol du secret, oriente par le module.
static func secret_decor_mesh(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var b := B.new()
	for i in 3:
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(0.85, 1.35)
		var r := rng.randf_range(0.24, 0.44)
		b.ellipsoid(Vector3(cos(a) * d, r * 0.38, sin(a) * d),
			Vector3(r, r * 0.72, r * 0.85), ROCHER, 7, 4,
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)),
			ROCHER_SOMBRE)
	for i in 2:
		var yaw := rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.10)
		b.box(Vector3(rng.randf_range(-0.7, 0.7), 0.05,
			rng.randf_range(0.45, 0.95)), Vector3(1.15, 0.07, 0.26),
			BOIS, basis)
	# Ossements croises devant le secret, cote -Z.
	for s in [-1.0, 1.0]:
		var a := Vector3(s * 0.42, 0.05, -0.78)
		var c := Vector3(-s * 0.42, 0.05, -0.30)
		b.tube(a, c, 0.035, 0.035, OS_COL, 5)
		b.ellipsoid(a, Vector3(0.07, 0.06, 0.07), OS_COL, 6, 4)
		b.ellipsoid(c, Vector3(0.07, 0.06, 0.07), OS_COL, 6, 4)
	return b.finish()
