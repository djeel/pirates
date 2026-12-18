extends Node3D
## Première personne de A à Z : pont, barre, voiles, ancre, canons,
## armes, abordage, îles, nage. Le navire est un lieu habité, la
## simulation navale existante (main.gd) reste la couche monde.

var m: Node3D  # main.gd
var active := false

# Joueur
var mode := "deck"  # deck, world, swim
var deck_ship := 0
var local_pos := Vector3(0, 3.0, 1.2)
var world_pos := Vector3.ZERO
var vel_y := 0.0
var yaw := 0.0
var pitch := -0.05
var hp := 100.0
var weapon := "pistol"  # pistol, saber
var pistol_loaded := true
var reload_t := 0.0
var swing_t := 9.0
var recoil_t := 9.0
var bob_t := 0.0
var station := ""  # "", helm, cannon, sail, anchor, repair
var station_ship := 0
var cannon_side := 1.0
var cannon_gz := 0.0
var cannon_reload := 0.0
var prompt := ""
var dead_t := 0.0
var carrying := false
var walk_player: AudioStreamPlayer
var under_player: AudioStreamPlayer
var view_pistol: Node3D
var view_saber: Node3D
var crosshair: Label
var prompt_label: Label
var weapon_label: Label
var ship_label: Label
var crew: Array = []
var rng := RandomNumberGenerator.new()
var touch_jump := false
var touch_fire_btn := false
var touch_interact := false

const EYE := 1.62
const WALK := 4.6
const RUN := 7.4

func setup(main_node: Node3D) -> void:
	m = main_node
	rng.seed = 424242
	active = not m.player_is_bot
	for ship in m.ships:
		ship["sail_amount"] = 0.0 if ship.player else 1.0
		ship["anchored"] = bool(ship.player)
		_add_wheel(ship)
	_build_viewmodel()
	_build_hud()
	_build_crew()
	_setup_audio()
	_setup_physics_and_nav()
	reset_player()

func reset_player() -> void:
	mode = "deck"
	deck_ship = 0
	local_pos = Vector3(0, deck_y(-1.0), -1.0)
	yaw = -m.ships[0].heading  # regarder vers la proue
	pitch = -0.04
	hp = 100.0
	station = ""
	pistol_loaded = true
	reload_t = 0.0
	carrying = false
	dead_t = 0.0

func deck_y(z: float) -> float:
	# Pont 0.55 sous le bastingage, sections de _hull_sections.
	var secs := [[6.2, 4.55], [5.0, 4.05], [2.5, 3.50], [0.0, 3.35],
		[-2.5, 3.50], [-5.0, 3.95], [-6.8, 4.55], [-7.8, 5.05]]
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		if z <= a[0] and z >= b[0]:
			var t: float = (a[0] - z) / maxf(0.01, a[0] - b[0])
			return lerpf(a[1], b[1], t) - 0.45
	return 3.0

func deck_half_width(z: float) -> float:
	var secs := [[6.2, 1.95], [5.0, 2.35], [2.5, 2.55], [0.0, 2.60],
		[-2.5, 2.45], [-5.0, 1.90], [-6.8, 1.00], [-7.8, 0.14]]
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		if z <= a[0] and z >= b[0]:
			var t: float = (a[0] - z) / maxf(0.01, a[0] - b[0])
			return lerpf(a[1], b[1], t) * 0.97
	return 0.2

func _add_wheel(ship: Dictionary) -> void:
	# Barre visible devant le château arrière, tourne avec le gouvernail.
	var root := Node3D.new()
	root.position = Vector3(0, deck_y(2.55) + 1.05, 2.55)
	var wood: Material = m.mat(Color(0.36, 0.23, 0.12), 0.8)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.52
	torus.outer_radius = 0.62
	torus.rings = 18
	torus.ring_segments = 8
	torus.material = wood
	rim.mesh = torus
	root.add_child(rim)
	for i in 4:
		var spoke := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.035
		cyl.height = 1.5
		cyl.material = wood
		spoke.mesh = cyl
		spoke.rotation.z = float(i) * PI / 4.0
		root.add_child(spoke)
	var post := MeshInstance3D.new()
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.22, 1.1, 0.22)
	post_mesh.material = wood
	post.mesh = post_mesh
	post.position = Vector3(0, -0.75, 0.12)
	root.add_child(post)
	(ship.node as Node3D).add_child(root)
	ship["wheel"] = root

func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m.mat(col, 0.75)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _build_viewmodel() -> void:
	# Pistolet : crosse, canon, chien. Sabre : lame courbe approchée.
	view_pistol = Node3D.new()
	_box(view_pistol, Vector3(0.045, 0.05, 0.34), Vector3(0, 0.02, -0.14),
		Color(0.16, 0.16, 0.18))
	_box(view_pistol, Vector3(0.05, 0.16, 0.07), Vector3(0, -0.08, 0.03),
		Color(0.38, 0.24, 0.13), Vector3(0.5, 0, 0))
	_box(view_pistol, Vector3(0.02, 0.06, 0.03), Vector3(0, 0.07, 0.02),
		Color(0.55, 0.45, 0.25))
	view_pistol.position = Vector3(0.24, -0.22, -0.45)
	m.cam.add_child(view_pistol)
	view_saber = Node3D.new()
	_box(view_saber, Vector3(0.012, 0.055, 0.78), Vector3(0, 0.10, -0.42),
		Color(0.78, 0.82, 0.86), Vector3(-0.12, 0, 0))
	_box(view_saber, Vector3(0.10, 0.02, 0.10), Vector3(0, 0.0, -0.04),
		Color(0.72, 0.55, 0.20))
	_box(view_saber, Vector3(0.04, 0.05, 0.16), Vector3(0, -0.02, 0.06),
		Color(0.20, 0.12, 0.07))
	view_saber.position = Vector3(0.30, -0.28, -0.40)
	view_saber.rotation = Vector3(0.3, -0.25, 0.15)
	view_saber.visible = false
	m.cam.add_child(view_saber)

func _build_hud() -> void:
	# UI épurée : on masque l'ancien HUD naval chargé, on garde score,
	# objectif, marqueurs, et on ajoute crosshair, prompt, arme.
	if m.flag_label: m.flag_label.visible = false
	for side in [-1.0, 1.0]:
		if m.reload_bars.has(side): (m.reload_bars[side] as Control).visible = false
		if m.reload_labels.has(side): (m.reload_labels[side] as Control).visible = false
	if m.status_label: m.status_label.visible = false
	if m.wind_label: m.wind_label.visible = false
	if m.speed_label: m.speed_label.visible = false
	if m.minimap:
		m.minimap.modulate.a = 0.82
		m.minimap.scale = Vector2(0.72, 0.72)
	if m.score_label:
		m.score_label.add_theme_font_size_override("font_size", 22)
	if m.objective_label:
		m.objective_label.add_theme_font_size_override("font_size", 16)
	var layer: CanvasLayer = m.hud_layer
	crosshair = Label.new()
	crosshair.text = "·"
	crosshair.add_theme_font_size_override("font_size", 28)
	crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-5, -20)
	layer.add_child(crosshair)
	prompt_label = Label.new()
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 19)
	prompt_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.66))
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-320, -120)
	prompt_label.custom_minimum_size = Vector2(640, 30)
	layer.add_child(prompt_label)
	weapon_label = Label.new()
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 18)
	weapon_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_label.position = Vector2(-330, -64)
	weapon_label.custom_minimum_size = Vector2(300, 28)
	layer.add_child(weapon_label)
	ship_label = Label.new()
	ship_label.add_theme_font_size_override("font_size", 16)
	ship_label.add_theme_color_override("font_color", Color(0.88, 0.84, 0.74))
	ship_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ship_label.position = Vector2(18, -92)
	layer.add_child(ship_label)

func _setup_audio() -> void:
	# walk.mp3 et underwater.mp3 d'origine, enfin utilisés.
	m.sounds["walk"] = load("res://assets/sounds/player/walk.mp3")
	m.sounds["underwater"] = load("res://assets/sounds/ambiance/underwater.mp3")
	walk_player = AudioStreamPlayer.new()
	var ws: AudioStreamMP3 = m.sounds["walk"]
	if ws: ws.loop = true
	walk_player.stream = ws
	walk_player.bus = "SFX"
	walk_player.volume_db = -16.0
	add_child(walk_player)
	under_player = AudioStreamPlayer.new()
	var us: AudioStreamMP3 = m.sounds["underwater"]
	if us: us.loop = true
	under_player.stream = us
	under_player.bus = "SFX"
	under_player.volume_db = -10.0
	add_child(under_player)

# --- Équipages bots ---------------------------------------------------

func _humanoid(team: int) -> Node3D:
	var root := Node3D.new()
	var coat: Color = m.TEAM_COLORS[team]
	_box(root, Vector3(0.42, 0.72, 0.24), Vector3(0, 1.05, 0), coat)
	_box(root, Vector3(0.34, 0.34, 0.34), Vector3(0, 1.62, 0),
		Color(0.82, 0.62, 0.45))
	_box(root, Vector3(0.52, 0.08, 0.52), Vector3(0, 1.82, 0),
		Color(0.12, 0.10, 0.10))
	_box(root, Vector3(0.36, 0.16, 0.36), Vector3(0, 1.92, 0),
		Color(0.12, 0.10, 0.10))
	for s in [-1.0, 1.0]:
		_box(root, Vector3(0.15, 0.62, 0.15), Vector3(s * 0.30, 1.08, 0), coat)
		_box(root, Vector3(0.17, 0.72, 0.17), Vector3(s * 0.12, 0.36, 0),
			Color(0.24, 0.20, 0.18))
	_box(root, Vector3(0.05, 0.06, 0.42), Vector3(0.30, 0.82, -0.22),
		Color(0.16, 0.16, 0.18))
	return root

func _build_crew() -> void:
	# 2 matelots par navire, 3 gardes par fort.
	for ship in m.ships:
		for i in 2:
			var node := _humanoid(ship.team)
			add_child(node)
			crew.append({"team": ship.team, "ship": ship.id, "fort": -1,
				"node": node, "local": Vector3(1.2 if i == 0 else -1.2,
				3.0, -1.5 + i * 3.0), "world": Vector3.ZERO,
				"hp": 60.0, "shoot_t": rng.randf_range(1.0, 3.0),
				"patrol_t": rng.randf() * 4.0, "target": Vector3.ZERO,
				"respawn": 0.0})
	for team in 2:
		for i in 3:
			var node := _humanoid(team)
			add_child(node)
			var bp: Vector2 = m.bases[team]
			var start := Vector3(bp.x + (6.0 if team == 0 else -6.0),
				6.0, bp.y + (i - 1) * 5.0)
			crew.append({"team": team, "ship": -1, "fort": team,
				"node": node, "local": Vector3.ZERO, "world": start,
				"hp": 60.0, "shoot_t": rng.randf_range(1.0, 3.0),
				"patrol_t": rng.randf() * 4.0, "target": start,
				"respawn": 0.0})

func crew_world_pos(c: Dictionary) -> Vector3:
	if c.ship >= 0:
		var ship: Dictionary = m.ships[c.ship]
		return (ship.node as Node3D).to_global(c.local)
	return c.world

func damage_crew(c: Dictionary, dmg: float) -> void:
	if c.hp <= 0.0:
		return
	c.hp -= dmg
	m._burst(crew_world_pos(c) + Vector3(0, 1.2, 0), Color(0.75, 0.15, 0.12), 10, 4.0)
	if c.hp <= 0.0:
		c.respawn = 8.0
		(c.node as Node3D).visible = false
		m._show_msg("Matelot %s à terre !" % m.TEAM_NAMES[c.team].to_lower())

func _update_crew(dt: float) -> void:
	var ppos := player_world_pos()
	for c in crew:
		if c.hp <= 0.0:
			c.respawn -= dt
			if c.respawn <= 0.0:
				c.hp = 60.0
				(c.node as Node3D).visible = true
			continue
		var node := c.node as Node3D
		var pos := crew_world_pos(c)
		# Patrouille simple : postes sur le pont, ronde dans le fort.
		c.patrol_t -= dt
		if c.patrol_t <= 0.0:
			c.patrol_t = rng.randf_range(3.0, 6.0)
			if c.ship >= 0:
				c.target = Vector3(rng.randf_range(-1.4, 1.4), 0,
					rng.randf_range(-4.5, 2.2))
			else:
				var bp: Vector2 = m.bases[c.fort]
				c.target = Vector3(bp.x + rng.randf_range(-7, 7), 0,
					bp.y + rng.randf_range(-7, 7))
		var speed := 1.7
		if c.ship >= 0:
			var d: Vector3 = c.target - c.local
			d.y = 0
			if d.length() > 0.4:
				c.local += d.normalized() * speed * dt
				c.local.x = clampf(c.local.x,
					-deck_half_width(c.local.z) + 0.4,
					deck_half_width(c.local.z) - 0.4)
			c.local.y = deck_y(c.local.z)
			pos = crew_world_pos(c)
			node.position = pos
			var ship: Dictionary = m.ships[c.ship]
			node.rotation.y = -ship.heading + (atan2(d.x, d.z) if d.length() > 0.4 else 0.0)
		else:
			var path := nav_path(c.world, c.target)
			var goal: Vector3 = path[1] if path.size() > 1 else c.target
			var d2: Vector3 = goal - c.world
			d2.y = 0
			if d2.length() > 0.5:
				c.world += d2.normalized() * speed * dt
				node.rotation.y = atan2(-d2.x, -d2.z)
			c.world.y = ground_height(Vector2(c.world.x, c.world.z))
			node.position = c.world
			pos = c.world
		# Tir sur le joueur si ennemi, à portée, pas dans le menu.
		c.shoot_t -= dt
		if c.team == 1 and m.game_state == "playing" and dead_t <= 0.0:
			var dist := pos.distance_to(ppos)
			if dist < 48.0 and c.shoot_t <= 0.0:
				var diff: Dictionary = m.difficulty_params()
				c.shoot_t = rng.randf_range(2.2, 3.6) / float(diff.reaction)
				m._play("cannon", pos + Vector3(0, 1.4, 0), -13.0)
				m._burst(pos + Vector3(0, 1.4, 0) +
					(ppos - pos).normalized() * 0.8, Color(1, 0.75, 0.4), 6, 3.0)
				node.rotation.y = atan2(-(ppos.x - pos.x), -(ppos.z - pos.z))
				var hit_chance := clampf(0.55 - dist * 0.008, 0.08, 0.5) \
					* float(diff.aggression)
				if rng.randf() < hit_chance:
					damage_player(rng.randf_range(7.0, 13.0))

func damage_player(dmg: float) -> void:
	if dead_t > 0.0:
		return
	hp -= dmg
	m.add_cam_shake(0.35)
	m._play_ui("ui_switch")
	if hp <= 0.0:
		dead_t = 3.0
		station = ""
		if carrying:
			m.logic.drop_flag(0, Vector2(player_world_pos().x, player_world_pos().z))
			carrying = false
		m._show_msg("Tu es à terre... retour au navire.")

# --- Monde, sol, positions ---------------------------------------------

func ground_height(p: Vector2) -> float:
	var best := -3.0
	for isl in m.islands:
		if isl.has("cfg") and p.distance_to(isl.pos) < isl.r * 1.35:
			best = maxf(best, m._island_height(isl.cfg, p - isl.pos))
	for team in 2:
		var bp: Vector2 = m.bases[team]
		if p.distance_to(bp) < 12.5:
			best = maxf(best, 5.95)
	return best

func player_world_pos() -> Vector3:
	if mode == "deck":
		var ship: Dictionary = m.ships[deck_ship]
		return (ship.node as Node3D).to_global(local_pos)
	return world_pos

func eye_pos() -> Vector3:
	return player_world_pos() + Vector3(0, EYE, 0)

func look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


# --- Entrées -----------------------------------------------------------

func handle_input(event: InputEvent) -> bool:
	if not active or m.game_state != "playing":
		return false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0022
		pitch = clampf(pitch - event.relative.y * 0.0022, -1.35, 1.35)
		return true
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not m.touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			attack()
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			weapon = "pistol"
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			weapon = "saber"
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				interact()
				return true
			KEY_1:
				weapon = "pistol"
				return true
			KEY_2:
				weapon = "saber"
				return true
			KEY_R:
				start_reload()
				return true
			KEY_B:
				if hp < 100.0:
					hp = minf(100.0, hp + 35.0)
					m._show_msg("Banane mangée, ça va mieux.")
				return true
	return false

func start_reload() -> void:
	if weapon == "pistol" and not pistol_loaded and reload_t <= 0.0:
		reload_t = 2.6
		m._play("reload", eye_pos(), -8.0)

func attack() -> void:
	if dead_t > 0.0 or station == "helm" or station == "sail":
		return
	if station == "cannon":
		fire_cannon()
		return
	if weapon == "pistol":
		if not pistol_loaded:
			start_reload()
			return
		pistol_loaded = false
		recoil_t = 0.0
		pitch = clampf(pitch + 0.035, -1.35, 1.35)
		m.add_cam_shake(0.22)
		m._play("cannon", eye_pos(), -7.0)
		var from := eye_pos()
		var dir := look_dir()
		m._burst(from + dir * 0.8, Color(1, 0.78, 0.42), 8, 3.0)
		# Hitscan équipages : distance au rayon.
		var best: Dictionary = {}
		var best_t := 90.0
		for c in crew:
			if c.hp <= 0.0 or c.team == 0:
				continue
			var center := crew_world_pos(c) + Vector3(0, 1.15, 0)
			var t := (center - from).dot(dir)
			if t < 0.5 or t > best_t:
				continue
			if (from + dir * t).distance_to(center) < 0.62:
				best = c
				best_t = t
		if not best.is_empty():
			damage_crew(best, 34.0)
		else:
			# Coque ennemie touchée : petit dégât, éclats.
			for ship in m.ships:
				if ship.team == 0:
					continue
				var c3 := Vector3(ship.pos.x, 3.2, ship.pos.y)
				var t2 := (c3 - from).dot(dir)
				if t2 > 0.5 and t2 < 110.0 and (from + dir * t2).distance_to(c3) < 5.5:
					m._damage(ship, "hull", from + dir * t2, 0)
					break
	else:
		if swing_t < 0.55:
			return
		swing_t = 0.0
		m._play("hit", eye_pos(), -14.0)
		var from2 := player_world_pos()
		for c in crew:
			if c.hp <= 0.0 or c.team == 0:
				continue
			var cp := crew_world_pos(c)
			if from2.distance_to(cp) < 2.7 and \
					(cp - from2).normalized().dot(look_dir()) > 0.35:
				damage_crew(c, 40.0)

func fire_cannon() -> void:
	if cannon_reload > 0.0:
		return
	var ship: Dictionary = m.ships[station_ship]
	cannon_reload = 3.2
	ship.reload[cannon_side] = 3.2
	ship.recoil_t[cannon_side] = 0.0
	m.stat_shots += 1
	var origin_local := Vector3(cannon_side * 2.9, 3.45, cannon_gz)
	var origin: Vector3 = (ship.node as Node3D).to_global(origin_local)
	var dir := look_dir()
	# Le boulet part dans la direction visée, vitesse du navire incluse.
	var node := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.42
	sph.height = 0.84
	sph.material = m.mat(Color(0.08, 0.08, 0.09), 0.45, 0.7)
	node.mesh = sph
	node.position = origin
	var trail: GPUParticles3D = m._ball_trail()
	node.add_child(trail)
	m.add_child(node)
	m.balls.append({"node": node, "trail": trail,
		"vel": dir * 62.0 + Vector3(ship.vel.x, 0, ship.vel.y) * 0.6,
		"team": ship.team, "owner": 0, "life": 3.2})
	m._muzzle_smoke(origin + dir * 1.2, Vector2(dir.x, dir.z).normalized())
	m._burst(origin + dir * 1.4, Color(1, 0.72, 0.35), 14, 6.0)
	m._play("cannon", origin, -3.0)
	m.add_cam_shake(0.5)
	pitch = clampf(pitch + 0.05, -1.35, 1.35)

# --- Stations ----------------------------------------------------------

func nearest_station() -> Array:
	# [nom, ship_id, side, gz, libellé]
	if mode != "deck":
		return []
	var ship: Dictionary = m.ships[deck_ship]
	var p := local_pos
	if p.distance_to(Vector3(0, p.y, 2.55)) < 1.7:
		return ["helm", deck_ship, 0.0, 0.0, "F > prendre la barre"]
	if p.distance_to(Vector3(1.15, p.y, 0.1)) < 1.7:
		return ["sail", deck_ship, 0.0, 0.0,
			"F > régler les voiles (%d %%)" % int(ship.sail_amount * 100)]
	if p.distance_to(Vector3(0, p.y, -5.6)) < 1.9:
		return ["anchor", deck_ship, 0.0, 0.0,
			"F > relever l'ancre" if ship.anchored else "F > jeter l'ancre"]
	for side in [-1.0, 1.0]:
		for gz in [-2.6, 0.0, 2.6]:
			if p.distance_to(Vector3(side * 1.55, p.y, gz)) < 1.45:
				return ["cannon", deck_ship, side, gz, "F > servir ce canon"]
	if p.distance_to(Vector3(-1.5, p.y, 1.9)) < 1.6 and ship.hp < 100.0:
		return ["repair", deck_ship, 0.0, 0.0, "F > réparer la coque"]
	return []

func interact() -> void:
	if station != "":
		station = ""
		return
	var st := nearest_station()
	if st.is_empty():
		return
	var ship: Dictionary = m.ships[int(st[1])]
	match String(st[0]):
		"anchor":
			ship.anchored = not ship.anchored
			m._show_msg("Ancre relevée, on appareille !" if not ship.anchored
				else "Ancre jetée.")
			m._play_ui("ui_switch")
		"repair":
			ship.hp = minf(100.0, ship.hp + 18.0)
			ship.sail_hp = minf(100.0, ship.sail_hp + 12.0)
			m._show_msg("Coque réparée : %d %%" % int(ship.hp))
			m._play("hit", eye_pos(), -10.0)
		_:
			station = String(st[0])
			station_ship = int(st[1])
			cannon_side = float(st[2])
			cannon_gz = float(st[3])
			if station == "helm":
				local_pos = Vector3(0, deck_y(3.15), 3.15)
			if station == "cannon":
				local_pos = Vector3(cannon_side * 1.15, deck_y(cannon_gz), cannon_gz)

# --- Contrôle du navire joueur (appelé par main) -----------------------

func ship_control(ship: Dictionary, dt: float) -> void:
	# Le navire ne répond qu'à la barre, aux voiles et à l'ancre.
	var turn := 0.0
	if station == "helm" and station_ship == ship.id:
		if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
			turn -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			turn += 1.0
		if m.touch_mode and absf(m.joy_value.x) > 0.12:
			turn = clampf(m.joy_value.x, -1.0, 1.0)
		if ship.has("wheel"):
			(ship.wheel as Node3D).rotation.z = lerpf(
				(ship.wheel as Node3D).rotation.z, -turn * 1.5, dt * 3.0)
	ship.turn_rate = move_toward(ship.turn_rate,
		turn * 0.55 * m.Logic.rudder_turn_factor(ship.rudder_timer), 1.4 * dt)
	ship.heading += ship.turn_rate * dt * clampf(absf(ship.speed) / 9.0 + 0.25, 0.25, 1.0)
	var target := 0.0
	if not ship.anchored:
		target = 24.0 * float(ship.sail_amount) \
			* m.Logic.wind_factor(ship.heading, m.wind_to) * m.wind_strength \
			* m.Logic.sail_speed_factor(ship.sail_hp)
		if carrying:
			target *= 1.05
	var rate := 2.6 if target > ship.speed else 1.7
	if ship.anchored:
		rate = 4.5
	ship.speed = move_toward(ship.speed, target, rate * dt)
	# Voiles visuelles selon la quantité hissée.
	var sail_m := ship.sail_mat as ShaderMaterial
	sail_m.set_shader_parameter("fullness",
		m.Logic.sail_fullness(ship.heading, m.wind_to) * float(ship.sail_amount))

# --- Mise à jour joueur --------------------------------------------------

func move_input() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W) \
			or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if m.touch_mode and m.joy_value.length() > 0.15:
		v = m.joy_value
	return v.normalized() if v.length() > 1.0 else v

func update(dt: float) -> void:
	if not active:
		return
	_update_crew(dt)
	cannon_reload = maxf(0.0, cannon_reload - dt)
	swing_t += dt
	recoil_t += dt
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			pistol_loaded = true
	if dead_t > 0.0:
		dead_t -= dt
		if dead_t <= 0.0:
			reset_player()
			m._show_msg("De retour sur le pont, capitaine.")
		_update_camera(dt)
		_update_hud()
		return
	hp = minf(100.0, hp + dt * 1.1)
	# Réglage des voiles à la station, ou Z/S à la barre.
	if station == "sail" or station == "helm":
		var ship: Dictionary = m.ships[station_ship]
		var delta := 0.0
		if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W):
			delta += dt * 0.45
		if Input.is_key_pressed(KEY_S):
			delta -= dt * 0.45
		if m.touch_mode:
			delta += -m.joy_value.y * dt * 0.45
		if delta != 0.0:
			ship.sail_amount = clampf(float(ship.sail_amount) + delta, 0.0, 1.0)
			if ship.sail_amount > 0.05:
				ship.anchored = false
	var moving := false
	if station == "":
		moving = _move_player(dt)
	_update_flag(dt)
	# Sons de pas et sous l'eau.
	if walk_player:
		if moving and mode != "swim":
			if not walk_player.playing:
				walk_player.play()
		elif walk_player.playing:
			walk_player.stop()
	var underwater: bool = eye_pos().y < m.wave_height(
		Vector2(eye_pos().x, eye_pos().z), m.time)
	if under_player:
		if underwater and not under_player.playing:
			under_player.play()
		elif not underwater and under_player.playing:
			under_player.stop()
	_update_camera(dt)
	_update_hud()

func _move_player(dt: float) -> bool:
	var input_v := move_input()
	var run := Input.is_key_pressed(KEY_SHIFT)
	var speed := RUN if run else WALK
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var wish := (right * input_v.x - fwd * input_v.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var jump := Input.is_key_pressed(KEY_SPACE) or touch_jump
	touch_jump = false
	if mode == "deck":
		var ship: Dictionary = m.ships[deck_ship]
		# Direction monde > locale du navire (lacet seul).
		var basis_y := Basis(Vector3.UP, ship.heading)
		var local_wish := basis_y * wish
		local_pos += local_wish * speed * dt
		var ground := deck_y(local_pos.z)
		if jump and local_pos.y <= ground + 0.05:
			vel_y = 5.2
		vel_y -= 14.0 * dt
		local_pos.y += vel_y * dt
		var hw := deck_half_width(local_pos.z) - 0.32
		var over_edge := absf(local_pos.x) > hw or local_pos.z < -7.0 \
			or local_pos.z > 6.0
		if local_pos.y <= ground and not over_edge:
			local_pos.y = ground
			vel_y = 0.0
			# Château arrière : on ne traverse pas la cabine.
			if local_pos.z > 3.35 and absf(local_pos.x) < 1.85:
				local_pos.z = 3.35
			local_pos.x = clampf(local_pos.x, -hw, hw)
			local_pos.z = clampf(local_pos.z, -6.9, 5.9)
		elif over_edge and local_pos.y < ground - 0.4:
			# Par-dessus bord : on passe en espace monde.
			world_pos = player_world_pos()
			mode = "world"
			vel_y = minf(vel_y, 0.0)
		return input_v.length() > 0.1
	# Monde : îles, forts, nage.
	var ground_w := ground_height(Vector2(world_pos.x, world_pos.z))
	var water_y: float = m.wave_height(Vector2(world_pos.x, world_pos.z), m.time)
	if mode == "swim":
		world_pos += wish * speed * 0.45 * dt
		var target_y := water_y - 0.55
		if jump:
			target_y = water_y + 0.4
		world_pos.y = lerpf(world_pos.y, target_y, dt * 3.0)
		if ground_w > water_y - 0.4 and world_pos.y < ground_w + 0.6:
			mode = "world"
			world_pos.y = ground_w
		_try_board()
		return input_v.length() > 0.1
	world_pos += wish * speed * dt
	if jump and world_pos.y <= ground_w + 0.05:
		vel_y = 5.2
	vel_y -= 14.0 * dt
	world_pos.y += vel_y * dt
	if world_pos.y <= ground_w:
		world_pos.y = ground_w
		vel_y = 0.0
	if world_pos.y < water_y - 0.7 and ground_w < water_y - 0.7:
		mode = "swim"
		m._play("splash", world_pos, -10.0)
	_try_board()
	return input_v.length() > 0.1

func _try_board() -> void:
	# Monter sur un pont proche : abordage et retour au navire.
	if not (Input.is_key_pressed(KEY_SPACE) or touch_jump):
		# Aussi automatique si on touche le pont en nageant près de la coque.
		pass
	for ship in m.ships:
		if ship.sinking > 0.0:
			continue
		var local: Vector3 = (ship.node as Node3D).to_local(world_pos)
		if absf(local.x) < deck_half_width(local.z) + 0.6 \
				and local.z > -7.2 and local.z < 6.2 \
				and local.y > deck_y(local.z) - 2.6 \
				and local.y < deck_y(local.z) + 1.2:
			if Input.is_key_pressed(KEY_F) or mode == "swim":
				mode = "deck"
				deck_ship = ship.id
				local_pos = Vector3(clampf(local.x, -1.8, 1.8),
					deck_y(local.z), clampf(local.z, -6.5, 3.2))
				vel_y = 0.0
				m._show_msg("À bord !" if ship.team == 0 else "Abordage !")
				return

func _update_flag(dt: float) -> void:
	var ppos := player_world_pos()
	var p2 := Vector2(ppos.x, ppos.z)
	# Prise du drapeau ennemi à pied, près du mât ou à la mer.
	var enemy: Dictionary = m.logic.flags[1]
	if not carrying and enemy.carrier == -1:
		var flag_world := Vector2(enemy.pos.x + (10.0 if not enemy.dropped else 0.0),
			enemy.pos.y)
		if p2.distance_to(flag_world) < 4.2 and mode != "deck":
			if m.logic.touch_flag(0, 0, 1) == "pickup":
				carrying = true
				m._show_msg("Tu as le drapeau rouge ! Cap sur ton fort.")
				m._play("bell", ppos + Vector3(0, 4, 0), -5.0)
	# Retour de ton drapeau tombé, à pied ou à la nage.
	var mine: Dictionary = m.logic.flags[0]
	if mine.carrier == -1 and mine.dropped and p2.distance_to(mine.pos) < 4.2:
		if m.logic.touch_flag(0, 0, 0) == "return":
			m._show_msg("Drapeau violet rendu au fort.")
	# Capture : rentrer au fort violet à pied avec le drapeau, ou
	# navire au mouillage près du fort pendant que tu le portes à bord.
	if carrying:
		var at_fort := p2.distance_to(Vector2(m.bases[0].x + 10.0, m.bases[0].y)) < 6.0
		var ship_near: bool = m.ships[0].pos.distance_to(m.bases[0]) < 52.0 \
			and mode == "deck" and deck_ship == 0
		if (at_fort or ship_near) and m.logic.try_score(0, 0):
			carrying = false
			m._show_msg("Capture ! %d : %d" % [m.logic.score[0], m.logic.score[1]])
			m._play("bell", ppos + Vector3(0, 8, 0), -2.0)
			m._burst(Vector3(m.bases[0].x, 14, m.bases[0].y),
				m.TEAM_COLORS[0], 60, 13.0)
			if m.logic.winner != -1 and m.game_state == "playing":
				m.end_label.text = "Victoire des violets !"
				m.end_stats_label.text = "Score %d : %d · bataille de %d min %02d s" % [
					m.logic.score[0], m.logic.score[1],
					int(m.match_time) / 60, int(m.match_time) % 60]
				m.end_panel.visible = true
				m.game_state = "ended"
				m._refresh_hud_visibility()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func flag_carrier_pos() -> Vector3:
	return player_world_pos() + Vector3(0, 2.6, 0)

func _update_camera(dt: float) -> void:
	var eye := eye_pos()
	# Head bob discret en marchant, gîte du navire transmise.
	var input_v := move_input()
	if station == "" and input_v.length() > 0.1 and mode != "swim":
		bob_t += dt * (9.0 if Input.is_key_pressed(KEY_SHIFT) else 7.0)
	eye.y += sin(bob_t) * 0.045
	m.cam.position = eye
	m.cam.rotation = Vector3(pitch, yaw, 0)
	if mode == "deck":
		var ship: Dictionary = m.ships[deck_ship]
		m.cam.rotation.z = -float(ship.heel) * 0.55
	m.cam.fov = lerpf(m.cam.fov, 74.0, dt * 4.0)
	if m.cam_shake > 0.001:
		m.cam_shake = maxf(0.0, m.cam_shake - dt * 2.6)
		var sh: float = m.cam_shake * m.cam_shake * 0.10
		m.cam.position += Vector3(sin(m.time * 61.0), sin(m.time * 53.0 + 1.7),
			cos(m.time * 47.0)) * sh
	# Viewmodel : recul pistolet, coup de sabre, balancement.
	view_pistol.visible = weapon == "pistol" and station == ""
	view_saber.visible = weapon == "saber" and station == ""
	var sway := sin(bob_t * 0.5) * 0.008
	view_pistol.position = Vector3(0.24 + sway, -0.22 + absf(sin(bob_t)) * 0.012,
		-0.45 + maxf(0.0, 0.16 - recoil_t * 0.5))
	view_pistol.rotation.x = maxf(0.0, 0.45 - recoil_t * 1.6)
	if swing_t < 0.55:
		var t := swing_t / 0.55
		view_saber.rotation = Vector3(0.3 - sin(t * PI) * 1.5,
			-0.25 - sin(t * PI) * 0.9, 0.15)
	else:
		view_saber.rotation = Vector3(0.3, -0.25, 0.15)

func _update_hud() -> void:
	if not crosshair:
		return
	var st := nearest_station()
	prompt = ""
	if station == "helm":
		prompt = "Barre : Q/D gouverner · Z/S voiles · F lâcher"
	elif station == "sail":
		prompt = "Voiles : Z hisser · S carguer · F lâcher"
	elif station == "cannon":
		prompt = "Canon : viser à la souris · clic tirer · F lâcher" \
			if cannon_reload <= 0.0 else "Canon en rechargement..."
	elif not st.is_empty():
		prompt = String(st[4])
	elif mode == "swim":
		prompt = "Nage : Espace remonter · approche une coque pour monter à bord"
	prompt_label.text = prompt
	if weapon == "pistol":
		weapon_label.text = "Pistolet · %s" % ("prêt" if pistol_loaded
			else ("rechargement..." if reload_t > 0.0 else "R recharger"))
	else:
		weapon_label.text = "Sabre"
	if carrying:
		weapon_label.text += " · drapeau rouge porté"
	var ship: Dictionary = m.ships[0]
	ship_label.text = "Coque %d %% · voiles %d %%%s" % [int(ship.hp),
		int(float(ship.sail_amount) * 100),
		" · ancre jetée" if ship.anchored else " · %.0f nœuds" % (absf(ship.speed) * 0.9)]
	if m.hp_bar:
		m.hp_bar.value = hp

# --- Jolt Physics et NavigationServer (Recast natif) -------------------
# Jolt est le moteur physique intégré à Godot 4.4, activé dans
# project.godot. Il simule les tonneaux libres sur chaque pont.
# NavigationServer3D, basé sur Recast et Detour dans le moteur,
# guide les gardes des forts sur le plateau.

var nav_map: RID

func _setup_physics_and_nav() -> void:
	for ship in m.ships:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(4.6, 0.4, 13.5)
		shape.shape = box_shape
		shape.position = Vector3(0, 2.75, -0.2)
		body.add_child(shape)
		(ship.node as Node3D).add_child(body)
		for i in 2:
			var barrel := RigidBody3D.new()
			barrel.mass = 18.0
			barrel.position = Vector3(-1.55 + i * 0.75, 3.6, -4.4)
			var bshape := CollisionShape3D.new()
			var cyl_shape := CylinderShape3D.new()
			cyl_shape.radius = 0.34
			cyl_shape.height = 0.95
			bshape.shape = cyl_shape
			barrel.add_child(bshape)
			var mi := MeshInstance3D.new()
			var cyl_mesh := CylinderMesh.new()
			cyl_mesh.top_radius = 0.34
			cyl_mesh.bottom_radius = 0.34
			cyl_mesh.height = 0.95
			cyl_mesh.material = m.mat(Color(0.45, 0.30, 0.16), 0.85)
			mi.mesh = cyl_mesh
			barrel.add_child(mi)
			(ship.node as Node3D).add_child(barrel)
	# Navmesh des plateaux de fort, polygones plats bakés en code.
	nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_active(nav_map, true)
	for team in 2:
		var bp: Vector2 = m.bases[team]
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(region, nav_map)
		var nav_mesh := NavigationMesh.new()
		var verts := PackedVector3Array()
		var poly := PackedInt32Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			verts.append(Vector3(bp.x + cos(a) * 11.0, 5.95, bp.y + sin(a) * 11.0))
			poly.append(i)
		nav_mesh.vertices = verts
		nav_mesh.add_polygon(poly)
		NavigationServer3D.region_set_navigation_mesh(region, nav_mesh)

func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not nav_map.is_valid():
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(nav_map, from, to, true)
