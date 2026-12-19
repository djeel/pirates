extends Node3D
## Mer vivante et secrets d'iles, au service du butin.
##
## Mouettes en cercles au-dessus des grandes iles : indice visuel
## lisible de loin, une ile a mouettes est une ile qui vaut le
## detour. Bancs de poissons sous l'eau claire pres des rivages,
## poissons qui sautent pres des coques, tortues lentes en pleine
## eau. Cinq recoins d'iles cachent un mini-butin secondaire
## (crane dore, gemme, bouteille, calice, perle noire) : glint
## dore, ramassage a la touche F, transport un par un, livraison
## au fort violet contre de l'or. Perdu si le porteur meurt,
## reapparition a son recoin apres livraison.
##
## Perf : mouettes et poissons en MultiMesh (3 + 2 draw calls),
## animation d'ailes et de queue dans le shader, trajectoires
## CPU sur au plus 25 + 96 + 12 instances. Aucune ombre portee,
## aucune lumiere ajoutee. Qualite basse : instances visibles
## reduites, secrets inchanges car gameplay.
##
## Hooks dans le reste du jeu, documentes dans docs/MER-VIVANTE.md :
## main.gd cree le module et appelle setup, set_quality et
## reset_match. fps.gd demande prompt_text et try_pickup.
## Integration butin : ecouter secret_delivered(kind, value,
## total) ou lire gold_secrets, aucun couplage inverse.

signal secret_picked(kind: String, value: int)
signal secret_delivered(kind: String, value: int, total_gold: int)

const Assets := preload("res://scripts/ctf/assets_mer.gd")
const SHADER := preload("res://shaders/mer_vivante.gdshader")

const SECRET_DEFS := [
	{"kind": "crane_dore", "label": "Crâne doré", "value": 150,
		"island": Vector2(0, -95), "angle": 2.35, "frac": 0.62},
	{"kind": "gemme", "label": "Gemme violette", "value": 120,
		"island": Vector2(0, 105), "angle": -0.85, "frac": 0.58},
	{"kind": "bouteille", "label": "Bouteille scellée", "value": 80,
		"island": Vector2(-85, 85), "angle": 0.65, "frac": 0.66},
	{"kind": "calice", "label": "Calice d'argent", "value": 100,
		"island": Vector2(90, -80), "angle": 3.65, "frac": 0.60},
	{"kind": "perle_noire", "label": "Perle noire", "value": 180,
		"island": Vector2(150, -125), "angle": -2.15, "frac": 0.55},
]
const GULL_MAX := 25
const FISH_MAX := 96
const JUMP_MAX := 12
const COUNTS := {
	"basse": {"gulls": 5, "fish": 24, "jump": 4, "turtles": 1},
	"normale": {"gulls": 15, "fish": 64, "jump": 8, "turtles": 2},
	"haute": {"gulls": 25, "fish": 96, "jump": 12, "turtles": 2},
}
const PICKUP_DIST := 2.9
const DELIVER_DIST := 40.0
const RESPAWN_SECONDS := 150.0

var m: Node3D  # main.gd
var quality := "normale"
var time := 0.0
var rng := RandomNumberGenerator.new()

var secrets: Array = []
var carried: Dictionary = {}
var gold_secrets := 0
var delivered_count := 0

var flocks: Array = []
var gull_mmi: Array = []
var gull_params: Array = []  # par instance, ordre round-robin
var schools: Array = []
var fish_mmi: MultiMeshInstance3D
var fish_params: Array = []
var jump_mmi: MultiMeshInstance3D
var jumpers: Array = []
var turtles: Array = []

var chip_label: Label
var cry_timer := 3.0
var ping_timer := 0.0
var audio_pool: Array = []
var sfx_player: AudioStreamPlayer
var snd_cry: AudioStreamWAV
var snd_cry2: AudioStreamWAV
var snd_ping: AudioStreamWAV
var snd_coin: AudioStreamWAV
var snd_deliver: AudioStreamWAV


func setup(main_node: Node3D) -> void:
	m = main_node
	rng.seed = 20261219
	name = "MerVivante"
	_build_gulls()
	_build_fish()
	_build_turtles()
	_build_secrets()
	_build_hud()
	_build_audio()
	set_quality(String(m.quality_name))


# ------------------------------------------------------------------
# Construction
# ------------------------------------------------------------------
func _big_islands() -> Array:
	var out: Array = []
	for isl in m.islands:
		if not isl.has("cfg") or float(isl.r) < 15.0:
			continue
		if isl.pos == m.bases[0] or isl.pos == m.bases[1]:
			continue
		out.append(isl)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.r) > float(b.r))
	return out


func _shader_mat(flap: float, wiggle: float, phase: float,
		brighten := 1.0) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.set_shader_parameter("flap_amp", flap)
	sm.set_shader_parameter("wiggle_amp", wiggle)
	sm.set_shader_parameter("phase", phase)
	sm.set_shader_parameter("brighten", brighten)
	return sm


func _multimesh(mesh: Mesh, material: Material, count: int,
		node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Les instances couvrent toute la carte : pas de culling par
	# AABB du mesh unitaire, sinon disparition selon la camera.
	mmi.custom_aabb = AABB(Vector3(-280, -10, -280), Vector3(560, 90, 560))
	add_child(mmi)
	return mmi


func _build_gulls() -> void:
	var islands := _big_islands()
	for i in mini(5, islands.size()):
		var isl: Dictionary = islands[i]
		flocks.append({
			"center": Vector3(isl.pos.x, float(isl.h) + 10.5, isl.pos.y),
			"radius": float(isl.r) * 0.62,
			"speed": rng.randf_range(0.10, 0.15) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf_range(0.0, TAU),
		})
	# Trois groupes MultiMesh, phases de battement decalees.
	var mesh := Assets.gull_mesh()
	var per_group := [9, 8, 8]
	for g in 3:
		gull_mmi.append(_multimesh(mesh,
			_shader_mat(0.55, 0.0, float(g) * 2.1), per_group[g],
			"Mouettes_%d" % g))
	# Parametres en round-robin sur les volées : le prefixe visible
	# en qualite basse garde une mouette par ile.
	for i in GULL_MAX:
		gull_params.append({
			"flock": i % flocks.size(),
			"group": i % 3,
			"slot": i / 3,
			"angle": rng.randf_range(0.0, TAU),
			"radius_mul": rng.randf_range(0.60, 1.05),
			"height": rng.randf_range(-3.5, 4.5),
			"speed_mul": rng.randf_range(0.9, 1.12),
			"scale": rng.randf_range(1.0, 1.28),
			"bob_phase": rng.randf_range(0.0, TAU),
		})


func _build_fish() -> void:
	var islands := _big_islands()
	var spots := [0, 1, 3, 4]
	for s in spots.size():
		var isl: Dictionary = islands[mini(spots[s], islands.size() - 1)]
		var dir := Vector2(cos(1.1 + float(s) * 1.7),
			sin(1.1 + float(s) * 1.7))
		var center: Vector2 = isl.pos + dir * float(isl.r) * 1.15
		schools.append({
			"center": center,
			"radius": rng.randf_range(4.5, 6.5),
			"depth": rng.randf_range(-1.25, -0.90),
			"speed": rng.randf_range(0.35, 0.5) * (1.0 if s % 2 == 0 else -1.0),
			"phase": rng.randf_range(0.0, TAU),
		})
	var mesh := Assets.fish_mesh()
	fish_mmi = _multimesh(mesh, _shader_mat(0.0, 0.07, 0.0, 1.12),
		FISH_MAX, "BancsPoissons")
	for i in FISH_MAX:
		fish_params.append({
			"school": i % schools.size(),
			"angle": rng.randf_range(0.0, TAU),
			"radius_mul": rng.randf_range(0.45, 1.15),
			"depth": rng.randf_range(-0.45, 0.35),
			"speed_mul": rng.randf_range(0.92, 1.1),
			"scale": rng.randf_range(0.95, 1.35),
			"bob_phase": rng.randf_range(0.0, TAU),
		})
	jump_mmi = _multimesh(mesh, _shader_mat(0.0, 0.09, 1.3, 1.15),
		JUMP_MAX, "PoissonsSaut")
	for i in JUMP_MAX:
		jumpers.append({
			"state": "wait", "t": rng.randf_range(0.5, 6.0),
			"from": Vector3.ZERO, "dir": Vector2.RIGHT,
			"len": 4.0, "height": 1.5, "dur": 0.9,
			"scale": rng.randf_range(1.0, 1.3),
		})


func _build_turtles() -> void:
	var meshes := Assets.turtle_meshes()
	var body_mat := Assets.mat_vertex(0.8)
	var routes := [
		{"center": Vector2(-45, -35), "radius": 26.0, "speed": 0.035},
		{"center": Vector2(60, 45), "radius": 32.0, "speed": -0.028},
	]
	for r in routes.size():
		var root := Node3D.new()
		root.name = "Tortue_%d" % r
		root.scale = Vector3.ONE * 1.25
		add_child(root)
		var body := MeshInstance3D.new()
		body.mesh = meshes.body
		body.material_override = body_mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.visibility_range_end = 240.0
		root.add_child(body)
		var flippers: Array = []
		for spec in [[0.48, -0.42, 1.0], [-0.48, -0.42, -1.0],
				[0.44, 0.48, 0.7], [-0.44, 0.48, -0.7]]:
			var pivot := Node3D.new()
			pivot.position = Vector3(spec[0], -0.10, spec[1])
			pivot.scale = Vector3(spec[2], 1.0, absf(spec[2]))
			root.add_child(pivot)
			var flip := MeshInstance3D.new()
			flip.mesh = meshes.flipper
			flip.material_override = body_mat
			flip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flip.visibility_range_end = 240.0
			pivot.add_child(flip)
			flippers.append(pivot)
		turtles.append({
			"node": root, "flippers": flippers,
			"center": routes[r].center, "radius": routes[r].radius,
			"speed": routes[r].speed,
			"phase": rng.randf_range(0.0, TAU),
		})


func _island_at(pos: Vector2) -> Dictionary:
	for isl in m.islands:
		if isl.has("cfg") and isl.pos == pos:
			return isl
	return {}


# Cherche autour de l'angle vise un point pose proprement : hauteur
# entre 0,9 m et mi-pente, pente douce. Deterministe, balayage fin.
func _secret_spot(isl: Dictionary, angle: float, frac: float) -> Vector3:
	var best := Vector3.ZERO
	var best_score := 1e9
	# Degagement : ni buisson, ni arbre, ni rocher sur le recoin.
	var obstacles: Array = []
	for bp in m.bush_points:
		if bp.pos.distance_to(isl.pos) < float(isl.r) + 6.0:
			obstacles.append([bp.pos, float(bp.r) + 1.7])
	for c in m.colliders:
		if c.has("pos") and c.pos.distance_to(isl.pos) < float(isl.r) + 6.0:
			obstacles.append([c.pos, float(c.r) + 1.9])
	for step in 72:
		var a := angle + float(step) * 0.09 * (1.0 if step % 2 == 0 else -1.0)
		for f in [frac, frac - 0.1, frac + 0.1, frac - 0.2, frac + 0.2]:
			var local: Vector2 = Vector2(cos(a), sin(a)) * float(isl.r) * float(f)
			var y: float = m._island_height(isl.cfg, local)
			var slope: float = m._island_slope(isl.cfg, local)
			if y < 0.9 or y > float(isl.h) * 0.62 or slope > 0.85:
				continue
			var world2: Vector2 = isl.pos + local
			var blocked := false
			for ob in obstacles:
				if world2.distance_to(ob[0]) < float(ob[1]):
					blocked = true
					break
			if blocked:
				continue
			var score := absf(y - 2.2) + slope * 2.0 + float(step) * 0.01
			if score < best_score:
				best_score = score
				best = Vector3(isl.pos.x + local.x, y, isl.pos.y + local.y)
	if best == Vector3.ZERO:
		var local2 := Vector2(cos(angle), sin(angle)) * float(isl.r) * frac
		best = Vector3(isl.pos.x + local2.x,
			m._island_height(isl.cfg, local2), isl.pos.y + local2.y)
	return best


func _glint_texture() -> Texture2D:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(float(x) / size - 0.5, float(y) / size - 0.5)
			var d := p.length() * 2.0
			var core := pow(maxf(0.0, 1.0 - d), 2.4)
			var cross := pow(maxf(0.0, 1.0 - absf(p.x) * 14.0), 2.0) \
				* maxf(0.0, 1.0 - absf(p.y) * 2.4) \
				+ pow(maxf(0.0, 1.0 - absf(p.y) * 14.0), 2.0) \
				* maxf(0.0, 1.0 - absf(p.x) * 2.4)
			var a := clampf(core + cross * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.86, 0.45, a))
	return ImageTexture.create_from_image(img)


func _build_secrets() -> void:
	var glint_tex := _glint_texture()
	var decor_mat := Assets.mat_vertex(0.9)
	for i in SECRET_DEFS.size():
		var def: Dictionary = SECRET_DEFS[i]
		var isl := _island_at(def.island)
		var pos := _secret_spot(isl, float(def.angle), float(def.frac))
		var root := Node3D.new()
		root.name = "Secret_" + String(def.kind)
		root.position = pos
		root.rotation.y = rng.randf_range(0.0, TAU)
		add_child(root)
		var decor := MeshInstance3D.new()
		decor.mesh = Assets.secret_decor_mesh(9100 + i * 137)
		decor.material_override = decor_mat
		decor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor.visibility_range_end = 210.0
		root.add_child(decor)
		var item := MeshInstance3D.new()
		item.mesh = Assets.secret_mesh(String(def.kind))
		item.material_override = Assets.secret_material(String(def.kind))
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.visibility_range_end = 260.0
		item.position.y = 0.14
		root.add_child(item)
		var glint := Sprite3D.new()
		glint.texture = glint_tex
		glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glint.shaded = false
		glint.no_depth_test = false
		glint.pixel_size = 0.021
		glint.position.y = 0.48
		glint.modulate = Color(1.0, 0.9, 0.55, 0.85)
		glint.visibility_range_end = 230.0
		root.add_child(glint)
		secrets.append({
			"kind": def.kind, "label": def.label, "value": def.value,
			"node": root, "item": item, "glint": glint,
			"home": pos, "state": "cache", "respawn_t": 0.0,
			"phase": rng.randf_range(0.0, TAU),
		})


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	chip_label = Label.new()
	chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip_label.add_theme_font_size_override("font_size", 16)
	chip_label.add_theme_color_override("font_color",
		Color(0.98, 0.90, 0.68))
	chip_label.add_theme_color_override("font_shadow_color",
		Color(0, 0, 0, 0.75))
	chip_label.add_theme_constant_override("shadow_offset_x", 1)
	chip_label.add_theme_constant_override("shadow_offset_y", 1)
	chip_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	chip_label.position = Vector2(-280, -148)
	chip_label.size = Vector2(560, 30)
	chip_label.visible = false
	layer.add_child(chip_label)


# ------------------------------------------------------------------
# Audio de zone : cris de mouettes pres des volées, ping discret
# pres d'un secret, splash des sauts via le son d'origine, pieces
# a la livraison. Synthese courte, aucun fichier ajoute.
# ------------------------------------------------------------------
func _synth_tones(notes: Array, dur: float, kind: String) -> AudioStreamWAV:
	var sr := 22050
	var frames := int(sr * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var phase_acc := 0.0
	for i in frames:
		var t := float(i) / sr
		var v := 0.0
		if kind == "cry":
			# Deux syllabes descendantes, vibrato leger.
			var syll := fmod(t, 0.30)
			var f := lerpf(1520.0, 940.0, syll / 0.30) \
				* (1.0 + 0.03 * sin(TAU * 23.0 * t))
			phase_acc += TAU * f / sr
			var env := sin(PI * clampf(syll / 0.30, 0.0, 1.0))
			env *= exp(-t * 2.2)
			v = (sin(phase_acc) * 0.75 + sin(phase_acc * 2.0) * 0.22) * env
		else:
			for n in notes:
				var start := float(n[1])
				if t >= start:
					var lt := t - start
					v += sin(TAU * float(n[0]) * lt) * exp(-lt * 9.0) * 0.5
					v += sin(TAU * float(n[0]) * 2.0 * lt) \
						* exp(-lt * 13.0) * 0.16
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 24000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.data = data
	return stream


func _build_audio() -> void:
	snd_cry = _synth_tones([], 0.62, "cry")
	snd_cry2 = _synth_tones([], 0.34, "cry")
	snd_ping = _synth_tones([[2093.0, 0.0]], 0.45, "tone")
	snd_coin = _synth_tones(
		[[1318.0, 0.0], [1760.0, 0.07], [2349.0, 0.14]], 0.55, "tone")
	snd_deliver = _synth_tones(
		[[880.0, 0.0], [1174.0, 0.09], [1568.0, 0.18], [2093.0, 0.27]],
		0.9, "tone")
	for i in 4:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 11.0
		p.max_distance = 170.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		audio_pool.append(p)
	sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = "SFX"
	sfx_player.volume_db = -11.0
	add_child(sfx_player)


func _play3d(stream: AudioStream, pos: Vector3, vol: float,
		pitch := 1.0) -> void:
	if m.player_is_bot:
		return
	for p in audio_pool:
		if not (p as AudioStreamPlayer3D).playing:
			var player := p as AudioStreamPlayer3D
			player.stream = stream
			player.position = pos
			player.volume_db = vol - (10.0 if m.underwater_audio else 0.0)
			player.pitch_scale = pitch
			player.play()
			return


# ------------------------------------------------------------------
# Qualite et etat de manche
# ------------------------------------------------------------------
func set_quality(name: String) -> void:
	quality = name if COUNTS.has(name) else "normale"
	var counts: Dictionary = COUNTS[quality]
	# Repartition des mouettes visibles sur les 3 groupes, en
	# gardant le round-robin des parametres.
	var visible_gulls := int(counts.gulls)
	for g in gull_mmi.size():
		var n := 0
		for i in visible_gulls:
			if int(gull_params[i].group) == g:
				n += 1
		(gull_mmi[g] as MultiMeshInstance3D).multimesh \
			.visible_instance_count = n
	fish_mmi.multimesh.visible_instance_count = int(counts.fish)
	jump_mmi.multimesh.visible_instance_count = int(counts.jump)
	for i in turtles.size():
		(turtles[i].node as Node3D).visible = i < int(counts.turtles)


func reset_match() -> void:
	carried = {}
	gold_secrets = 0
	delivered_count = 0
	for s in secrets:
		s.state = "cache"
		s.respawn_t = 0.0
		(s.node as Node3D).position = s.home
		(s.node as Node3D).visible = true
	_update_chip()


func stats() -> Dictionary:
	var counts: Dictionary = COUNTS[quality]
	var mi := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D or node is MultiMeshInstance3D \
				or node is Sprite3D:
			mi += 1
		for child in node.get_children():
			stack.append(child)
	var gull_tris: int = Assets.gull_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	var fish_tris: int = Assets.fish_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	return {
		"quality": quality,
		"draw_nodes": mi,
		"gulls_visible": int(counts.gulls),
		"fish_visible": int(counts.fish),
		"jump_visible": int(counts.jump),
		"turtles_visible": int(counts.turtles),
		"secrets": secrets.size(),
		"triangles_visible": gull_tris * int(counts.gulls)
			+ fish_tris * (int(counts.fish) + int(counts.jump)) + 2600,
		"gold_secrets": gold_secrets,
		"carried": String(carried.get("kind", "")),
	}


# ------------------------------------------------------------------
# Interaction secrets, appelee par fps.gd (prompt et touche F)
# ------------------------------------------------------------------
func _player_pos() -> Vector3:
	if m.fps:
		return m.fps.player_world_pos()
	return Vector3.ZERO


func _nearest_secret() -> Dictionary:
	var ppos := _player_pos()
	var best: Dictionary = {}
	var best_d := PICKUP_DIST
	for s in secrets:
		if s.state != "cache":
			continue
		var d := ppos.distance_to((s.node as Node3D).position
			+ Vector3(0, 0.3, 0))
		if d < best_d:
			best_d = d
			best = s
	return best


func prompt_text() -> String:
	if not carried.is_empty() or m.game_state != "playing":
		return ""
	# Mains pleines de coffre : le secret attend, un seul transport
	# lourd a la fois. Le secret en poche n'empeche pas le coffre.
	if m.butin and m.butin.player_carrying():
		return ""
	var s := _nearest_secret()
	if s.is_empty():
		return ""
	return "F > %s (%d or)" % [s.label, int(s.value)]


func try_pickup() -> bool:
	if not carried.is_empty() or m.game_state != "playing":
		return false
	if m.butin and m.butin.player_carrying():
		return false
	var s := _nearest_secret()
	if s.is_empty():
		return false
	s.state = "porte"
	(s.node as Node3D).visible = false
	carried = {"kind": s.kind, "label": s.label, "value": s.value,
		"secret": s}
	m._show_msg("%s en poche. Rapporte-le à ton fort pour %d or."
		% [s.label, int(s.value)])
	sfx_player.stream = snd_coin
	sfx_player.volume_db = -13.0
	if not m.player_is_bot:
		sfx_player.play()
	secret_picked.emit(String(s.kind), int(s.value))
	_update_chip()
	return true


func _update_chip() -> void:
	if carried.is_empty():
		chip_label.visible = false
	else:
		chip_label.text = "Butin secret : %s · %d or au fort" \
			% [carried.label, int(carried.value)]
		chip_label.visible = m.game_state == "playing"


func _deliver() -> void:
	var value := int(carried.value)
	var kind := String(carried.kind)
	var s: Dictionary = carried.secret
	gold_secrets += value
	delivered_count += 1
	s.state = "livre"
	s.respawn_t = RESPAWN_SECONDS
	carried = {}
	m._show_msg("Butin secret livré : +%d or (total %d or)."
		% [value, gold_secrets])
	sfx_player.stream = snd_deliver
	sfx_player.volume_db = -10.0
	if not m.player_is_bot:
		sfx_player.play()
	secret_delivered.emit(kind, value, gold_secrets)
	_update_chip()


func _drop_carried() -> void:
	var s: Dictionary = carried.secret
	var ppos := _player_pos()
	s.state = "cache"
	(s.node as Node3D).position = Vector3(ppos.x,
		maxf(ppos.y, 0.12), ppos.z)
	(s.node as Node3D).visible = true
	m._show_msg("Butin secret perdu : %s flotte sur place." % s.label)
	carried = {}
	_update_chip()


# ------------------------------------------------------------------
# Animation
# ------------------------------------------------------------------
func _basis_forward(dir: Vector3, roll := 0.0) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 1e-6 \
		else Vector3.FORWARD
	var b := Basis.looking_at(d, Vector3.UP)
	if absf(roll) > 0.001:
		b = b * Basis(Vector3.BACK, roll)
	return b


func _process(dt: float) -> void:
	if m == null:
		return
	if m.game_state == "paused":
		return
	dt = minf(dt, 0.05)
	time += dt
	_update_gulls()
	_update_fish()
	_update_jumpers(dt)
	_update_turtles()
	_update_secrets(dt)
	_update_audio_zones(dt)
	if m.game_state == "playing" and not carried.is_empty():
		var ppos := _player_pos()
		if Vector2(ppos.x, ppos.z).distance_to(m.bases[0]) < DELIVER_DIST:
			_deliver()
		elif m.fps and m.fps.dead_t > 0.0:
			_drop_carried()
	chip_label.visible = not carried.is_empty() \
		and m.game_state == "playing"


func gull_transform(i: int) -> Transform3D:
	var p: Dictionary = gull_params[i]
	var flock: Dictionary = flocks[int(p.flock)]
	var ang := float(flock.phase) + float(p.angle) \
		+ time * float(flock.speed) * float(p.speed_mul)
	var radius := float(flock.radius) * float(p.radius_mul)
	var center: Vector3 = flock.center
	var pos := center + Vector3(cos(ang) * radius,
		float(p.height) + sin(time * 0.7 + float(p.bob_phase)) * 1.1,
		sin(ang) * radius)
	var dir_sign := signf(float(flock.speed))
	var vel := Vector3(-sin(ang) * dir_sign, 0.0, cos(ang) * dir_sign)
	var basis := _basis_forward(vel, -0.38 * dir_sign).scaled(
		Vector3.ONE * float(p.scale))
	return Transform3D(basis, pos)


func _update_gulls() -> void:
	var visible := int(COUNTS[quality].gulls)
	var slots := [0, 0, 0]
	for i in visible:
		var g := int(gull_params[i].group)
		(gull_mmi[g] as MultiMeshInstance3D).multimesh \
			.set_instance_transform(slots[g], gull_transform(i))
		slots[g] += 1


func fish_transform(i: int) -> Transform3D:
	var p: Dictionary = fish_params[i]
	var school: Dictionary = schools[int(p.school)]
	var ang := float(school.phase) + float(p.angle) \
		+ time * float(school.speed) * float(p.speed_mul)
	var radius := float(school.radius) * float(p.radius_mul)
	var center: Vector2 = school.center
	var pos := Vector3(center.x + cos(ang) * radius,
		float(school.depth) + float(p.depth)
			+ sin(time * 1.3 + float(p.bob_phase)) * 0.16,
		center.y + sin(ang) * radius)
	var dir_sign := signf(float(school.speed))
	var vel := Vector3(-sin(ang) * dir_sign, 0.0, cos(ang) * dir_sign)
	var basis := _basis_forward(vel).scaled(Vector3.ONE * float(p.scale))
	return Transform3D(basis, pos)


func _update_fish() -> void:
	var visible := int(COUNTS[quality].fish)
	for i in visible:
		fish_mmi.multimesh.set_instance_transform(i, fish_transform(i))


func _start_jump(j: Dictionary) -> void:
	# Pres d'une coque, joueur de preference une fois sur deux.
	var ship: Dictionary = m.ships[0]
	if rng.randf() < 0.5 and m.ships.size() > 1:
		ship = m.ships[rng.randi_range(0, m.ships.size() - 1)]
	var heading := float(ship.heading)
	var fwd := Vector2(sin(heading), -cos(heading))
	var side := Vector2(-fwd.y, fwd.x) * (1.0 if rng.randf() < 0.5 else -1.0)
	var origin: Vector2 = ship.pos + side * rng.randf_range(5.0, 9.0) \
		+ fwd * rng.randf_range(-7.0, 7.0)
	j.from = Vector3(origin.x, 0.0, origin.y)
	j.dir = (fwd + side * rng.randf_range(-0.35, 0.35)).normalized()
	j.len = rng.randf_range(3.2, 5.2)
	j.height = rng.randf_range(1.1, 1.9)
	j.dur = rng.randf_range(0.8, 1.0)
	j.t = 0.0
	j.state = "jump"
	if _player_pos().distance_to(j.from) < 65.0:
		m._play("splash", j.from + Vector3(0, 0.2, 0), -17.0)


func _update_jumpers(dt: float) -> void:
	var visible := int(COUNTS[quality].jump)
	for i in JUMP_MAX:
		var j: Dictionary = jumpers[i]
		if i >= visible:
			jump_mmi.multimesh.set_instance_transform(i,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001),
					Vector3(0, -30, 0)))
			continue
		if j.state == "wait":
			j.t -= dt
			jump_mmi.multimesh.set_instance_transform(i,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001),
					Vector3(0, -30, 0)))
			if j.t <= 0.0 and m.game_state == "playing":
				_start_jump(j)
			continue
		j.t += dt
		var k := clampf(float(j.t) / float(j.dur), 0.0, 1.0)
		var dir: Vector2 = j.dir
		var from: Vector3 = j.from
		var pos := from + Vector3(dir.x, 0, dir.y) * float(j.len) * k
		pos.y = sin(k * PI) * float(j.height) - 0.15
		var vy := cos(k * PI) * PI * float(j.height) / float(j.dur)
		var vel := Vector3(dir.x * float(j.len) / float(j.dur), vy,
			dir.y * float(j.len) / float(j.dur))
		var basis := _basis_forward(vel).scaled(
			Vector3.ONE * float(j.scale))
		j["pos"] = pos
		jump_mmi.multimesh.set_instance_transform(i,
			Transform3D(basis, pos))
		if k >= 1.0:
			j.state = "wait"
			j.t = rng.randf_range(1.5, 6.0)
			if _player_pos().distance_to(pos) < 65.0:
				m._play("splash", pos + Vector3(0, 0.2, 0), -16.0)


func _update_turtles() -> void:
	for t in turtles:
		var node := t.node as Node3D
		if not node.visible:
			continue
		var ang := float(t.phase) + time * float(t.speed)
		var center: Vector2 = t.center
		var radius := float(t.radius)
		var pos := Vector3(center.x + cos(ang) * radius,
			-0.18 + sin(time * 0.35 + float(t.phase)) * 0.12,
			center.y + sin(ang) * radius)
		var dir_sign := signf(float(t.speed))
		var vel := Vector3(-sin(ang) * dir_sign, 0.0,
			cos(ang) * dir_sign)
		node.position = pos
		node.basis = _basis_forward(vel, sin(time * 0.5 + float(t.phase)) * 0.06)
		var flap := sin(time * 1.6 + float(t.phase)) * 0.45
		for fi in t.flippers.size():
			var pivot := t.flippers[fi] as Node3D
			var side_sign := 1.0 if pivot.scale.x > 0.0 else -1.0
			pivot.rotation.z = flap * side_sign \
				* (1.0 if fi < 2 else -0.6)


func _update_secrets(dt: float) -> void:
	for s in secrets:
		if s.state == "livre":
			s.respawn_t -= dt
			if s.respawn_t <= 0.0:
				s.state = "cache"
				(s.node as Node3D).position = s.home
				(s.node as Node3D).visible = true
			continue
		if s.state != "cache":
			continue
		var item := s.item as MeshInstance3D
		item.rotation.y += dt * 0.7
		item.position.y = 0.14 + sin(time * 1.8 + float(s.phase)) * 0.045
		var glint := s.glint as Sprite3D
		var pulse := 0.75 + 0.45 * pow(
			0.5 + 0.5 * sin(time * 2.6 + float(s.phase) * 3.0), 3.0)
		glint.scale = Vector3.ONE * pulse
		glint.modulate.a = 0.45 + 0.45 * pulse


func _update_audio_zones(dt: float) -> void:
	if m.player_is_bot or m.game_state != "playing":
		return
	var ppos := _player_pos()
	cry_timer -= dt
	if cry_timer <= 0.0:
		var night: float = m.night_factor
		cry_timer = rng.randf_range(4.0, 9.0) * (1.0 + night * 1.6)
		# Volée la plus proche du joueur, cri seulement si audible.
		var best: Dictionary = {}
		var best_d := 150.0
		for flock in flocks:
			var d := ppos.distance_to(flock.center)
			if d < best_d:
				best_d = d
				best = flock
		if not best.is_empty():
			var cry_pos: Vector3 = best.center + Vector3(
				rng.randf_range(-14.0, 14.0), rng.randf_range(-2.0, 5.0),
				rng.randf_range(-14.0, 14.0))
			_play3d(snd_cry if rng.randf() < 0.6 else snd_cry2, cry_pos,
				-16.0 - night * 5.0, rng.randf_range(0.92, 1.10))
	ping_timer -= dt
	if ping_timer <= 0.0 and carried.is_empty():
		ping_timer = 5.5
		for s in secrets:
			if s.state != "cache":
				continue
			var pos := (s.node as Node3D).position
			if ppos.distance_to(pos) < 16.0:
				_play3d(snd_ping, pos + Vector3(0, 0.6, 0), -21.0,
					rng.randf_range(0.97, 1.04))
				break
