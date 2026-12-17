extends Node3D
## Pirates : capture the flag naval, open world, bots. Tout est construit en code.

const Logic := preload("res://scripts/ctf/logic.gd")
const WORLD := 520.0
const TEAM_COLORS := [Color(0.49, 0.23, 0.93), Color(0.85, 0.22, 0.16)]
const TEAM_NAMES := ["Violets", "Rouges"]

var bases := [Vector2(-190, 0), Vector2(190, 0)]
var islands: Array = []  # {pos:Vector2, r:float}
var ships: Array = []
var balls: Array = []
var logic: RefCounted
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.42
var msg_label: Label
var score_label: Label
var flag_label: Label
var hp_bar: ProgressBar
var speed_label: Label
var minimap: Control
var end_panel: PanelContainer
var end_label: Label
var rng := RandomNumberGenerator.new()
var flag_nodes: Array = []
var sounds := {}
var time := 0.0

func mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = material
	mi.mesh = b
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 10
	c.material = material
	mi.mesh = c
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _ready() -> void:
	rng.seed = 20261217
	logic = Logic.new(bases)
	_build_environment()
	_build_ocean()
	_build_islands()
	_build_bases()
	for team in 2:
		for i in 3:
			_spawn_ship(team, team == 0 and i == 0)
	_build_hud()
	_setup_audio()
	_show_msg("Prends le drapeau rouge, ramène-le à ta base !")

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.32, 0.55)
	sky_mat.sky_horizon_color = Color(0.98, 0.72, 0.45)
	sky_mat.ground_bottom_color = Color(0.02, 0.14, 0.18)
	sky_mat.ground_horizon_color = Color(0.55, 0.55, 0.48)
	sky_mat.sun_angle_max = 12.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.72, 0.62)
	env.fog_density = 0.0016
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -52, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 1600.0
	add_child(cam)

func _build_ocean() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD * 2.6, WORLD * 2.6)
	plane.subdivide_width = 180
	plane.subdivide_depth = 180
	var sh := ShaderMaterial.new()
	sh.shader = load("res://shaders/water.gdshader")
	plane.material = sh
	mi.mesh = plane
	add_child(mi)

func _island(pos: Vector2, r: float, h: float, palms: int) -> void:
	islands.append({"pos": pos, "r": r})
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0, pos.y)
	add_child(root)
	var sand := mat(Color(0.86, 0.74, 0.50))
	var rock := mat(Color(0.42, 0.40, 0.38), 0.95)
	var grass := mat(Color(0.10, 0.42, 0.18))
	cyl(root, r * 0.82, r * 1.15, 2.2, Vector3(0, 0.2, 0), sand)
	var hill := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = r * 0.78
	sph.height = r * 1.56
	sph.radial_segments = 20
	sph.rings = 10
	sph.material = grass
	hill.mesh = sph
	hill.scale.y = h / (r * 0.78)
	hill.position.y = 0.4
	root.add_child(hill)
	for i in 5:
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(0.55, 0.95)
		var rock_mi := MeshInstance3D.new()
		var rs := SphereMesh.new()
		var rr := rng.randf_range(1.6, 3.6)
		rs.radius = rr
		rs.height = rr * 2.0
		rs.radial_segments = 7
		rs.rings = 5
		rs.material = rock
		rock_mi.mesh = rs
		rock_mi.position = Vector3(cos(a) * d, 0.2, sin(a) * d)
		rock_mi.scale.y = 0.65
		root.add_child(rock_mi)
	for i in palms:
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(0.25, 0.7)
		_palm(root, Vector3(cos(a) * d, h * 0.55, sin(a) * d))

func _palm(parent: Node3D, pos: Vector3) -> void:
	var trunk := mat(Color(0.45, 0.32, 0.20))
	var leaf := mat(Color(0.13, 0.52, 0.26))
	var lean := rng.randf_range(-0.22, 0.22)
	cyl(parent, 0.22, 0.38, 6.5, pos + Vector3(0, 3.2, 0), trunk, Vector3(lean, 0, lean))
	var top := pos + Vector3(lean * 6.0, 6.6, lean * 6.0)
	for i in 7:
		var a := TAU * i / 7.0
		box(parent, Vector3(0.5, 0.08, 3.6), top + Vector3(sin(a) * 1.6, 0.25, cos(a) * 1.6), leaf, Vector3(0.5, a, 0))

func _build_islands() -> void:
	_island(Vector2(0, -95), 34, 13, 9)
	_island(Vector2(0, 105), 28, 10, 7)
	_island(Vector2(-85, 85), 22, 8, 6)
	_island(Vector2(90, -80), 24, 9, 6)
	_island(Vector2(-95, -80), 18, 7, 5)
	_island(Vector2(95, 85), 18, 7, 5)
	_island(Vector2(0, 0), 15, 6, 4)
	_island(Vector2(-150, 120), 20, 8, 5)
	_island(Vector2(150, -125), 20, 8, 5)

func _build_bases() -> void:
	for team in 2:
		var b: Vector2 = bases[team]
		_island(b, 30, 9, 5)
		var root := Node3D.new()
		root.position = Vector3(b.x, 0, b.y)
		add_child(root)
		var stone := mat(Color(0.55, 0.52, 0.48), 0.95)
		var wood := mat(Color(0.38, 0.26, 0.16))
		cyl(root, 6.5, 7.5, 11, Vector3(0, 8, 0), stone)
		cyl(root, 7.6, 7.6, 1.6, Vector3(0, 14, 0), stone)
		var roof := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.2
		cone.bottom_radius = 8.4
		cone.height = 5.5
		cone.radial_segments = 12
		cone.material = mat(TEAM_COLORS[team].darkened(0.25))
		roof.mesh = cone
		roof.position.y = 17.5
		root.add_child(roof)
		for i in 4:
			var a := TAU * i / 4.0 + 0.4
			box(root, Vector3(1.4, 3.2, 1.4), Vector3(cos(a) * 7.0, 15.5, sin(a) * 7.0), wood)
		# Flag pole + waving flag (the capturable one is a separate node)
		cyl(root, 0.14, 0.14, 17, Vector3(10, 9, 0), wood)
		var flag := _make_flag(TEAM_COLORS[team], 4.6)
		flag.position = Vector3(b.x + 10, 16.2, b.y)
		add_child(flag)
		flag_nodes.append(flag)
		# Dock
		var dir := -1.0 if team == 0 else 1.0
		box(root, Vector3(26, 0.7, 5), Vector3(dir * -34.0, 1.0, 0), wood)

func _make_flag(color: Color, w: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, w * 0.62)
	plane.subdivide_width = 14
	plane.subdivide_depth = 6
	plane.orientation = PlaneMesh.FACE_Z
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled;\nuniform vec3 col : source_color;\nvoid vertex(){ VERTEX.z += sin(UV.x*9.0 - TIME*7.0) * 0.32 * UV.x; }\nvoid fragment(){ ALBEDO = col; ROUGHNESS = 0.85; }"
	m.shader = sh
	m.set_shader_parameter("col", color)
	plane.material = m
	mi.mesh = plane
	mi.position.x = w * 0.5
	var holder := MeshInstance3D.new()
	holder.add_child(mi)
	return holder

# Cache partage entre navires : geometries et materiaux construits une fois,
# pour limiter les draw calls (cible : moins de 60 MeshInstance par navire).
var _ship_cache := {}

func _ship_materials(team: int) -> Dictionary:
	if _ship_cache.has("mats_%d" % team):
		return _ship_cache["mats_%d" % team]
	var wood_sh := load("res://shaders/wood.gdshader")
	var hull_m := ShaderMaterial.new()
	hull_m.shader = wood_sh
	hull_m.set_shader_parameter("base_color", Color(0.34, 0.21, 0.12))
	hull_m.set_shader_parameter("dark_color", Color(0.18, 0.11, 0.06))
	hull_m.set_shader_parameter("stripe_color", TEAM_COLORS[team])
	hull_m.set_shader_parameter("plank_scale", Vector2(7.0, 11.0))
	hull_m.set_shader_parameter("use_bands", true)
	var deck_m := ShaderMaterial.new()
	deck_m.shader = wood_sh
	deck_m.set_shader_parameter("base_color", Color(0.55, 0.41, 0.26))
	deck_m.set_shader_parameter("dark_color", Color(0.36, 0.26, 0.16))
	deck_m.set_shader_parameter("plank_scale", Vector2(5.0, 9.0))
	var cabin_m := ShaderMaterial.new()
	cabin_m.shader = wood_sh
	cabin_m.set_shader_parameter("base_color", Color(0.40, 0.27, 0.16))
	cabin_m.set_shader_parameter("dark_color", Color(0.24, 0.15, 0.09))
	cabin_m.set_shader_parameter("plank_scale", Vector2(3.0, 6.0))
	var sail_m := ShaderMaterial.new()
	sail_m.shader = load("res://shaders/sail.gdshader")
	sail_m.set_shader_parameter("stripe_color", TEAM_COLORS[team])
	var window_m := StandardMaterial3D.new()
	window_m.albedo_color = Color(1.0, 0.72, 0.30)
	window_m.emission_enabled = true
	window_m.emission = Color(1.0, 0.62, 0.22)
	window_m.emission_energy_multiplier = 1.6
	var lantern_m := StandardMaterial3D.new()
	lantern_m.albedo_color = Color(1.0, 0.78, 0.38)
	lantern_m.emission_enabled = true
	lantern_m.emission = Color(1.0, 0.66, 0.25)
	lantern_m.emission_energy_multiplier = 2.2
	var mats := {
		"hull": hull_m, "deck": deck_m, "cabin": cabin_m, "sail": sail_m,
		"trim": mat(TEAM_COLORS[team], 0.55),
		"wood": mat(Color(0.42, 0.30, 0.18), 0.85),
		"dark": mat(Color(0.10, 0.10, 0.12), 0.45, 0.65),
		"gold": mat(Color(0.85, 0.62, 0.20), 0.35, 0.8),
		"rope": mat(Color(0.16, 0.13, 0.10), 0.95),
		"window": window_m, "lantern": lantern_m,
	}
	_ship_cache["mats_%d" % team] = mats
	return mats

func _add_grid(st: SurfaceTool, rows: Array, uvs: Array, cols: Array) -> void:
	# rows : grilles de Vector3, uvs et cols de meme forme (Vector2, Color).
	for i in rows.size() - 1:
		for j in rows[i].size() - 1:
			var idx := [[i, j], [i + 1, j + 1], [i + 1, j], [i, j], [i, j + 1], [i + 1, j + 1]]
			for k in idx:
				st.set_uv(uvs[k[0]][k[1]])
				st.set_color(cols[k[0]][k[1]])
				st.add_vertex(rows[k[0]][k[1]])

func _hull_sections() -> Array:
	# z, demi-largeur, hauteur du bastingage, hauteur de quille.
	# Proue vers -z relevee, poupe vers +z, tonture (sheer) marquee.
	return [
		[6.2, 1.95, 4.55, 1.15],
		[5.0, 2.35, 4.05, 0.15],
		[2.5, 2.55, 3.50, -0.50],
		[0.0, 2.60, 3.35, -0.70],
		[-2.5, 2.45, 3.50, -0.50],
		[-5.0, 1.90, 3.95, 0.35],
		[-6.8, 1.00, 4.55, 1.70],
		[-7.8, 0.14, 5.05, 3.30],
	]

func _hull_mesh() -> ArrayMesh:
	if _ship_cache.has("hull_mesh"):
		return _ship_cache["hull_mesh"]
	var sections := _hull_sections()
	var rows: Array = []
	var uvs: Array = []
	var cols: Array = []
	for si in sections.size():
		var s: Array = sections[si]
		var row: Array = []
		var urow: Array = []
		var crow: Array = []
		for j in 17:
			var t := -1.0 + j / 8.0
			var y: float = s[3] + (s[2] - s[3]) * pow(absf(t), 2.1)
			var x: float = t * s[1] * (1.0 - 0.10 * pow(absf(t), 6.0))
			row.append(Vector3(x, y, s[0]))
			urow.append(Vector2(si / float(sections.size() - 1), j / 16.0))
			crow.append(Color(clampf((y - s[3]) / maxf(0.01, s[2] - s[3]), 0.0, 1.0), 0, 0))
		rows.append(row)
		uvs.append(urow)
		cols.append(crow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_grid(st, rows, uvs, cols)
	# Tableau arriere (transom) : eventail sur la premiere section.
	var center := Vector3(0, 2.9, 6.2)
	for j in 16:
		for v in [center, rows[0][j], rows[0][j + 1]]:
			st.set_uv(Vector2(0.5 + v.x * 0.12, v.y * 0.12))
			st.set_color(Color(clampf((v.y - 1.15) / 3.4, 0.0, 1.0), 0, 0))
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["hull_mesh"] = mesh
	return mesh

func _deck_mesh() -> ArrayMesh:
	if _ship_cache.has("deck_mesh"):
		return _ship_cache["deck_mesh"]
	var sections := _hull_sections()
	var rows: Array = []
	var uvs: Array = []
	var cols: Array = []
	for si in sections.size() - 1:
		var s: Array = sections[si]
		var row: Array = []
		var urow: Array = []
		var crow: Array = []
		for j in 9:
			var t := -1.0 + j / 4.0
			# Pont 0.55 sous le bastingage : le bord forme le pavois.
			var y: float = s[2] - 0.55 + 0.10 * (1.0 - t * t)
			row.append(Vector3(t * s[1] * 0.97, y, s[0]))
			urow.append(Vector2(j / 8.0, si / float(sections.size() - 2)))
			crow.append(Color(1, 1, 1))
		rows.append(row)
		uvs.append(urow)
		cols.append(crow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_grid(st, rows, uvs, cols)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["deck_mesh"] = mesh
	return mesh

func _rail_mesh() -> ArrayMesh:
	if _ship_cache.has("rail_mesh"):
		return _ship_cache["rail_mesh"]
	var sections := _hull_sections()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var rows: Array = []
		var uvs: Array = []
		var cols: Array = []
		for si in sections.size():
			var s: Array = sections[si]
			rows.append([
				Vector3(side * s[1] * 0.90, s[2] + 0.07, s[0]),
				Vector3(side * (s[1] * 0.90 - 0.34), s[2] + 0.07, s[0]),
			])
			uvs.append([Vector2(si, 0), Vector2(si, 1)])
			cols.append([Color(1, 1, 1), Color(1, 1, 1)])
		_add_grid(st, rows, uvs, cols)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["rail_mesh"] = mesh
	return mesh

func _rigging_mesh() -> ArrayMesh:
	if _ship_cache.has("rigging_mesh"):
		return _ship_cache["rigging_mesh"]
	# Tous les cordages en une seule geometrie : haubans, etais, drisses.
	var fore_top := Vector3(0, 12.9, -3.4)
	var main_top := Vector3(0, 15.2, 0.1)
	var miz_top := Vector3(0, 11.4, 3.3)
	var sprit_tip := Vector3(0, 6.9, -11.0)
	var segs: Array = [
		[sprit_tip, fore_top], [fore_top, main_top], [main_top, miz_top],
		[miz_top, Vector3(0, 5.9, 6.3)],
		[sprit_tip, Vector3(0, 9.6, -3.4)],
		[Vector3(-2.9, 12.2, 0.1), Vector3(-2.5, 3.6, 0.9)],
		[Vector3(2.9, 12.2, 0.1), Vector3(2.5, 3.6, 0.9)],
	]
	for cfg in [[fore_top, -3.4], [main_top, 0.1], [miz_top, 3.3]]:
		var top: Vector3 = cfg[0]
		var mz: float = cfg[1]
		for side in [-1.0, 1.0]:
			segs.append([top, Vector3(side * 2.45, 3.7, mz - 1.15)])
			segs.append([top, Vector3(side * 2.45, 3.7, mz + 1.15)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var dir := (b - a).normalized()
		var side_v := dir.cross(Vector3.UP)
		if side_v.length() < 0.1:
			side_v = dir.cross(Vector3.RIGHT)
		side_v = side_v.normalized() * 0.035
		var up_v := dir.cross(side_v).normalized() * 0.035
		var ca := [a + side_v, a + up_v, a - side_v, a - up_v]
		var cb := [b + side_v, b + up_v, b - side_v, b - up_v]
		for j in 4:
			var j2 := (j + 1) % 4
			for v in [ca[j], cb[j], cb[j2], ca[j], cb[j2], ca[j2]]:
				st.set_uv(Vector2.ZERO)
				st.set_color(Color(1, 1, 1))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["rigging_mesh"] = mesh
	return mesh

func _shared_mesh(key: String, make: Callable) -> Mesh:
	if not _ship_cache.has(key):
		_ship_cache[key] = make.call()
	return _ship_cache[key]

func _beam(parent: Node3D, a: Vector3, b: Vector3, r1: float, r2: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r2
	c.bottom_radius = r1
	c.height = a.distance_to(b)
	c.radial_segments = 8
	c.material = material
	mi.mesh = c
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	mi.basis = Basis(Quaternion(Vector3.UP, dir))
	parent.add_child(mi)
	return mi

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _build_ship_mesh(team: int) -> Node3D:
	var root := Node3D.new()
	var m := _ship_materials(team)
	# Coque courbee par sections, pont en planches, lisse de pavois.
	_part(root, _hull_mesh(), Vector3.ZERO, m.hull)
	_part(root, _deck_mesh(), Vector3.ZERO, m.deck)
	_part(root, _rail_mesh(), Vector3.ZERO, m.trim)
	# Chateau arriere : cabine, toit aux couleurs, fenetres eclairees.
	box(root, Vector3(3.5, 2.0, 2.7), Vector3(0, 4.62, 4.75), m.cabin)
	box(root, Vector3(3.85, 0.32, 3.0), Vector3(0, 5.78, 4.75), m.trim)
	box(root, Vector3(2.7, 0.85, 0.10), Vector3(0, 4.85, 6.13), m.window)
	for side in [-1.0, 1.0]:
		box(root, Vector3(0.10, 0.70, 1.7), Vector3(side * 1.78, 4.85, 4.75), m.window)
	# Lanternes de poupe (emissives, pas de lumiere dynamique par navire).
	var lantern_mesh := _shared_mesh("lantern", func() -> Mesh:
		var s := SphereMesh.new()
		s.radius = 0.30
		s.height = 0.72
		s.radial_segments = 10
		s.rings = 6
		return s)
	for lx in [-1.55, 0.0, 1.55]:
		_part(root, lantern_mesh, Vector3(lx, 5.55, 6.35), m.lantern)
		cyl(root, 0.05, 0.05, 0.5, Vector3(lx, 6.05, 6.28), m.dark)
	# Proue : beaupre, figure de proue doree simple.
	_beam(root, Vector3(0, 4.45, -7.1), Vector3(0, 6.9, -11.0), 0.17, 0.09, m.wood)
	var figure_mesh := _shared_mesh("figure", func() -> Mesh:
		var s := SphereMesh.new()
		s.radius = 0.42
		s.height = 0.84
		s.radial_segments = 10
		s.rings = 6
		return s)
	_part(root, figure_mesh, Vector3(0, 4.55, -7.55), m.gold, Vector3(0.7, 0, 0), Vector3(0.75, 1.5, 0.75))
	var beak_mesh := _shared_mesh("beak", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.02
		c.bottom_radius = 0.20
		c.height = 1.15
		c.radial_segments = 8
		return c)
	_part(root, beak_mesh, Vector3(0, 5.05, -8.15), m.gold, Vector3(-1.15, 0, 0))
	# Canons sur affuts, sabords sombres, 3 par bord (aligne sur _fire).
	var barrel_mesh := _shared_mesh("cannon_barrel", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.15
		c.bottom_radius = 0.23
		c.height = 2.0
		c.radial_segments = 10
		return c)
	var carriage_mesh := _shared_mesh("cannon_carriage", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.95, 0.48, 0.72)
		return b)
	var port_mesh := _shared_mesh("gunport", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.10, 0.66, 0.66)
		return b)
	for side in [-1.0, 1.0]:
		for i in 3:
			var gz := -2.6 + i * 2.6
			_part(root, port_mesh, Vector3(side * 2.52, 3.02, gz), m.dark)
			_part(root, carriage_mesh, Vector3(side * 1.95, 3.02, gz), m.wood)
			_part(root, barrel_mesh, Vector3(side * 2.45, 3.38, gz), m.dark, Vector3(0, 0, side * PI / 2.0))
	# Tonneaux, caisses et boulets sur le pont.
	var cask_mesh := _shared_mesh("cask", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.34
		c.bottom_radius = 0.34
		c.height = 0.95
		c.radial_segments = 12
		return c)
	_part(root, cask_mesh, Vector3(-1.35, 3.35, -5.15), m.cabin, Vector3.ZERO, Vector3(1.18, 1.0, 1.18))
	_part(root, cask_mesh, Vector3(1.45, 3.28, 2.15), m.cabin, Vector3.ZERO, Vector3(1.18, 1.0, 1.18))
	var crate_mesh := _shared_mesh("crate", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.95, 0.95, 0.95)
		return b)
	_part(root, crate_mesh, Vector3(1.35, 3.32, -5.3), m.deck, Vector3(0, 0.4, 0))
	_part(root, crate_mesh, Vector3(-1.5, 3.25, 1.9), m.deck, Vector3(0, -0.3, 0))
	_part(root, figure_mesh, Vector3(-1.15, 3.05, -1.25), m.dark, Vector3.ZERO, Vector3(1.5, 0.72, 1.5))
	# Trois mats, vergues et voiles (shader toile, embleme d'equipe).
	# mz, base y, sommet y, voiles [largeur, hauteur, centre y]
	var masts := [
		[-3.4, 3.1, 13.1, [[5.6, 3.6, 7.55], [4.3, 2.7, 11.35]]],
		[0.1, 2.85, 15.4, [[6.4, 4.2, 7.95], [5.0, 3.1, 12.35]]],
		[3.3, 3.5, 11.6, [[4.2, 3.1, 8.35]]],
	]
	for cfg in masts:
		var mz: float = cfg[0]
		var base_y: float = cfg[1]
		var top_y: float = cfg[2]
		cyl(root, 0.13, 0.27, top_y - base_y, Vector3(0, (base_y + top_y) * 0.5, mz), m.wood)
		for sail_cfg in cfg[3]:
			var sw: float = sail_cfg[0]
			var sh_h: float = sail_cfg[1]
			var cy: float = sail_cfg[2]
			cyl(root, 0.075, 0.075, sw + 0.9, Vector3(0, cy + sh_h * 0.5, mz), m.wood, Vector3(0, 0, PI / 2))
			var sail := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(sw, sh_h)
			plane.subdivide_width = 14
			plane.subdivide_depth = 10
			plane.orientation = PlaneMesh.FACE_Z
			plane.material = m.sail
			sail.mesh = plane
			sail.position = Vector3(0, cy, mz + 0.22)
			root.add_child(sail)
	# Hune du grand mat.
	cyl(root, 0.85, 0.65, 0.22, Vector3(0, 10.55, 0.1), m.wood)
	# Greement complet en une seule geometrie.
	_part(root, _rigging_mesh(), Vector3.ZERO, m.rope)
	# Fanion d'equipe au grand mat.
	var pen := _make_flag(TEAM_COLORS[team], 2.7)
	pen.position = Vector3(0, 15.75, 0.1)
	root.add_child(pen)
	# Sillage.
	var wake := GPUParticles3D.new()
	wake.amount = 42
	wake.lifetime = 1.6
	wake.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 32.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0, -1.5, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.6
	pm.color = Color(0.92, 0.97, 0.96, 0.28)
	wake.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(0.92, 0.97, 0.96, 0.26)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	wake.draw_pass_1 = quad
	wake.position = Vector3(0, 0.5, 6.4)
	root.add_child(wake)
	return root

func _spawn_ship(team: int, is_player: bool) -> void:
	var node := _build_ship_mesh(team)
	add_child(node)
	var idx := ships.size()
	var ship := {
		"id": idx, "team": team, "player": is_player, "node": node,
		"pos": Vector2.ZERO, "heading": 0.0, "speed": 0.0, "hp": 100.0,
		"cooldown": 0.0, "respawn": 0.0, "sinking": 0.0, "skill": rng.randf_range(0.75, 1.05),
		"wander": rng.randf() * TAU,
	}
	ships.append(ship)
	_reset_ship(ship)

func _reset_ship(ship: Dictionary) -> void:
	var b: Vector2 = bases[ship.team]
	var slot := float(ship.id % 3) - 1.0
	ship.pos = b + Vector2((42.0 if ship.team == 0 else -42.0), slot * 22.0)
	ship.heading = PI / 2 if ship.team == 0 else -PI / 2
	ship.speed = 0.0
	ship.hp = 100.0
	ship.sinking = 0.0
	ship.respawn = 0.0
	(ship.node as Node3D).visible = true

func _setup_audio() -> void:
	# Vrais fichiers audio du repo d'origine (assets/music, assets/sounds).
	# Le procédural ne reste que pour splash, bell et hit, sans équivalent réel.
	sounds["cannon"] = load("res://assets/sounds/player/shoot.mp3")
	sounds["reload"] = load("res://assets/sounds/player/reload.mp3")
	sounds["ui_open"] = load("res://assets/sounds/ui/open.mp3")
	sounds["ui_switch"] = load("res://assets/sounds/ui/switch.mp3")
	for n in ["splash", "bell", "hit"]:
		sounds[n] = _synth(n)
	# Musique : les 4 pistes d'origine en rotation, Caribbean Tidewatch d'abord
	# (piste de jour dans l'ancien MusicManager).
	var tracks := [
		"res://assets/music/Caribbean Tidewatch.mp3",
		"res://assets/music/Tide of Lanterns.mp3",
		"res://assets/music/Harbor Lantern Glow.mp3",
		"res://assets/music/Tide of Quiet Sails.mp3",
	]
	var music := AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = -15.0
	add_child(music)
	var idx := [0]
	var play_next := func() -> void:
		music.stream = load(tracks[idx[0] % tracks.size()])
		idx[0] += 1
		music.play()
	music.finished.connect(play_next)
	play_next.call()
	# Ambiance mer d'origine, en boucle (volumes repris de l'AmbianceManager).
	for cfg in [["res://assets/sounds/ambiance/waves.mp3", -15.0], ["res://assets/sounds/ambiance/wind.mp3", -25.0]]:
		var amb := AudioStreamPlayer.new()
		var stream: AudioStreamMP3 = load(cfg[0])
		if stream:
			stream.loop = true
		amb.stream = stream
		amb.bus = "SFX"
		amb.volume_db = cfg[1]
		add_child(amb)
		amb.play()

func _synth(kind: String) -> AudioStreamWAV:
	# Procédural, seulement pour les sons sans fichier d'origine : splash, bell, hit.
	var sr := 22050
	var dur: float = {"cannon": 0.7, "splash": 0.5, "bell": 1.2, "hit": 0.3}[kind]
	var frames := int(sr * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var lp := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in frames:
		var t := float(i) / sr
		var v := 0.0
		match kind:
			"cannon":
				lp += 0.08 * (r.randf_range(-1.0, 1.0) - lp)
				v = (lp * 2.2 + sin(TAU * (90.0 - 60.0 * t) * t) * 0.7) * exp(-t * 7.0)
			"splash":
				lp += 0.35 * (r.randf_range(-1.0, 1.0) - lp)
				v = lp * 1.4 * exp(-t * 6.0) * minf(1.0, t * 30.0)
			"bell":
				v = (sin(TAU * 880.0 * t) * 0.5 + sin(TAU * 1320.0 * t) * 0.25) * exp(-t * 3.0)
			"hit":
				v = (r.randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 180.0 * t) * 0.5) * exp(-t * 18.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.data = data
	return stream

func _play(name: String, pos: Vector3, vol := -6.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[name]
	p.position = pos
	p.volume_db = vol
	p.bus = "SFX"
	p.max_distance = 320.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _play_ui(name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = sounds[name]
	p.bus = "SFX"
	p.volume_db = -5.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _show_msg(t: String) -> void:
	if msg_label:
		msg_label.text = t
		msg_label.modulate.a = 1.0

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-220, 12)
	top.custom_minimum_size = Vector2(440, 0)
	layer.add_child(top)
	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 30)
	top.add_child(score_label)
	flag_label = Label.new()
	flag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flag_label.add_theme_font_size_override("font_size", 16)
	top.add_child(flag_label)
	msg_label = Label.new()
	msg_label.set_anchors_preset(Control.PRESET_CENTER)
	msg_label.position = Vector2(-400, -190)
	msg_label.custom_minimum_size = Vector2(800, 60)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.add_theme_font_size_override("font_size", 30)
	layer.add_child(msg_label)
	var help := Label.new()
	help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	help.position = Vector2(-430, -58)
	help.custom_minimum_size = Vector2(860, 50)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 15)
	help.text = "ZQSD / flèches : naviguer · Maj : pleine voile · A / E : bordée bâbord / tribord · souris maintenue : caméra · R : recommencer\nDrapeau ennemi > ta base. Premier équipage à 3 captures."
	layer.add_child(help)
	hp_bar = ProgressBar.new()
	hp_bar.min_value = 0
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.show_percentage = false
	hp_bar.position = Vector2(18, -52)
	hp_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_bar.custom_minimum_size = Vector2(240, 16)
	hp_bar.size = Vector2(240, 16)
	layer.add_child(hp_bar)
	speed_label = Label.new()
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	speed_label.position = Vector2(18, -84)
	speed_label.add_theme_font_size_override("font_size", 16)
	layer.add_child(speed_label)
	minimap = Control.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.position = Vector2(-192, 14)
	minimap.custom_minimum_size = Vector2(178, 178)
	minimap.size = Vector2(178, 178)
	minimap.draw.connect(_draw_minimap)
	layer.add_child(minimap)
	end_panel = PanelContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_CENTER)
	end_panel.position = Vector2(-260, -110)
	end_panel.custom_minimum_size = Vector2(520, 220)
	end_panel.visible = false
	layer.add_child(end_panel)
	var vb := VBoxContainer.new()
	end_panel.add_child(vb)
	end_label = Label.new()
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.add_theme_font_size_override("font_size", 38)
	vb.add_child(end_label)
	var btn := Button.new()
	btn.text = "Reprendre la mer"
	btn.add_theme_font_size_override("font_size", 22)
	btn.pressed.connect(_restart)
	vb.add_child(btn)

func _draw_minimap() -> void:
	var c := minimap.size / 2
	var scale_f := minimap.size.x / (WORLD * 1.05)
	minimap.draw_circle(c, c.x, Color(0.02, 0.13, 0.17, 0.82))
	minimap.draw_arc(c, c.x - 1, 0, TAU, 48, Color(0.79, 0.66, 0.42), 2.0)
	for isl in islands:
		minimap.draw_circle(c + isl.pos * scale_f, maxf(2.0, isl.r * scale_f), Color(0.76, 0.64, 0.42))
	for team in 2:
		minimap.draw_circle(c + bases[team] * scale_f, 6, TEAM_COLORS[team])
	for ship in ships:
		if ship.sinking > 0.0:
			continue
		var col: Color = TEAM_COLORS[ship.team]
		if ship.player:
			minimap.draw_circle(c + ship.pos * scale_f, 5, Color.WHITE)
		minimap.draw_circle(c + ship.pos * scale_f, 3.4, col)

func _restart() -> void:
	logic = Logic.new(bases)
	for ship in ships:
		_reset_ship(ship)
	for b in balls:
		(b.node as Node).queue_free()
	balls.clear()
	end_panel.visible = false
	_play_ui("ui_open")
	_show_msg("Nouvelle bataille !")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cam_yaw -= event.relative.x * 0.005
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.004, 0.12, 1.15)
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_restart()

func _fire(ship: Dictionary, side: float) -> void:
	if ship.cooldown > 0.0 or ship.sinking > 0.0:
		return
	ship.cooldown = 1.5
	var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
	var right := Vector2(-fwd.y, fwd.x)
	for i in 3:
		var origin: Vector2 = ship.pos + right * side * 4.0 + fwd * (-2.6 + i * 2.6)
		var node := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.42
		sph.height = 0.84
		sph.material = mat(Color(0.08, 0.08, 0.09), 0.45, 0.7)
		node.mesh = sph
		node.position = Vector3(origin.x, 3.0, origin.y)
		add_child(node)
		var vel: Vector2 = right * side * 46.0 + fwd * ship.speed * 0.6
		balls.append({"node": node, "vel": Vector3(vel.x, 9.5, vel.y), "team": ship.team, "life": 3.2})
	_play("cannon", Vector3(ship.pos.x, 3, ship.pos.y), -4.0)
	if ship.player:
		var at := Vector3(ship.pos.x, 3, ship.pos.y)
		get_tree().create_timer(0.9).timeout.connect(func() -> void: _play("reload", at, -10.0))
	_burst(Vector3(ship.pos.x, 3.2, ship.pos.y) + Vector3(right.x, 0, right.y) * side * 5.0, Color(1.0, 0.72, 0.35), 14, 6.0)

func _burst(pos: Vector3, color: Color, amount: int, speed: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.92
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 65.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color = color
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = color
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	p.draw_pass_1 = quad
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)

func _damage(ship: Dictionary, amount: float, at: Vector3) -> void:
	if ship.sinking > 0.0:
		return
	ship.hp -= amount
	_burst(at, Color(0.95, 0.55, 0.25), 16, 8.0)
	_play("hit", at, -8.0)
	if ship.hp <= 0.0:
		ship.sinking = 0.001
		ship.respawn = 4.0
		if logic.drop_flag(ship.id, ship.pos):
			_show_msg("Le drapeau %s est à la mer !" % TEAM_NAMES[1 - ship.team].to_lower())
		_show_msg("%s coule un navire !" % ("Tu coules" if ship.team == 1 else "L'ennemi coule"))

func _bot_target(ship: Dictionary) -> Vector2:
	var team: int = ship.team
	var enemy_flag: Dictionary = logic.flags[1 - team]
	var own_flag: Dictionary = logic.flags[team]
	if enemy_flag.carrier == ship.id:
		return bases[team] + Vector2(42.0 if team == 0 else -42.0, 0)
	if own_flag.carrier != -1:
		# Chase the thief
		return ships[own_flag.carrier].pos
	if own_flag.dropped and ship.id % 3 == 1:
		return own_flag.pos
	if enemy_flag.carrier != -1:
		return ships[enemy_flag.carrier].pos  # escort
	# Attackers go for flag, one defender loiters near base
	if ship.id % 3 == 2:
		var home: Vector2 = bases[team] + Vector2(55.0 if team == 0 else -55.0, sin(time * 0.25 + ship.id) * 55.0)
		return home
	return enemy_flag.pos + Vector2(14.0 if team == 0 else -14.0, 0)

func _steer(ship: Dictionary, target: Vector2, dt: float, max_speed: float) -> void:
	var to: Vector2 = target - ship.pos
	# Island avoidance
	for isl in islands:
		var d: Vector2 = ship.pos - isl.pos
		var dist := d.length()
		if dist < isl.r + 26.0 and dist > 0.1:
			to += d.normalized() * (isl.r + 26.0 - dist) * 3.2
	var desired := atan2(to.x, -to.y)
	var diff := Logic.angle_diff(desired, ship.heading)
	ship.heading += clampf(diff, -0.85 * dt, 0.85 * dt)
	var throttle := clampf(1.0 - absf(diff) * 0.55, 0.25, 1.0)
	ship.speed = move_toward(ship.speed, max_speed * throttle, 7.0 * dt)

func _process(dt: float) -> void:
	time += dt
	if msg_label and msg_label.modulate.a > 0.0:
		msg_label.modulate.a = maxf(0.0, msg_label.modulate.a - dt * 0.22)
	var player: Dictionary = ships[0]
	for ship in ships:
		ship.cooldown = maxf(0.0, ship.cooldown - dt)
		if ship.sinking > 0.0:
			ship.sinking += dt
			ship.respawn -= dt
			var n := ship.node as Node3D
			n.position.y = -ship.sinking * 2.4
			n.rotation.z = ship.sinking * 0.22
			if ship.respawn <= 0.0:
				n.rotation.z = 0.0
				_reset_ship(ship)
			continue
		if ship.player:
			var turn := 0.0
			if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT): turn -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): turn += 1.0
			ship.heading += turn * 0.95 * dt * clampf(absf(ship.speed) / 9.0 + 0.35, 0.35, 1.0)
			var target_speed := 0.0
			if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
				target_speed = 27.0 if Input.is_key_pressed(KEY_SHIFT) else 19.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				target_speed = -6.0
			ship.speed = move_toward(ship.speed, target_speed, 6.5 * dt)
			if Input.is_key_pressed(KEY_A): _fire(ship, -1.0)
			if Input.is_key_pressed(KEY_E): _fire(ship, 1.0)
		else:
			_steer(ship, _bot_target(ship), dt, 20.5 * ship.skill)
			# Fire when an enemy is abeam
			var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
			var right := Vector2(-fwd.y, fwd.x)
			for other in ships:
				if other.team == ship.team or other.sinking > 0.0:
					continue
				var rel: Vector2 = other.pos - ship.pos
				var dist := rel.length()
				if dist < 62.0 and dist > 12.0:
					var side_dot := rel.normalized().dot(right)
					if absf(side_dot) > 0.72 and rng.randf() < dt * 1.6 * ship.skill:
						_fire(ship, signf(side_dot))
		var fwd2 := Vector2(sin(ship.heading), -cos(ship.heading))
		ship.pos += fwd2 * ship.speed * dt
		ship.pos.x = clampf(ship.pos.x, -WORLD, WORLD)
		ship.pos.y = clampf(ship.pos.y, -WORLD, WORLD)
		for isl in islands:
			var d: Vector2 = ship.pos - isl.pos
			var min_d: float = isl.r + 5.0
			if d.length() < min_d and d.length() > 0.01:
				ship.pos = isl.pos + d.normalized() * min_d
				ship.speed *= 0.55
		# CTF interactions
		for home in 2:
			var f: Dictionary = logic.flags[home]
			if f.carrier == -1 and ship.pos.distance_to(f.pos) < 17.0:
				var ev: String = logic.touch_flag(ship.id, ship.team)
				if ev == "pickup":
					_show_msg("%s %s le drapeau %s !" % ["Tu prends" if ship.player else TEAM_NAMES[ship.team] + " prennent", "", TEAM_NAMES[home].to_lower()])
					_play("bell", Vector3(ship.pos.x, 6, ship.pos.y), -5.0)
					if ship.player:
						_play_ui("ui_switch")
				elif ev == "return":
					_show_msg("Drapeau %s rendu à sa base." % TEAM_NAMES[home].to_lower())
		if ship.pos.distance_to(bases[ship.team]) < 46.0 and logic.try_score(ship.id, ship.team):
			_show_msg("Capture pour les %s ! %d : %d" % [TEAM_NAMES[ship.team].to_lower(), logic.score[0], logic.score[1]])
			_play("bell", Vector3(ship.pos.x, 8, ship.pos.y), -2.0)
			_burst(Vector3(bases[ship.team].x, 14, bases[ship.team].y), TEAM_COLORS[ship.team], 60, 13.0)
			if logic.winner != -1:
				end_label.text = "Victoire des %s !" % TEAM_NAMES[logic.winner].to_lower()
				end_panel.visible = true
				_play_ui("ui_open")
		# Sync node, bobbing on waves
		var node := ship.node as Node3D
		var bob := sin(time * 1.25 + ship.pos.x * 0.05) * 0.32 + sin(time * 0.95 + ship.pos.y * 0.06) * 0.26
		node.position = Vector3(ship.pos.x, bob, ship.pos.y)
		node.rotation = Vector3(sin(time * 0.9 + ship.id) * 0.022, -ship.heading, sin(time * 0.75 + ship.id * 2.0) * 0.035 - clampf(ship.speed, 0, 27) * 0.0016)
	# Cannonballs
	for i in range(balls.size() - 1, -1, -1):
		var b: Dictionary = balls[i]
		b.life -= dt
		b.vel.y -= 22.0 * dt
		var node := b.node as MeshInstance3D
		node.position += b.vel * dt
		var dead: bool = b.life <= 0.0
		if node.position.y < 0.2:
			_burst(node.position + Vector3(0, 0.6, 0), Color(0.85, 0.95, 0.97), 12, 6.5)
			_play("splash", node.position, -12.0)
			dead = true
		if not dead:
			for ship in ships:
				if ship.team == b.team or ship.sinking > 0.0:
					continue
				var sp := Vector2(node.position.x, node.position.z)
				if sp.distance_to(ship.pos) < 6.4 and node.position.y < 8.0:
					_damage(ship, 17.0, node.position)
					dead = true
					break
		if dead:
			node.queue_free()
			balls.remove_at(i)
	# Flag visuals follow carriers
	for home in 2:
		var f: Dictionary = logic.flags[home]
		var node := flag_nodes[home] as Node3D
		if f.carrier != -1:
			var c: Dictionary = ships[f.carrier]
			node.position = Vector3(c.pos.x, 15.6, c.pos.y)
			f.pos = c.pos
		else:
			node.position = Vector3(f.pos.x + (10.0 if not f.dropped else 0.0), 16.2 if not f.dropped else 3.4, f.pos.y)
	# Camera chase
	var pfwd := Vector2(sin(player.heading), -cos(player.heading))
	var desired_yaw := atan2(-pfwd.x, pfwd.y)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cam_yaw = lerp_angle(cam_yaw, desired_yaw, dt * 1.4)
	var dist := 46.0
	var cam_pos := Vector3(player.pos.x, 0, player.pos.y) + Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * dist + Vector3(0, 7, 0)
	cam.position = cam.position.lerp(cam_pos, clampf(dt * 4.5, 0.0, 1.0)) if time > 0.1 else cam_pos
	cam.look_at(Vector3(player.pos.x, 6, player.pos.y) + Vector3(pfwd.x, 0, pfwd.y) * 14.0, Vector3.UP)
	# HUD
	score_label.text = "VIOLETS  %d : %d  ROUGES" % [logic.score[0], logic.score[1]]
	var parts: Array = []
	for home in 2:
		var f: Dictionary = logic.flags[home]
		var st := "à la base" if f.carrier == -1 and not f.dropped else ("à la mer" if f.dropped else "porté")
		parts.append("Drapeau %s : %s" % [TEAM_NAMES[home].to_lower(), st])
	flag_label.text = " · ".join(parts)
	hp_bar.value = maxf(0.0, player.hp)
	speed_label.text = "Coque %d %% · %.0f nœuds" % [int(maxf(0.0, player.hp)), absf(player.speed) * 0.9]
	minimap.queue_redraw()
