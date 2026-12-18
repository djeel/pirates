extends Node3D
## Première personne de A à Z : pont, barre, voiles, ancre, canons,
## armes, abordage, îles, nage. Le navire est un lieu habité, la
## simulation navale existante (main.gd) reste la couche monde.
##
## Passe fidélité à la toute première version : les armes, objets,
## vitesses et le HUD viennent du projet d'origine (Player.gd,
## WeaponStats.gd, Pistol.gd, Sniper.gd, ItemWheel.gd, HUD.gd),
## branchés en vrai dans la simulation CTF. Pistolet et Eye of
## Reach à un coup, roue d'objets Tab, longue-vue, boussole,
## lanterne, carte, seau, banane, caisse de munitions.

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
# Armes et objets d'origine : slots 1 et 2 comme Player.gd,
# sabre en 3 (ajout de la refonte, conservé), objets via roue Tab.
var weapon_slots: Array[String] = ["pistol", "sniper"]
var active_slot := 0
var equipped := "pistol"
var last_equipped := ""
var ammo := {"pistol": 1, "sniper": 1}
var reload_left := {"pistol": 0.0, "sniper": 0.0}
var reload_wait := {"pistol": 0.0, "sniper": 0.0}
var fire_left := {"pistol": 0.0, "sniper": 0.0}
var swap_t := 0.0
var item_raised := false
var fruit_count := 5  # fruits de départ, comme l'original
var lantern_on := false
var crouching := false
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
var fly_vel := Vector3.ZERO
var breath := 12.0
var walk_player: AudioStreamPlayer
var under_player: AudioStreamPlayer
var underwater_audio_on := false
var hand_anchor: Node3D
var view_nodes := {}  # nom > Node3D en main (armes et objets)
var compass_needle: Node3D
var lantern_light: OmniLight3D
var lantern_flame: MeshInstance3D
var scope_overlay: Control
var ammo_label: Label
var time_label: Label
var coord_label: Label
var health_hide_t := 0.0
var wheel: CanvasLayer
var pickups: Array = []  # bananes et caisses de munitions du monde
var crosshair: Label
var prompt_label: Label
var weapon_label: Label
var ship_label: Label
var crew: Array = []
var rng := RandomNumberGenerator.new()
var touch_jump := false
var touch_fire_btn := false
var touch_interact := false
var touch_dive := false
var climb_kind := "mast"  # mast, hull
var climb_side := 1.0
var planks := 6
var bucket_cooldown := 0.0
var repair_acc := 0.0

# Constantes du Player.gd d'origine, reprises telles quelles.
const EYE := 1.6
const WALK := 5.0
const RUN := 9.0
const CROUCH := 2.5
const SWIM := 5.0
const JUMP_VELOCITY := 8.0
const GRAVITY := 9.8 * 2.2
# Stations espacees sur le pont agrandi (18,5 x 7,4 m), repere local :
# proue -z, poupe +z. Aucune zone ne recouvre une autre a son centre.
const ST_HELM := Vector2(0.0, 3.15)
const ST_SAIL := Vector2(-1.6, -1.9)
const ST_ANCHOR := Vector2(0.0, -7.4)
const ST_CLIMB := Vector2(0.0, 0.85)
const ST_REPAIR := Vector2(1.55, 2.2)
const HULL_LADDER_Z := 1.9
const SPYGLASS_FOV := 20.0
const SNIPER_FOV := 40.0

func setup(main_node: Node3D) -> void:
	m = main_node
	add_to_group("player")  # la roue d'objets d'origine cherche ce groupe
	rng.seed = 424242
	active = not m.player_is_bot
	for ship in m.ships:
		ship["sail_amount"] = 0.0 if ship.player else 1.0
		ship["anchored"] = bool(ship.player)
		ship["water"] = 0.0
		ship["anchor_t"] = 0.0
		ship["anchor_target"] = bool(ship.player)
		_add_wheel(ship)
		_add_ladders(ship)
		_add_station_props(ship)
	_build_viewmodel()
	_build_hud()
	_build_wheel()
	_build_pickups()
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
	ammo = {"pistol": 1, "sniper": 1}
	reload_left = {"pistol": 0.0, "sniper": 0.0}
	reload_wait = {"pistol": 0.0, "sniper": 0.0}
	equipped = "pistol"
	active_slot = 0
	item_raised = false
	carrying = false
	dead_t = 0.0
	breath = 12.0
	vel_y = 0.0
	fly_vel = Vector3.ZERO
	climb_kind = "mast"

func deck_y(z: float) -> float:
	# Pont 0.55 sous le bastingage, sections de _hull_sections.
	var secs := [[8.2, 4.75], [6.6, 4.25], [3.3, 3.70], [0.0, 3.55],
		[-3.3, 3.70], [-6.6, 4.15], [-9.0, 4.75], [-10.3, 5.25]]
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		if z <= a[0] and z >= b[0]:
			var t: float = (a[0] - z) / maxf(0.01, a[0] - b[0])
			return lerpf(a[1], b[1], t) - 0.45
	return 3.0

func deck_half_width(z: float) -> float:
	var secs := [[8.2, 2.77], [6.6, 3.34], [3.3, 3.62], [0.0, 3.69],
		[-3.3, 3.48], [-6.6, 2.70], [-9.0, 1.42], [-10.3, 0.20]]
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		if z <= a[0] and z >= b[0]:
			var t: float = (a[0] - z) / maxf(0.01, a[0] - b[0])
			return lerpf(a[1], b[1], t) * 0.97
	return 0.2

func deck_ground(pos: Vector3) -> float:
	# Hune du grand mat (vigie), seulement si on y est deja en hauteur.
	if pos.y > 10.6 and Vector2(pos.x, pos.z - 0.15).length() < 1.02:
		return 11.46
	# Toit du chateau arriere : accessible par les escaliers lateraux,
	# jamais en traversant un mur de cabine au niveau du pont.
	if pos.y > 5.2 and pos.z > 4.5 and pos.z < 8.15 and absf(pos.x) < 2.5:
		return 6.28
	# Escaliers lateraux le long de la cabine : x 2,45..3,35,
	# z 4,35..6,45, derriere les affuts de poupe, vers le toit.
	if absf(pos.x) > 2.45 and absf(pos.x) < 3.35 and pos.z > 4.35 and pos.z <= 6.45:
		return lerpf(deck_y(4.35), 6.28, (pos.z - 4.35) / 2.1)
	return deck_y(pos.z)

func resolve_deck_obstacles(pos: Vector3, radius := 0.32) -> Vector3:
	# Collisions analytiques du pont : mats, cabestan, treuil, trappe,
	# tonneaux, caisses, affuts de canon et cabine. Le couloir central
	# |x| < 1,4 reste libre de la proue a la barre.
	if pos.y > 5.4:
		return pos
	var p2 := Vector2(pos.x, pos.z)
	var circles := [
		[0.0, -4.5, 0.45], [0.0, 0.15, 0.45], [0.0, 4.4, 0.34],
		[ST_ANCHOR.x, ST_ANCHOR.y, 0.58], [ST_SAIL.x, ST_SAIL.y, 0.52],
		[ST_REPAIR.x, ST_REPAIR.y, 0.58],
		[-2.2, -6.8, 0.44], [2.35, 2.9, 0.44],
		[2.45, -5.6, 0.62], [2.2, -7.0, 0.62], [2.55, 1.75, 0.58],
		[-2.3, -5.9, 0.42], [-1.5, -5.9, 0.42],
	]
	for c in circles:
		var center := Vector2(c[0], c[1])
		var min_d: float = float(c[2]) + radius
		var d := p2 - center
		if d.length() < min_d and d.length() > 0.001:
			p2 = center + d.normalized() * min_d
	# Affuts : boites alignees sur les bords.
	for side in [-1.0, 1.0]:
		for gz in [-3.5, 0.0, 3.5]:
			var lo := Vector2(side * 2.75 - 0.48 - radius, gz - 0.38 - radius)
			var hi := Vector2(side * 2.75 + 0.48 + radius, gz + 0.38 + radius)
			if p2.x > lo.x and p2.x < hi.x and p2.y > lo.y and p2.y < hi.y:
				var pushes := [p2.x - lo.x, hi.x - p2.x, p2.y - lo.y, hi.y - p2.y]
				var k := pushes.find(pushes.min())
				if k == 0: p2.x = lo.x
				elif k == 1: p2.x = hi.x
				elif k == 2: p2.y = lo.y
				else: p2.y = hi.y
	# Cabine : poussee hors du volume, sauf escaliers et toit.
	if absf(p2.x) < 2.4 + radius and p2.y > 4.55 - radius and p2.y < 8.15:
		if absf(p2.x) <= 2.45:
			p2.y = 4.55 - radius
	return Vector3(p2.x, pos.y, p2.y)

func _add_ladders(ship: Dictionary) -> void:
	# Echelles visibles : grand mat vers la hune, coque des deux bords
	# pour remonter de l'eau, comme Sea of Thieves.
	var wood: Material = m.mat(Color(0.42, 0.29, 0.16), 0.85)
	var root := Node3D.new()
	(ship.node as Node3D).add_child(root)
	for side in [-0.32, 0.32]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.09, 8.4, 0.09)
		rm.material = wood
		rail.mesh = rm
		rail.position = Vector3(side, 7.2, 0.85)
		root.add_child(rail)
	for i in 18:
		var rung := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.045
		cm.bottom_radius = 0.045
		cm.height = 0.64
		cm.material = wood
		rung.mesh = cm
		rung.rotation.z = PI / 2.0
		rung.position = Vector3(0, 3.4 + i * 0.44, 0.85)
		root.add_child(rung)
	for side in [-1.0, 1.0]:
		for dz in [-0.35, 0.35]:
			var rail2 := MeshInstance3D.new()
			var rm2 := BoxMesh.new()
			rm2.size = Vector3(0.09, 4.6, 0.09)
			rm2.material = wood
			rail2.mesh = rm2
			rail2.position = Vector3(side * 3.78, 1.8, HULL_LADDER_Z + dz)
			root.add_child(rail2)
		for i in 10:
			var rung2 := MeshInstance3D.new()
			var cm2 := CylinderMesh.new()
			cm2.top_radius = 0.04
			cm2.bottom_radius = 0.04
			cm2.height = 0.7
			cm2.material = wood
			rung2.mesh = cm2
			rung2.rotation.x = PI / 2.0
			rung2.position = Vector3(side * 3.78, 0.1 + i * 0.42, HULL_LADDER_Z)
			root.add_child(rung2)

func _add_wheel(ship: Dictionary) -> void:
	# Barre visible devant le château arrière, tourne avec le gouvernail.
	var root := Node3D.new()
	root.position = Vector3(0, deck_y(ST_HELM.y) + 1.05, ST_HELM.y)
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

var _mat_cache := {}

func _cached_mat(col: Color) -> Material:
	var key := str(col)
	if not _mat_cache.has(key):
		_mat_cache[key] = m.mat(col, 0.85)
	return _mat_cache[key]

func _merge_props(root: Node3D) -> void:
	# Fusion des props de station par materiau : quelques draw calls
	# par navire au lieu d'une soixantaine de petites pieces.
	var groups := {}
	var doomed: Array = []
	for child in root.get_children():
		if not child is MeshInstance3D:
			continue
		var mi := child as MeshInstance3D
		var material: Material = mi.mesh.surface_get_material(0)
		if not groups.has(material):
			groups[material] = []
		groups[material].append(mi)
		doomed.append(mi)
	for material in groups:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi in groups[material]:
			st.append_from(mi.mesh, 0, mi.transform)
		var node := MeshInstance3D.new()
		node.mesh = st.commit()
		node.material_override = material
		root.add_child(node)
	for mi in doomed:
		root.remove_child(mi)
		mi.queue_free()

func _beam_local(parent: Node3D, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.material = _cached_mat(col)
	mi.mesh = cm
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	parent.add_child(mi)

func _add_station_props(ship: Dictionary) -> void:
	# Chaque station a un objet visible : treuil de voiles, cabestan
	# d'ancre avec chaine, trappe de reparation avec planches et seau,
	# escaliers du chateau arriere, haubans a enflerchures vers la hune.
	var root := Node3D.new()
	(ship.node as Node3D).add_child(root)
	var wood := Color(0.42, 0.29, 0.16)
	var dark := Color(0.16, 0.15, 0.17)
	# Treuil des voiles, babord entre les deux mats avant.
	var wy := deck_y(ST_SAIL.y)
	_box(root, Vector3(0.9, 0.55, 0.7), Vector3(ST_SAIL.x, wy + 0.28, ST_SAIL.y), wood)
	_cyl(root, 0.22, 0.22, 0.95, Vector3(ST_SAIL.x, wy + 0.72, ST_SAIL.y),
		dark, Vector3(0, 0, PI / 2.0))
	_beam_local(root, Vector3(ST_SAIL.x, wy + 0.8, ST_SAIL.y),
		Vector3(0, 6.4, 0.15), 0.03, Color(0.55, 0.45, 0.30))
	# Cabestan d'ancre a la proue, chaine vers l'etrave.
	var ay := deck_y(ST_ANCHOR.y)
	_cyl(root, 0.42, 0.58, 1.05, Vector3(0, ay + 0.52, ST_ANCHOR.y), wood)
	_cyl(root, 0.62, 0.62, 0.16, Vector3(0, ay + 1.08, ST_ANCHOR.y), dark)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		_beam_local(root, Vector3(0, ay + 0.95, ST_ANCHOR.y),
			Vector3(cos(a) * 1.05, ay + 0.95, ST_ANCHOR.y + sin(a) * 1.05), 0.045, wood)
	_beam_local(root, Vector3(0, ay + 0.7, ST_ANCHOR.y),
		Vector3(0, deck_y(-9.2) + 0.25, -9.2), 0.05, dark)
	# Trappe de reparation tribord : cadre, planches, seau.
	var ry := deck_y(ST_REPAIR.y)
	_box(root, Vector3(1.15, 0.14, 1.15), Vector3(ST_REPAIR.x, ry + 0.07, ST_REPAIR.y), dark)
	_box(root, Vector3(0.95, 0.10, 0.30), Vector3(ST_REPAIR.x, ry + 0.18, ST_REPAIR.y - 0.25), wood, Vector3(0, 0.25, 0))
	_box(root, Vector3(0.95, 0.10, 0.30), Vector3(ST_REPAIR.x, ry + 0.28, ST_REPAIR.y + 0.18), wood, Vector3(0, -0.18, 0))
	_cyl(root, 0.24, 0.18, 0.38, Vector3(ST_REPAIR.x - 0.85, ry + 0.19, ST_REPAIR.y + 0.55),
		Color(0.50, 0.40, 0.30))
	# Escaliers lateraux du chateau arriere, marches visibles.
	for side in [-1.0, 1.0]:
		for i in 9:
			var t := float(i) / 8.0
			var z := lerpf(4.50, 6.40, t)
			var y := lerpf(deck_y(4.35), 6.28, (z - 4.35) / 2.1)
			_box(root, Vector3(0.88, 0.14, 0.34), Vector3(side * 2.88, y - 0.07, z), wood)
		_box(root, Vector3(0.88, 0.14, 0.7), Vector3(side * 2.88, 6.21, 6.60), wood)
		_beam_local(root, Vector3(side * 3.28, deck_y(4.35) + 0.95, 4.40),
			Vector3(side * 3.28, 7.15, 6.45), 0.04, wood)
	# Haubans du grand mat avec enflerchures, des deux bords.
	for side in [-1.0, 1.0]:
		var top := Vector3(0, 11.15, 0.15)
		var a1 := Vector3(side * 3.30, 3.80, -0.95)
		var a2 := Vector3(side * 3.30, 3.80, 1.25)
		_beam_local(root, a1, top, 0.035, Color(0.20, 0.16, 0.12))
		_beam_local(root, a2, top, 0.035, Color(0.20, 0.16, 0.12))
		for i in range(1, 11):
			var t := float(i) / 11.0
			_beam_local(root, a1.lerp(top, t), a2.lerp(top, t), 0.022,
				Color(0.45, 0.36, 0.24))

	_merge_props(root)

func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _cached_mat(col)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float,
		pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.material = _cached_mat(col)
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _build_viewmodel() -> void:
	# Ancre de main d'origine : Vector3(0.35, -0.25, -0.5).
	hand_anchor = Node3D.new()
	hand_anchor.name = "HandAnchor"
	hand_anchor.position = Vector3(0.35, -0.25, -0.5)
	m.cam.add_child(hand_anchor)
	# Pistolet et Eye of Reach : les scripts d'origine, tels quels.
	var pistol: Node3D = load("res://scripts/player/Pistol.gd").new()
	pistol.name = "PistolInstance"
	hand_anchor.add_child(pistol)
	view_nodes["pistol"] = pistol
	var sniper: Node3D = load("res://scripts/player/Sniper.gd").new()
	sniper.name = "SniperInstance"
	hand_anchor.add_child(sniper)
	view_nodes["sniper"] = sniper
	# Sabre, ajout de la refonte conservé en touche 3.
	var saber := Node3D.new()
	_box(saber, Vector3(0.012, 0.055, 0.78), Vector3(0, 0.10, -0.42),
		Color(0.78, 0.82, 0.86), Vector3(-0.12, 0, 0))
	_box(saber, Vector3(0.10, 0.02, 0.10), Vector3(0, 0.0, -0.04),
		Color(0.72, 0.55, 0.20))
	_box(saber, Vector3(0.04, 0.05, 0.16), Vector3(0, -0.02, 0.06),
		Color(0.20, 0.12, 0.07))
	saber.position = Vector3(-0.05, -0.03, 0.10)
	saber.rotation = Vector3(0.3, -0.25, 0.15)
	saber.visible = false
	hand_anchor.add_child(saber)
	view_nodes["saber"] = saber
	_build_held_items()
	# Vignette de lunette d'origine (ScopeOverlay.gd), longue-vue et sniper.
	var scope_layer := CanvasLayer.new()
	scope_layer.layer = 5
	add_child(scope_layer)
	scope_overlay = load("res://scripts/ui/ScopeOverlay.gd").new()
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.visible = false
	scope_layer.add_child(scope_overlay)

func _build_held_items() -> void:
	# Objets en main reconstruits d'après _create_held_items de
	# Player.gd : mêmes formes, mêmes couleurs, mêmes positions.
	# Longue-vue : tube laiton incliné, lentille.
	var spy := Node3D.new()
	_cyl(spy, 0.025, 0.035, 0.6, Vector3.ZERO, Color(0.72, 0.55, 0.2),
		Vector3(0, 0, deg_to_rad(15)))
	_cyl(spy, 0.04, 0.04, 0.04, Vector3(0, 0.29, 0), Color(0.6, 0.45, 0.15),
		Vector3(0, 0, deg_to_rad(15)))
	spy.scale = Vector3(0.6, 0.6, 0.6)  # tube d'origine trop envahissant en main
	spy.visible = false
	hand_anchor.add_child(spy)
	view_nodes["spyglass"] = spy
	# Boussole : boîtier laiton, cadran crème, aiguille rouge nord.
	var comp := Node3D.new()
	_cyl(comp, 0.06, 0.06, 0.02, Vector3.ZERO, Color(0.65, 0.5, 0.2))
	_cyl(comp, 0.052, 0.052, 0.005, Vector3(0, 0.012, 0), Color(0.92, 0.9, 0.82))
	compass_needle = Node3D.new()
	compass_needle.position.y = 0.012
	comp.add_child(compass_needle)
	_box(compass_needle, Vector3(0.005, 0.008, 0.045), Vector3(0, 0, -0.022),
		Color(0.85, 0.12, 0.1))
	_box(compass_needle, Vector3(0.005, 0.008, 0.045), Vector3(0, 0, 0.022),
		Color(0.2, 0.2, 0.5))
	comp.rotation_degrees = Vector3(-30, 0, 5)
	comp.position = Vector3(0.0, 0.05, 0.08)
	comp.scale = Vector3(1.3, 1.3, 1.3)
	comp.visible = false
	hand_anchor.add_child(comp)
	view_nodes["compass"] = comp
	# Lanterne : anse, anneaux, verre, flamme et vraie lumière.
	var lant := Node3D.new()
	_cyl(lant, 0.008, 0.008, 0.12, Vector3(0, 0.15, 0), Color(0.3, 0.25, 0.15),
		Vector3(0, 0, deg_to_rad(90)))
	_cyl(lant, 0.04, 0.04, 0.01, Vector3(0, 0.09, 0), Color(0.25, 0.2, 0.1))
	_cyl(lant, 0.04, 0.04, 0.01, Vector3(0, -0.04, 0), Color(0.25, 0.2, 0.1))
	_cyl(lant, 0.035, 0.035, 0.12, Vector3(0, 0.025, 0), Color(0.9, 0.85, 0.6, 0.25))
	lantern_flame = MeshInstance3D.new()
	var fs := SphereMesh.new()
	fs.radius = 0.015
	fs.height = 0.03
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.3, 0.25, 0.15)
	fs.material = fmat
	lantern_flame.mesh = fs
	lantern_flame.position.y = 0.02
	lant.add_child(lantern_flame)
	lantern_light = OmniLight3D.new()
	lantern_light.light_color = Color(1.0, 0.85, 0.5)
	lantern_light.light_energy = 0.0
	lantern_light.omni_range = 15.0
	lantern_light.omni_attenuation = 1.0
	lantern_light.position.y = 0.25
	lant.add_child(lantern_light)
	lant.visible = false
	hand_anchor.add_child(lant)
	view_nodes["lantern"] = lant
	# Seau : corps bois, deux cerclages, anse, échelle 2 comme l'original.
	var bucket := Node3D.new()
	_cyl(bucket, 0.06, 0.045, 0.1, Vector3.ZERO, Color(0.5, 0.4, 0.3))
	_cyl(bucket, 0.062, 0.062, 0.008, Vector3(0, 0.03, 0), Color(0.35, 0.35, 0.3))
	_cyl(bucket, 0.062, 0.062, 0.008, Vector3(0, -0.02, 0), Color(0.35, 0.35, 0.3))
	_cyl(bucket, 0.004, 0.004, 0.1, Vector3(0, 0.08, 0), Color(0.35, 0.35, 0.3),
		Vector3(0, 0, deg_to_rad(90)))
	bucket.scale = Vector3(2.0, 2.0, 2.0)
	bucket.position = Vector3(0.0, 0.0, 0.05)
	bucket.visible = false
	hand_anchor.add_child(bucket)
	view_nodes["bucket"] = bucket
	# Carte : parchemin incliné, îles et forts marqués. L'original
	# rendait le terrain 2000 m dans un SubViewport ; ici la carte
	# montre notre mer CTF, même usage, même posture en main.
	var map_obj := Node3D.new()
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.35, 0.25)
	qm.material = m.mat(Color(0.85, 0.78, 0.58), 0.95)
	quad.mesh = qm
	quad.rotation_degrees = Vector3(180, 0, 0)
	map_obj.add_child(quad)
	for isl in m.islands:
		var dot := MeshInstance3D.new()
		var dm := SphereMesh.new()
		dm.radius = 0.012
		dm.height = 0.006
		dm.material = m.mat(Color(0.35, 0.55, 0.25), 0.9)
		dot.mesh = dm
		dot.position = Vector3(clampf(isl.pos.x / 900.0, -0.15, 0.15),
			clampf(-isl.pos.y / 900.0, -0.10, 0.10), 0.004)
		map_obj.add_child(dot)
	for team in 2:
		var mark := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.02, 0.02, 0.006)
		mm.material = m.mat(m.TEAM_COLORS[team], 0.8)
		mark.mesh = mm
		mark.position = Vector3(clampf(m.bases[team].x / 900.0, -0.15, 0.15),
			clampf(-m.bases[team].y / 900.0, -0.10, 0.10), 0.004)
		map_obj.add_child(mark)
	map_obj.position = Vector3(-0.2, 0.05, 0.0)
	map_obj.rotation_degrees = Vector3(-40, 0, 5)
	map_obj.visible = false
	hand_anchor.add_child(map_obj)
	view_nodes["map"] = map_obj
	# Banane en main : capsule jaune inclinée à 45 degrés.
	var fruit := Node3D.new()
	var cap := MeshInstance3D.new()
	var cm2 := CapsuleMesh.new()
	cm2.radius = 0.02
	cm2.height = 0.12
	cm2.material = m.mat(Color(1.0, 0.9, 0.2), 0.8)
	cap.mesh = cm2
	cap.rotation_degrees.z = 45
	fruit.add_child(cap)
	fruit.visible = false
	hand_anchor.add_child(fruit)
	view_nodes["fruit"] = fruit

func _build_wheel() -> void:
	# Roue d'objets d'origine, script tel quel : Tab maintenu,
	# souris pour choisir, relâcher pour équiper.
	wheel = load("res://scripts/ui/ItemWheel.gd").new()
	add_child(wheel)
	wheel.item_selected.connect(_on_item_selected)

func _on_item_selected(item_name: String) -> void:
	if item_name != "" and item_name != equipped:
		last_equipped = equipped
	equip(item_name)

func equip(item_name: String) -> void:
	equipped = item_name
	item_raised = false
	if item_name in weapon_slots:
		active_slot = weapon_slots.find(item_name)
		# Rechargement auto si l'arme rangée était vide, comme l'original.
		if ammo[item_name] <= 0 and reload_left[item_name] <= 0.0:
			reload_wait[item_name] = 0.4
	swap_t = WeaponStats.SWAP_TIME

func _build_pickups() -> void:
	# Bananes et caisses de munitions d'origine, scripts tels quels,
	# posées sur chaque pont et dans chaque fort.
	# Entre les canons, symetriques, hors des stations et des caisses.
	for ship in m.ships:
		_add_pickup("res://scripts/world/AmmoBox.gd", ship.node,
			Vector3(-2.35, deck_y(1.75) + 0.25, 1.75), "ammo")
		_add_pickup("res://scripts/world/Banana.gd", ship.node,
			Vector3(2.35, deck_y(-1.75) + 0.35, -1.75), "food")
	# Forts miroirs : pres de la porte, dans la cour, jamais dans un mur.
	for team in 2:
		var bp: Vector2 = m.bases[team]
		var dir_c := 1.0 if team == 0 else -1.0
		_add_pickup("res://scripts/world/AmmoBox.gd", self,
			Vector3(bp.x + dir_c * 6.5, 6.2, bp.y + 1.6), "ammo")
		_add_pickup("res://scripts/world/Banana.gd", self,
			Vector3(bp.x + dir_c * 6.5, 6.3, bp.y - 1.6), "food")

func _add_pickup(script_path: String, parent: Node, pos: Vector3, kind: String) -> void:
	var node: Node3D = load(script_path).new()
	node.position = pos
	parent.add_child(node)
	pickups.append({"node": node, "kind": kind, "respawn": 0.0,
		"script": script_path, "parent": parent, "pos": pos})

func nearest_pickup() -> Dictionary:
	var ppos := player_world_pos()
	var best: Dictionary = {}
	var best_d := 2.3
	for pk in pickups:
		if not is_instance_valid(pk.node):
			continue
		var d := ppos.distance_to((pk.node as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = pk.duplicate()
			best["dist"] = d
	return best

# Méthodes appelées par Banana.gd et AmmoBox.gd d'origine.
func add_banana(amount: int = 1) -> void:
	fruit_count += amount
	m._show_msg("Banane ramassée (%d)." % fruit_count)

func refill_ammo() -> void:
	ammo = {"pistol": 1, "sniper": 1}
	reload_left = {"pistol": 0.0, "sniper": 0.0}
	reload_wait = {"pistol": 0.0, "sniper": 0.0}
	m._show_msg("Munitions refaites.")
	m._play_ui("ui_switch")


func _build_hud() -> void:
	# HUD d'origine restauré : santé et munitions en haut à gauche,
	# heure et coordonnées en haut à droite, interaction au centre bas,
	# crosshair carré 4x4. Score, objectif et minimap de la refonte
	# restent, réduits, pour le mode CTF.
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
		m.minimap.position = Vector2(-192, 86)
	if m.score_label:
		m.score_label.add_theme_font_size_override("font_size", 22)
	if m.objective_label:
		m.objective_label.add_theme_font_size_override("font_size", 16)
	var layer: CanvasLayer = m.hud_layer
	# Santé en haut à gauche, comme HUD.tscn d'origine.
	if m.hp_bar:
		m.hp_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		m.hp_bar.position = Vector2(20, 20)
		m.hp_bar.custom_minimum_size = Vector2(260, 14)
		m.hp_bar.size = Vector2(260, 14)
		var hp_bg := StyleBoxFlat.new()
		hp_bg.bg_color = Color(0.03, 0.07, 0.11, 0.72)
		hp_bg.corner_radius_top_left = 7
		hp_bg.corner_radius_top_right = 7
		hp_bg.corner_radius_bottom_left = 7
		hp_bg.corner_radius_bottom_right = 7
		m.hp_bar.add_theme_stylebox_override("background", hp_bg)
		var hp_fill := StyleBoxFlat.new()
		hp_fill.bg_color = Color(0.35, 0.85, 0.62)
		hp_fill.corner_radius_top_left = 7
		hp_fill.corner_radius_top_right = 7
		hp_fill.corner_radius_bottom_left = 7
		hp_fill.corner_radius_bottom_right = 7
		m.hp_bar.add_theme_stylebox_override("fill", hp_fill)
	ammo_label = Label.new()
	ammo_label.add_theme_font_size_override("font_size", 24)
	ammo_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	ammo_label.position = Vector2(20, 48)
	layer.add_child(ammo_label)
	time_label = Label.new()
	time_label.add_theme_font_size_override("font_size", 20)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	time_label.position = Vector2(-220, 20)
	time_label.custom_minimum_size = Vector2(200, 26)
	layer.add_child(time_label)
	coord_label = Label.new()
	coord_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	coord_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coord_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	coord_label.position = Vector2(-220, 48)
	coord_label.custom_minimum_size = Vector2(200, 24)
	layer.add_child(coord_label)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.9)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	dot.size = Vector2(4, 4)
	layer.add_child(dot)
	crosshair = Label.new()
	crosshair.visible = false
	layer.add_child(crosshair)
	prompt_label = Label.new()
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 17)
	prompt_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.03, 0.07, 0.11, 0.78)
	pill.corner_radius_top_left = 16
	pill.corner_radius_top_right = 16
	pill.corner_radius_bottom_left = 16
	pill.corner_radius_bottom_right = 16
	pill.border_color = Color(0.55, 0.75, 0.85, 0.35)
	pill.border_width_left = 1
	pill.border_width_right = 1
	pill.border_width_top = 1
	pill.border_width_bottom = 1
	pill.content_margin_left = 18
	pill.content_margin_right = 18
	pill.content_margin_top = 7
	pill.content_margin_bottom = 7
	prompt_label.add_theme_stylebox_override("normal", pill)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-280, -104)
	prompt_label.custom_minimum_size = Vector2(560, 34)
	layer.add_child(prompt_label)
	weapon_label = Label.new()
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 18)
	weapon_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	weapon_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_label.position = Vector2(-330, -64)
	weapon_label.custom_minimum_size = Vector2(300, 28)
	layer.add_child(weapon_label)
	ship_label = Label.new()
	ship_label.add_theme_font_size_override("font_size", 16)
	ship_label.add_theme_color_override("font_color", Color(0.88, 0.84, 0.74))
	ship_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ship_label.position = Vector2(18, -52)
	layer.add_child(ship_label)


func _setup_audio() -> void:
	# walk.mp3 et underwater.mp3 d'origine, enfin utilisés.
	m.sounds["shoot"] = load("res://assets/sounds/player/shoot.mp3")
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
	under_player.volume_db = -40.0
	add_child(under_player)

# Menu, pause, fin : les boucles pas et sous l'eau ne restent pas
# bloquees, le ducking ambiance repasse a l'air libre.
func stop_loop_audio() -> void:
	if walk_player and walk_player.playing:
		walk_player.stop()
	if under_player and under_player.playing:
		under_player.stop()
	underwater_audio_on = false
	if m and m.has_method("set_underwater_audio"):
		m.set_underwater_audio(false)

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
				"node": node, "local": Vector3(1.1 if i == 0 else -1.1,
				3.2, -2.6 + i * 5.2), "world": Vector3.ZERO,
				"hp": 60.0, "shoot_t": rng.randf_range(1.0, 3.0),
				"patrol_t": rng.randf() * 4.0, "target": Vector3.ZERO,
				"respawn": 0.0, "role": "patrouille", "slot": i})
	for team in 2:
		for i in 3:
			var node := _humanoid(team)
			add_child(node)
			var bp: Vector2 = m.bases[team]
			var dir_c := 1.0 if team == 0 else -1.0
			var start := Vector3(bp.x + dir_c * 6.0,
				6.0, bp.y + (i - 1) * 3.2)
			crew.append({"team": team, "ship": -1, "fort": team,
				"node": node, "local": Vector3.ZERO, "world": start,
				"hp": 60.0, "shoot_t": rng.randf_range(1.0, 3.0),
				"patrol_t": rng.randf() * 4.0, "target": start,
				"respawn": 0.0, "role": "garde", "slot": i})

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
		# Equipage coherent : reparation et seau si la coque prend
		# l'eau, canon du bord engage, sinon patrouille par couloir.
		c.patrol_t -= dt
		if c.ship >= 0:
			var ship0: Dictionary = m.ships[c.ship]
			if float(ship0.get("water", 0.0)) > 18.0 and int(c.slot) == 0:
				c.role = "seau"
				c.target = Vector3(ST_REPAIR.x - 0.9, 0, ST_REPAIR.y)
				if Vector2(c.local.x, c.local.z).distance_to(
						Vector2(c.target.x, c.target.z)) < 1.1:
					ship0["water"] = maxf(0.0, float(ship0.water) - 9.0 * dt)
			elif ship0.hp < 82.0 and int(c.slot) == 1:
				c.role = "reparation"
				c.target = Vector3(ST_REPAIR.x - 0.9, 0, ST_REPAIR.y + 0.9)
				if Vector2(c.local.x, c.local.z).distance_to(
						Vector2(c.target.x, c.target.z)) < 1.1:
					ship0.hp = minf(100.0, ship0.hp + 1.6 * dt)
					ship0.sail_hp = minf(100.0, ship0.sail_hp + 1.0 * dt)
			elif c.patrol_t <= 0.0:
				c.patrol_t = rng.randf_range(3.5, 6.5)
				c.role = "patrouille"
				var posts := [Vector3(1.1, 0, -5.6), Vector3(-1.1, 0, -2.6),
					Vector3(1.1, 0, 0.9), Vector3(-1.1, 0, 2.6),
					Vector3(0.9, 0, -7.6), Vector3(-0.9, 0, 1.2)]
				c.target = posts[rng.randi() % posts.size()]
		elif c.patrol_t <= 0.0:
			c.patrol_t = rng.randf_range(3.0, 6.0)
			if c.ship >= 0:
				c.target = Vector3(rng.randf_range(-2.2, 2.2), 0,
					rng.randf_range(-6.2, 3.0))
			else:
				var bp: Vector2 = m.bases[c.fort]
				var dir_c := 1.0 if c.fort == 0 else -1.0
				c.target = Vector3(bp.x + dir_c * rng.randf_range(1.0, 8.0), 5.95,
					bp.y + rng.randf_range(-6.5, 6.5))
				c.target = m.resolve_colliders(c.target, 0.42)
		var speed := 1.9 if c.role in ["seau", "reparation"] else 1.55
		if c.ship >= 0:
			var d: Vector3 = c.target - c.local
			d.y = 0
			if d.length() > 0.35:
				c.local += d.normalized() * speed * dt
				c.local = resolve_deck_obstacles(c.local, 0.34)
				c.local.x = clampf(c.local.x,
					-deck_half_width(c.local.z) + 0.42,
					deck_half_width(c.local.z) - 0.42)
				c.local.z = clampf(c.local.z, -8.6, 4.1)
			c.local.y = deck_y(c.local.z)
			pos = crew_world_pos(c)
			node.position = pos
			var ship: Dictionary = m.ships[c.ship]
			if d.length() > 0.35:
				node.rotation.y = -ship.heading + atan2(d.x, d.z)
		else:
			var path := nav_path(c.world, c.target)
			var goal: Vector3 = path[1] if path.size() > 1 else c.target
			var d2: Vector3 = goal - c.world
			d2.y = 0
			if d2.length() > 0.5:
				c.world += d2.normalized() * speed * dt
				c.world = m.resolve_colliders(c.world, 0.42)
				node.rotation.y = atan2(-d2.x, -d2.z)
			c.world.y = ground_height(Vector2(c.world.x, c.world.z))
			# Gardes solides : donjon, batiments et murs les arretent,
			# le navmesh disque seul les laissait traverser.
			c.world = m.resolve_colliders(c.world, 0.42)
			node.position = c.world
			pos = c.world
		# Tir sur le joueur si ennemi, à portée, pas dans le menu.
		c.shoot_t -= dt
		if c.team == 1 and m.game_state == "playing" and dead_t <= 0.0:
			var dist := pos.distance_to(ppos)
			# Ligne de vue reelle : murs, arbres, iles, pas sur plongeur.
			var eye_under: bool = eye_pos().y < m.wave_height(
				Vector2(ppos.x, ppos.z), m.time) - 0.1
			var blocked: bool = m.Logic.segment_blocked(
				Vector2(pos.x, pos.z), Vector2(ppos.x, ppos.z), m.islands) \
				or m.segment_blocked_colliders(
					pos + Vector3(0, 1.4, 0), ppos + Vector3(0, 1.2, 0))
			if dist < 42.0 and dist > 2.0 and c.shoot_t <= 0.0 \
					and not eye_under and not blocked:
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
	health_hide_t = 5.0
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
		# Quai praticable : u vers le centre, v lateral, plancher 1,95.
		var dir_c := 1.0 if team == 0 else -1.0
		var u := dir_c * (p.x - bp.x)
		var v := p.y - bp.y
		if u > 13.0 and u < 45.5 and absf(v - 15.0) < 3.8:
			best = maxf(best, 1.95)
	return best

func player_world_pos() -> Vector3:
	if mode == "deck" or mode == "climb":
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
	if wheel and wheel.is_open:
		return false  # la roue d'origine gère la souris
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = SettingsManager.mouse_sensitivity
		if item_raised and equipped == "spyglass":
			sens *= 0.35  # comme l'original
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, -1.35, 1.35)
		return true
	if event is InputEventMouseButton:
		if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
				and not m.touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				attack()
			elif equipped in ["map", "spyglass", "compass"]:
				item_raised = false
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			# Clic droit maintenu : viser, comme l'original.
			if equipped in ["lantern", "pistol", "sniper"]:
				if not (equipped in weapon_slots and reload_left[equipped] > 0.0):
					item_raised = event.pressed
			return true
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			equip("pistol")
			return true
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			equip("sniper")
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F, KEY_E:
				interact()
				return true
			KEY_1:
				equip("pistol")
				return true
			KEY_2:
				equip("sniper")
				return true
			KEY_3:
				equip("saber")
				return true
			KEY_G:
				if station == "cannon":
					launch_from_cannon()
				return true
			KEY_R:
				start_reload()
				return true
			KEY_X:
				# Ranger / ressortir l'objet, comme l'original.
				if equipped == "":
					equip(last_equipped if last_equipped != "" else "pistol")
				else:
					last_equipped = equipped
					equip("")
				return true
			KEY_B:
				equip("fruit")
				_use_fruit()
				return true
	return false

func start_reload() -> void:
	if equipped in weapon_slots and ammo[equipped] < 1 \
			and reload_left[equipped] <= 0.0 and reload_wait[equipped] <= 0.0:
		reload_wait[equipped] = 0.01

func _use_fruit() -> void:
	# Banane d'origine : +40 PV, animation vers la bouche.
	if fruit_count <= 0:
		m._show_msg("Plus de banane.")
		return
	fruit_count -= 1
	hp = clampf(hp + 40.0, 0.0, 100.0)
	health_hide_t = 5.0
	m._show_msg("Banane mangée, +40 PV (%d restantes)." % fruit_count)
	var node: Node3D = view_nodes.get("fruit")
	if node:
		var tw := create_tween()
		tw.tween_property(node, "position", Vector3(-0.35, 0.15, 0.35), 0.4) \
			.set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.2)
		tw.tween_property(node, "position", Vector3.ZERO, 0.3) \
			.set_ease(Tween.EASE_IN)


func attack() -> void:
	if dead_t > 0.0 or station == "helm" or station == "sail":
		return
	if station == "cannon":
		fire_cannon()
		return
	if swap_t > 0.0:
		return
	match equipped:
		"pistol", "sniper":
			_fire_weapon(equipped)
		"saber":
			_swing_saber()
		"lantern":
			lantern_on = not lantern_on
			_sync_lantern()
		"bucket":
			# Seau : ecoper l'eau de cale sur le pont, remplir en nage.
			if bucket_cooldown <= 0.0:
				bucket_cooldown = 0.9
				if mode == "deck":
					var bship: Dictionary = m.ships[deck_ship]
					if float(bship.get("water", 0.0)) > 0.5:
						bship["water"] = maxf(0.0, float(bship.water) - 16.0)
						m._show_msg("Seau vide par-dessus bord : eau %d %%" % int(bship.water))
						m._play("splash", player_world_pos(), -9.0)
			var node: Node3D = view_nodes.get("bucket")
			if node:
				var tw := create_tween()
				tw.tween_property(node, "rotation_degrees:x", -60.0, 0.2)
				tw.tween_property(node, "rotation_degrees:x", 15.0, 0.15)
				tw.tween_property(node, "rotation_degrees:x", 0.0, 0.25)
			if mode == "swim":
				m._play("splash", player_world_pos(), -8.0)
		"spyglass", "compass", "map":
			item_raised = true
		"fruit":
			_use_fruit()

func _sync_lantern() -> void:
	if lantern_light:
		lantern_light.light_energy = 4.0 if lantern_on else 0.0
	if lantern_flame:
		var mat := lantern_flame.material_override as StandardMaterial3D
		if mat == null:
			mat = (lantern_flame.mesh as SphereMesh).material as StandardMaterial3D
		if mat:
			mat.emission_enabled = lantern_on
			mat.emission = Color(1.0, 0.85, 0.4)
			mat.emission_energy_multiplier = 2.0 if lantern_on else 0.0
			mat.albedo_color = Color(1.0, 0.85, 0.4) if lantern_on \
				else Color(0.3, 0.25, 0.15)

func _fire_weapon(w_name: String) -> void:
	# Stats d'origine lues dans WeaponStats, rien d'inventé.
	var stats: Dictionary = WeaponStats.WEAPONS[w_name]
	if reload_left[w_name] > 0.0 or fire_left[w_name] > 0.0:
		return
	# Pas de tir en sprint au sol, comme l'original.
	if Input.is_key_pressed(KEY_SHIFT) and station == "":
		var iv := move_input()
		if iv.length() > 0.1 and mode != "swim":
			return
	if ammo[w_name] <= 0:
		item_raised = false
		reload_wait[w_name] = 0.4
		return
	ammo[w_name] -= 1
	fire_left[w_name] = float(stats.fire_delay)
	recoil_t = 0.0
	pitch = clampf(pitch + (0.05 if w_name == "sniper" else 0.035), -1.35, 1.35)
	m.add_cam_shake(0.30 if w_name == "sniper" else 0.22)
	# Son de tir d'origine, shoot.mp3.
	m._play("shoot", eye_pos(), -5.0)
	var from := eye_pos()
	var dir := look_dir()
	if not item_raised:
		# Tir à la hanche imprécis, visée précise, comme l'original.
		var spread := 0.05
		dir = (dir + Vector3(rng.randf_range(-spread, spread),
			rng.randf_range(-spread, spread),
			rng.randf_range(-spread, spread))).normalized()
	m._burst(from + dir * 0.8, Color(1, 0.78, 0.42), 8, 3.0)
	_spawn_tracer(from, from + dir * float(stats.ray_dist))
	var best: Dictionary = {}
	var best_t := float(stats.ray_dist)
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
	# Occlusion monde : un mur, un arbre ou un rocher arrete la balle.
	if not best.is_empty() and m.segment_blocked_colliders(
			from, from + dir * best_t):
		best = {}
	if not best.is_empty():
		damage_crew(best, float(stats.damage))
	else:
		for ship in m.ships:
			if ship.team == 0:
				continue
			var c3 := Vector3(ship.pos.x, 3.2, ship.pos.y)
			var t2 := (c3 - from).dot(dir)
			if t2 > 0.5 and t2 < float(stats.ray_dist) \
					and (from + dir * t2).distance_to(c3) < 5.5 \
					and not m.segment_blocked_colliders(from, from + dir * t2):
				m._damage(ship, "hull", from + dir * t2, 0)
				break
	# Rechargement automatique après le tir, son décalé de 0,4 s,
	# exactement comme _try_fire_weapon d'origine.
	item_raised = false
	reload_wait[w_name] = 0.4

func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	# Traceur blanc émissif d'origine.
	var mi := MeshInstance3D.new()
	var cap := CylinderMesh.new()
	cap.top_radius = 0.015
	cap.bottom_radius = 0.015
	cap.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cap.material = mat
	mi.mesh = cap
	mi.scale.y = 0.5
	add_child(mi)
	mi.look_at_from_position(from, to)
	mi.rotate_object_local(Vector3.RIGHT, PI / 2)
	var dist := from.distance_to(to)
	var tw := create_tween()
	tw.tween_property(mi, "global_position", to,
		clampf(dist / 500.0, 0.05, 0.3)).from(from)
	tw.tween_callback(mi.queue_free)

func _swing_saber() -> void:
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


func cannon_aim_dir() -> Vector3:
	# Traverse et elevation bornees comme un vrai affut : le joueur
	# vise dans le secteur du bord, jamais a travers son propre navire.
	var ship: Dictionary = m.ships[station_ship]
	var side_yaw: float = -ship.heading - cannon_side * PI / 2.0
	var dyaw: float = wrapf(yaw - side_yaw, -PI, PI)
	var clamped_yaw: float = side_yaw + clampf(dyaw, -0.68, 0.68)
	var clamped_pitch: float = clampf(pitch, -0.10, 0.52)
	return Vector3(-sin(clamped_yaw) * cos(clamped_pitch),
		sin(clamped_pitch), -cos(clamped_yaw) * cos(clamped_pitch))

func fire_cannon() -> void:
	if cannon_reload > 0.0 or station != "cannon":
		return
	var ship: Dictionary = m.ships[station_ship]
	if ship.sinking > 0.0:
		return
	cannon_reload = m.Logic.RELOAD_TIME
	ship.reload[cannon_side] = m.Logic.RELOAD_TIME
	ship.recoil_t[cannon_side] = 0.0
	m.stat_shots += 1
	var origin_local := Vector3(cannon_side * 4.55, 3.62, cannon_gz)
	var origin: Vector3 = (ship.node as Node3D).to_global(origin_local)
	var dir := cannon_aim_dir()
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
		"vel": dir * 58.0 + Vector3(ship.vel.x, 0, ship.vel.y) * 0.6,
		"team": ship.team, "owner": 0, "life": 3.0})
	m._muzzle_smoke(origin + dir * 1.2, Vector2(dir.x, dir.z).normalized())
	m._burst(origin + dir * 1.4, Color(1, 0.72, 0.35), 14, 6.0)
	m._play("cannon", origin, -3.0)
	m.add_cam_shake(0.5)
	pitch = clampf(pitch + 0.04, -0.10, 0.52)

func launch_from_cannon() -> void:
	# Canon humain : on se charge dans le fut, visee bornee comme le
	# tir, rechargement du bord consomme. Eau sans degats, pont et
	# sol avec degats de chute selon la vitesse verticale d'impact.
	if station != "cannon" or cannon_reload > 0.0:
		if station == "cannon":
			m._show_msg("Canon en rechargement...")
		return
	var ship: Dictionary = m.ships[station_ship]
	cannon_reload = m.Logic.RELOAD_TIME
	ship.reload[cannon_side] = m.Logic.RELOAD_TIME
	ship.recoil_t[cannon_side] = 0.0
	world_pos = (ship.node as Node3D).to_global(
		Vector3(cannon_side * 4.55, 3.95, cannon_gz))
	fly_vel = cannon_aim_dir() * 38.0 + Vector3(0, 6.5, 0) \
		+ Vector3(ship.vel.x, 0, ship.vel.y) * 0.5
	station = ""
	mode = "fly"
	m._play("cannon", world_pos, -2.0)
	m._burst(world_pos, Color(1, 0.72, 0.35), 18, 7.0)
	m.add_cam_shake(0.8)
	m._show_msg("Canon humain !")

# --- Stations ----------------------------------------------------------

func nearest_station() -> Array:
	# [nom, ship_id, side, gz, libelle, distance] : la plus proche
	# gagne, hauteur comprise, aucun recouvrement au centre d'une zone.
	if mode != "deck" or local_pos.y > 5.2:
		return []
	var ship: Dictionary = m.ships[deck_ship]
	var p := Vector2(local_pos.x, local_pos.z)
	var own: bool = deck_ship == 0
	var cands: Array = []
	if own:
		cands.append(["helm", ST_HELM, 1.45, "F > prendre la barre"])
		cands.append(["sail", ST_SAIL, 1.35,
			"F > treuil des voiles (%d %%)" % int(float(ship.sail_amount) * 100)])
		if ship.hp < 99.5 or ship.sail_hp < 99.5:
			cands.append(["repair", ST_REPAIR, 1.45,
				"F > reparer a la trappe (planches %d)" % planks])
	cands.append(["anchor", ST_ANCHOR, 1.65,
		"F > relever l'ancre au cabestan" if ship.anchored else "F > jeter l'ancre au cabestan"])
	cands.append(["climb", ST_CLIMB, 1.25, "F > grimper au grand mat"])
	for side in [-1.0, 1.0]:
		for gz in [-3.5, 0.0, 3.5]:
			cands.append(["cannon", Vector2(side * 2.25, gz), 1.35,
				"F > servir ce canon", side, gz])
	var best: Array = []
	var best_d := 999.0
	for c in cands:
		var d: float = p.distance_to(c[1])
		if d < float(c[2]) and d < best_d:
			best_d = d
			best = [c[0], deck_ship,
				float(c[4]) if c.size() > 4 else 0.0,
				float(c[5]) if c.size() > 5 else 0.0, c[3], d]
	return best

func nearest_hull_ladder() -> Array:
	# [ship_id, side, distance] depuis l'eau ou le sol, pres d'une
	# echelle de coque visible (z local HULL_LADDER_Z, deux bords).
	if mode != "swim" and mode != "world":
		return []
	var best: Array = []
	var best_d := 2.6
	for ship in m.ships:
		if ship.sinking > 0.0:
			continue
		var local: Vector3 = (ship.node as Node3D).to_local(world_pos)
		for side in [-1.0, 1.0]:
			var d := Vector2(local.x - side * 3.78, local.z - HULL_LADDER_Z).length()
			if d < best_d and local.y < deck_y(HULL_LADDER_Z) + 0.4:
				best_d = d
				best = [ship.id, side, d]
	return best

func interact() -> void:
	if mode == "climb":
		if climb_kind == "hull":
			# En haut de l'echelle de coque : on enjambe le pavois.
			if local_pos.y > deck_y(HULL_LADDER_Z) - 0.55:
				mode = "deck"
				local_pos = Vector3(climb_side * 2.72,
					deck_y(HULL_LADDER_Z), HULL_LADDER_Z)
				vel_y = 0.0
				m._show_msg("A bord !")
			else:
				mode = "swim"
				world_pos = player_world_pos()
				m._show_msg("Retour a l'eau.")
		elif local_pos.y > 10.7:
			# Sommet du mat : on passe sur la hune, la vigie.
			mode = "deck"
			local_pos = Vector3(0, 11.46, 0.15)
			vel_y = 0.0
			m._show_msg("Vigie : la mer entiere sous les yeux.")
		else:
			mode = "deck"
			local_pos.x = 1.05
			vel_y = 0.0
		return
	if station != "":
		station = ""
		return
	# Echelle de coque depuis l'eau : prioritaire sur les pickups.
	var ladder := nearest_hull_ladder()
	if not ladder.is_empty():
		deck_ship = int(ladder[0])
		climb_side = float(ladder[1])
		climb_kind = "hull"
		mode = "climb"
		var ship_l: Dictionary = m.ships[deck_ship]
		var local_l: Vector3 = (ship_l.node as Node3D).to_local(world_pos)
		local_pos = Vector3(climb_side * 3.72,
			clampf(local_l.y, 0.1, deck_y(HULL_LADDER_Z)), HULL_LADDER_Z)
		m._show_msg("Echelle de coque : Z monter, S descendre, F enjamber.")
		return
	var st := nearest_station()
	var pk := nearest_pickup()
	# Le plus proche gagne : une banane ne masque plus une station.
	if not pk.is_empty() and (st.is_empty() or float(pk.dist) < float(st[5])):
		(pk.node as Node).interact(self)
		if pk.kind == "food" and not is_instance_valid(pk.node):
			pk.respawn = 30.0
		return
	if st.is_empty():
		return
	var ship: Dictionary = m.ships[int(st[1])]
	station_ship = int(st[1])
	match String(st[0]):
		"anchor":
			# Cabestan : la manoeuvre prend une seconde, pas un clic.
			ship["anchor_target"] = not bool(ship.anchored)
			ship["anchor_t"] = 1.1
			m._show_msg("Cabestan : ancre en cours de manoeuvre...")
			m._play_ui("ui_switch")
		"climb":
			mode = "climb"
			climb_kind = "mast"
			local_pos = Vector3(0, deck_y(ST_CLIMB.y), ST_CLIMB.y)
			m._show_msg("Echelle du grand mat : Z monter, S descendre, F hune ou lacher.")
		"repair":
			if planks <= 0 and ship.hp < 60.0:
				m._show_msg("Plus de planches : la reparation sera lente.")
			station = "repair"
			local_pos = Vector3(ST_REPAIR.x - 0.95, deck_y(ST_REPAIR.y), ST_REPAIR.y)
			repair_acc = 0.0
		"helm":
			station = "helm"
			local_pos = Vector3(0, deck_y(3.72), 3.72)
		"sail":
			station = "sail"
			local_pos = Vector3(ST_SAIL.x + 0.85, deck_y(ST_SAIL.y), ST_SAIL.y)
		"cannon":
			station = "cannon"
			cannon_side = float(st[2])
			cannon_gz = float(st[3])
			local_pos = Vector3(cannon_side * 1.80, deck_y(cannon_gz), cannon_gz)
			# Regarder vers le travers du bord servi.
			yaw = -ship.heading - cannon_side * PI / 2.0
			pitch = clampf(pitch, 0.02, 0.40)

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
			* m.Logic.sail_speed_factor(ship.sail_hp) \
			* clampf(1.0 - float(ship.get("water", 0.0)) / 260.0, 0.55, 1.0)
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

func _update_ship_states(dt: float) -> void:
	# Eau de cale, manoeuvre d'ancre et reparation canalisee.
	for ship in m.ships:
		if ship.sinking > 0.0:
			continue
		if float(ship.get("anchor_t", 0.0)) > 0.0:
			ship["anchor_t"] = float(ship.anchor_t) - dt
			if float(ship.anchor_t) <= 0.0:
				ship.anchored = bool(ship.anchor_target)
				if ship.id == 0:
					m._show_msg("Ancre relevee, on appareille !" if not ship.anchored
						else "Ancre jetee, navire au mouillage.")
		var water := float(ship.get("water", 0.0))
		if ship.hp < 55.0:
			water = minf(100.0, water + (55.0 - ship.hp) / 55.0 * 2.4 * dt)
		elif water > 0.0:
			water = maxf(0.0, water - 0.35 * dt)
		ship["water"] = water
		if water >= 100.0:
			ship.hp = maxf(1.0, ship.hp - 1.8 * dt)
	if station == "repair":
		var ship: Dictionary = m.ships[station_ship]
		var rate := 6.5 if planks > 0 else 2.2
		ship.hp = minf(100.0, ship.hp + rate * dt)
		ship.sail_hp = minf(100.0, ship.sail_hp + 4.0 * dt)
		repair_acc += rate * dt
		if repair_acc >= 22.0 and planks > 0:
			repair_acc = 0.0
			planks -= 1
			m._play("hit", eye_pos(), -12.0)
		if ship.hp >= 99.5 and ship.sail_hp >= 99.5:
			station = ""
			m._show_msg("Coque et voiles remises a neuf.")

func update(dt: float) -> void:
	if not active:
		return
	_update_crew(dt)
	cannon_reload = maxf(0.0, cannon_reload - dt)
	bucket_cooldown = maxf(0.0, bucket_cooldown - dt)
	_update_ship_states(dt)
	swing_t += dt
	recoil_t += dt
	swap_t = maxf(0.0, swap_t - dt)
	health_hide_t = maxf(0.0, health_hide_t - dt)
	for w_name in weapon_slots:
		fire_left[w_name] = maxf(0.0, fire_left[w_name] - dt)
		if reload_wait[w_name] > 0.0:
			reload_wait[w_name] -= dt
			if reload_wait[w_name] <= 0.0 and ammo[w_name] < 1:
				reload_left[w_name] = float(WeaponStats.WEAPONS[w_name].reload_delay)
				m._play("reload", eye_pos(), -5.0)
		if reload_left[w_name] > 0.0:
			reload_left[w_name] -= dt
			if reload_left[w_name] <= 0.0:
				ammo[w_name] = 1
	# Respawn des bananes ramassées.
	for pk in pickups:
		if pk.respawn > 0.0:
			pk.respawn -= dt
			if pk.respawn <= 0.0 and not is_instance_valid(pk.node):
				_add_pickup(pk.script, pk.parent, pk.pos, pk.kind)
				pickups.erase(pk)
	if dead_t > 0.0:
		dead_t -= dt
		if dead_t <= 0.0:
			reset_player()
			m._show_msg("De retour sur le pont, capitaine.")
		_update_camera(dt)
		_update_hud()
		return
	# Pas de régénération passive dans l'original : la banane soigne.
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
			# Hisser ne releve plus l'ancre tout seul : cabestan requis.
	var moving := false
	if station == "":
		moving = _move_player(dt)
	_update_flag(dt)
	# Sons de pas : fondu court, pas de coupure nette.
	if walk_player:
		var walk_target := -16.0 if (moving and mode != "swim") else -40.0
		if walk_target > -40.0 and not walk_player.playing:
			walk_player.play()
		walk_player.volume_db = lerpf(walk_player.volume_db,
			walk_target, clampf(dt * 10.0, 0.0, 1.0))
		if walk_target <= -40.0 and walk_player.volume_db < -38.0 \
				and walk_player.playing:
			walk_player.stop()
	# Sous l'eau : hysteresis 0,25 m autour de la houle (la surface
	# oscille, l'ancien seuil unique faisait redemarrer la boucle),
	# fondu, et ducking vent, vagues, musique cote main.
	var eye := eye_pos()
	var water_y: float = m.wave_height(Vector2(eye.x, eye.z), m.time)
	if underwater_audio_on and eye.y > water_y + 0.25:
		underwater_audio_on = false
	elif not underwater_audio_on and eye.y < water_y - 0.25:
		underwater_audio_on = true
	m.set_underwater_audio(underwater_audio_on)
	if under_player:
		if underwater_audio_on and not under_player.playing:
			under_player.play()
		under_player.volume_db = lerpf(under_player.volume_db,
			-10.0 if underwater_audio_on else -40.0,
			clampf(dt * 4.0, 0.0, 1.0))
		if not underwater_audio_on and under_player.volume_db < -38.0 \
				and under_player.playing:
			under_player.stop()
	_update_camera(dt)
	_update_hud()

func _push_out_of_hulls(pos: Vector3) -> Vector3:
	# Coques solides en nage, au sol et en vol bas : on ne traverse
	# plus un navire par dessous. Les echelles de coque restent
	# approchables (couloir libre autour de HULL_LADDER_Z).
	for ship in m.ships:
		if ship.sinking > 0.0:
			continue
		var node := ship.node as Node3D
		var local: Vector3 = node.to_local(pos)
		if local.z < -9.6 or local.z > 8.3:
			continue
		if local.y > deck_y(clampf(local.z, -9.3, 7.9)) - 0.25:
			continue
		var hw := deck_half_width(clampf(local.z, -9.3, 7.9)) + 0.38
		if absf(local.x) < hw and absf(local.z - HULL_LADDER_Z) > 0.85:
			local.x = signf(local.x if absf(local.x) > 0.01 else 1.0) * hw
			pos = node.to_global(local)
	return pos

func _land_on_deck_if_close() -> bool:
	# Atterrissage reel sur un pont, un toit ou la hune en vol ou en
	# saut depuis le monde : pas de touche a tenir, degats de chute.
	for ship in m.ships:
		if ship.sinking > 0.0:
			continue
		var local: Vector3 = (ship.node as Node3D).to_local(world_pos)
		if local.z < -9.4 or local.z > 8.1:
			continue
		if absf(local.x) > deck_half_width(clampf(local.z, -9.3, 7.9)) + 0.15:
			continue
		var ground := deck_ground(local)
		if local.y <= ground + 0.45 and local.y > ground - 1.1:
			var impact := -fly_vel.y if mode == "fly" else -vel_y
			mode = "deck"
			deck_ship = ship.id
			local_pos = Vector3(local.x, ground, local.z)
			local_pos = resolve_deck_obstacles(local_pos)
			vel_y = 0.0
			fly_vel = Vector3.ZERO
			if impact > 15.0:
				damage_player((impact - 15.0) * 1.5)
				m._show_msg("Atterrissage brutal sur le pont !")
			else:
				m._show_msg("A bord !" if ship.team == 0 else "Abordage !")
			return true
	return false

func _move_player(dt: float) -> bool:
	var input_v := move_input()
	var run := Input.is_key_pressed(KEY_SHIFT)
	crouching = Input.is_key_pressed(KEY_CTRL) and mode != "swim"
	var speed := CROUCH if crouching else (RUN if run else WALK)
	if mode == "swim":
		speed = SWIM * (1.35 if run else 1.0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var wish := (right * input_v.x - fwd * input_v.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var jump := Input.is_key_pressed(KEY_SPACE) or touch_jump
	touch_jump = false
	if mode == "climb":
		var climb_v := 0.0
		if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			climb_v += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			climb_v -= 1.0
		if m.touch_mode:
			climb_v += -m.joy_value.y
		climb_v = clampf(climb_v, -1.0, 1.0)
		if climb_kind == "hull":
			local_pos.y = clampf(local_pos.y + climb_v * 2.6 * dt,
				0.05, deck_y(HULL_LADDER_Z) + 0.15)
			local_pos.x = climb_side * 3.72
			local_pos.z = HULL_LADDER_Z
			if local_pos.y >= deck_y(HULL_LADDER_Z) + 0.1 and climb_v > 0.0:
				interact()  # enjambe le pavois en haut
		else:
			local_pos.y = clampf(local_pos.y + climb_v * 3.1 * dt,
				deck_y(ST_CLIMB.y), 11.45)
			local_pos.x = 0.0
			local_pos.z = ST_CLIMB.y
			if jump:
				mode = "deck"
				vel_y = 4.2
				local_pos.x = 1.15 if cos(yaw) >= 0.0 else -1.15
		return climb_v != 0.0
	if mode == "fly":
		fly_vel.y -= GRAVITY * 0.72 * dt
		world_pos += fly_vel * dt
		if _land_on_deck_if_close():
			return true
		world_pos = _push_out_of_hulls(world_pos)
		# Vol solide : murs, tours et arbres arretent le canon humain
		# sous leur top, on passe au-dessus sinon.
		world_pos = m.resolve_colliders(world_pos, 0.42)
		var wy: float = m.wave_height(Vector2(world_pos.x, world_pos.z), m.time)
		var gy := ground_height(Vector2(world_pos.x, world_pos.z))
		if world_pos.y <= wy + 0.2 and gy < wy:
			mode = "swim"
			world_pos.y = wy - 0.45
			fly_vel = Vector3.ZERO
			m._play("splash", world_pos, -6.0)
			m._burst(world_pos + Vector3(0, 0.6, 0), Color(0.82, 0.94, 0.98), 26, 9.0)
			m._show_msg("Plouf. Echelle de coque a mi-navire, F pour monter.")
		elif world_pos.y <= gy:
			world_pos.y = gy
			if fly_vel.y < -15.0:
				damage_player((-fly_vel.y - 15.0) * 1.5)
			mode = "world"
			vel_y = 0.0
			fly_vel = Vector3.ZERO
		return true
	if mode == "deck":
		var ship: Dictionary = m.ships[deck_ship]
		if ship.sinking > 0.0:
			# Le navire coule sous les pieds : on passe a la mer.
			world_pos = player_world_pos()
			mode = "swim"
			station = ""
			m._show_msg("Le navire coule, a la mer !")
			return true
		var basis_y := Basis(Vector3.UP, ship.heading)
		var local_wish := basis_y * wish
		var prev_y := local_pos.y
		local_pos += local_wish * speed * dt
		local_pos = resolve_deck_obstacles(local_pos)
		var ground := deck_ground(local_pos)
		var grounded: bool = prev_y <= ground + 0.55 and vel_y <= 0.0
		if jump and local_pos.y <= ground + 0.08:
			vel_y = JUMP_VELOCITY
			grounded = false
		vel_y -= GRAVITY * dt
		local_pos.y += vel_y * dt
		var hw := deck_half_width(clampf(local_pos.z, -9.3, 7.9)) - 0.30
		var on_roof: bool = local_pos.y > 5.2 and local_pos.z > 4.5
		var over_edge := (absf(local_pos.x) > hw and not on_roof) \
			or local_pos.z < -9.35 or local_pos.z > 8.05
		if local_pos.y <= ground and not over_edge:
			if vel_y < -14.0 and not grounded:
				damage_player((-vel_y - 14.0) * 1.4)
				m._show_msg("Chute rude sur le pont.")
			local_pos.y = ground
			vel_y = 0.0
			if not on_roof:
				local_pos.x = clampf(local_pos.x, -hw, hw)
			local_pos.z = clampf(local_pos.z, -9.3, 7.95)
		elif over_edge and local_pos.y < ground - 0.35:
			world_pos = player_world_pos()
			mode = "world"
		return input_v.length() > 0.1
	# Monde : iles, forts, nage.
	var ground_w := ground_height(Vector2(world_pos.x, world_pos.z))
	var water_y: float = m.wave_height(Vector2(world_pos.x, world_pos.z), m.time)
	if mode == "swim":
		world_pos += wish * speed * dt
		world_pos = m.resolve_colliders(world_pos, 0.5)
		world_pos = _push_out_of_hulls(world_pos)
		# Surface, plongee Ctrl ou bouton tactile, remontee Espace,
		# souffle limite, fond marin respecte.
		var dive := Input.is_key_pressed(KEY_CTRL) or touch_dive
		var target_y := water_y - 0.55
		if jump:
			target_y = water_y + 0.30
		elif dive:
			target_y = water_y - 3.4
		world_pos.y = lerpf(world_pos.y, target_y, clampf(dt * 2.8, 0.0, 1.0))
		if ground_w > -2.9:
			world_pos.y = maxf(world_pos.y, ground_w + 0.35)
		if eye_pos().y < water_y - 0.15:
			breath -= dt
			if breath <= 0.0:
				breath = 1.5
				damage_player(4.0)
				m._show_msg("Tu manques d'air, remonte avec Espace !")
		else:
			breath = minf(12.0, breath + dt * 7.0)
		# Sortie de l'eau seulement sur une pente douce, pas un mur.
		if ground_w > water_y - 0.45 and ground_w < water_y + 0.55 \
				and world_pos.y < ground_w + 0.55:
			mode = "world"
			world_pos.y = ground_w
			touch_dive = false
		return input_v.length() > 0.1
	world_pos += wish * speed * dt
	world_pos = m.resolve_colliders(world_pos)
	world_pos = _push_out_of_hulls(world_pos)
	if jump and world_pos.y <= ground_w + 0.08:
		vel_y = JUMP_VELOCITY
	vel_y -= GRAVITY * dt
	world_pos.y += vel_y * dt
	if _land_on_deck_if_close():
		return true
	if world_pos.y <= ground_w:
		if vel_y < -15.0:
			damage_player((-vel_y - 15.0) * 1.5)
		world_pos.y = ground_w
		vel_y = 0.0
	if world_pos.y < water_y - 0.65 and ground_w < water_y - 0.65:
		mode = "swim"
		m._play("splash", world_pos, -10.0)
	return input_v.length() > 0.1

func _update_flag(dt: float) -> void:
	var ppos := player_world_pos()
	var p2 := Vector2(ppos.x, ppos.z)
	# Prise du drapeau ennemi à pied, près du mât ou à la mer.
	var enemy: Dictionary = m.logic.flags[1]
	if not carrying and enemy.carrier == -1:
		# Mat du drapeau rouge cote centre de la carte : base - 10 en x.
		var flag_world := Vector2(enemy.pos.x + (-10.0 if not enemy.dropped else 0.0),
			enemy.pos.y)
		if p2.distance_to(flag_world) < 4.2 and (mode != "deck" or enemy.dropped):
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
		var ship_near: bool = m.ships[0].pos.distance_to(m.bases[0]) < 46.0 \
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
	if crouching:
		eye.y -= 0.8  # caméra accroupie d'origine : 1.6 > 0.8
	var input_v := move_input()
	if station == "" and input_v.length() > 0.1 and mode != "swim":
		# Bob d'origine : fréquence 2.0, amplitude 0.08.
		bob_t += dt * TAU * 2.0 * (1.4 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	eye.y += sin(bob_t) * 0.04
	m.cam.position = eye
	m.cam.rotation = Vector3(pitch, yaw, 0)
	if mode == "deck" or mode == "climb":
		var ship: Dictionary = m.ships[deck_ship]
		m.cam.rotation.z = -float(ship.heel) * 0.55
	# FOV d'origine : base réglable 75, sprint +10, longue-vue 20,
	# Eye of Reach visé 40.
	var target_fov: float = SettingsManager.fov
	if item_raised and equipped == "spyglass":
		target_fov = SPYGLASS_FOV
	elif item_raised and equipped == "sniper":
		target_fov = SNIPER_FOV
	elif Input.is_key_pressed(KEY_SHIFT) and input_v.length() > 0.1 \
			and station == "":
		target_fov = SettingsManager.fov + 10.0
	m.cam.fov = lerpf(m.cam.fov, target_fov, dt * 8.0)
	if scope_overlay:
		var scoped := item_raised and equipped in ["spyglass", "sniper"]
		scope_overlay.intensity = lerpf(scope_overlay.intensity,
			1.0 if scoped else 0.0, dt * 8.0)
		scope_overlay.visible = scope_overlay.intensity > 0.01
	if m.cam_shake > 0.001:
		m.cam_shake = maxf(0.0, m.cam_shake - dt * 2.6)
		var sh: float = m.cam_shake * m.cam_shake * 0.10
		m.cam.position += Vector3(sin(m.time * 61.0), sin(m.time * 53.0 + 1.7),
			cos(m.time * 47.0)) * sh
	# Main : un seul objet visible, celui équipé, baissé aux stations.
	for key in view_nodes:
		(view_nodes[key] as Node3D).visible = key == equipped and station == ""
	var sway := sin(bob_t * 0.5) * 0.01
	var dip := -0.5 * clampf(swap_t / WeaponStats.SWAP_TIME, 0.0, 1.0)
	# Arme baissée en sprint, comme l'original.
	var sprint_dip := -1.0 if Input.is_key_pressed(KEY_SHIFT) \
		and input_v.length() > 0.1 and station == "" and mode != "swim" else 0.0
	hand_anchor.position = Vector3(0.35 + sway,
		-0.12 + absf(sin(bob_t)) * 0.015 + dip + sprint_dip, -0.5)
	if item_raised and equipped in ["pistol", "sniper", "spyglass"]:
		hand_anchor.position = Vector3(0.0, -0.16, -0.5)
	# Recul et animation de rechargement d'origine : arme levée,
	# inclinée à -30 degrés pendant reload_delay.
	if equipped in weapon_slots:
		var node: Node3D = view_nodes[equipped]
		var reloading: bool = reload_left[equipped] > 0.0
		node.position.y = lerpf(node.position.y, 0.4 if reloading else 0.0, dt * 10.0)
		node.rotation_degrees.x = lerpf(node.rotation_degrees.x,
			-30.0 if reloading else 0.0, dt * 10.0)
		node.position.z = maxf(0.0, 0.12 - recoil_t * 0.4)
	if equipped == "saber":
		var saber: Node3D = view_nodes["saber"]
		if swing_t < 0.55:
			var t := swing_t / 0.55
			saber.rotation = Vector3(0.3 - sin(t * PI) * 1.5,
				-0.25 - sin(t * PI) * 0.9, 0.15)
		else:
			saber.rotation = Vector3(0.3, -0.25, 0.15)
	if compass_needle:
		compass_needle.rotation.y = yaw  # l'aiguille rouge reste au nord
	if lantern_light and item_raised and equipped == "lantern":
		lantern_light.omni_range = 25.0
	elif lantern_light:
		lantern_light.omni_range = 15.0


func _update_hud() -> void:
	if not prompt_label:
		return
	var st := nearest_station()
	prompt = ""
	if mode == "climb" and climb_kind == "hull":
		prompt = "Echelle de coque : Z monter · S descendre · F enjamber ou redescendre"
	elif mode == "climb":
		prompt = "Mat : Z monter · S descendre · F hune en haut, lacher sinon · Espace sauter"
	elif mode == "fly":
		prompt = "Canon humain !"
	elif station == "helm":
		prompt = "Barre : Q/D gouverner · Z/S voiles · F lâcher"
	elif station == "sail":
		prompt = "Voiles : Z hisser · S carguer · F lâcher"
	elif station == "cannon":
		prompt = "Canon : viser · clic tirer · G se propulser · F lacher" \
			if cannon_reload <= 0.0 else "Canon en rechargement..."
	elif station == "repair":
		var rship: Dictionary = m.ships[station_ship]
		prompt = "Reparation : coque %d %% · planches %d · F arreter" % [int(rship.hp), planks]
	elif not nearest_hull_ladder().is_empty():
		prompt = "F > monter par l'echelle de coque"
	elif not st.is_empty():
		var pk2 := nearest_pickup()
		if not pk2.is_empty() and float(pk2.dist) < float(st[5]):
			prompt = "[F] " + ("PICK UP BANANA" if pk2.kind == "food" else "REPLENISH AMMO")
		else:
			prompt = String(st[4])
	else:
		var pk := nearest_pickup()
		if not pk.is_empty():
			prompt = "[F] " + ("PICK UP BANANA" if pk.kind == "food"
				else "REPLENISH AMMO")
		elif mode == "swim":
			prompt = "Nage : Espace surface · Ctrl plonger · souffle %d s · echelle de coque puis F" % int(ceil(breath))
	prompt_label.text = prompt
	# Munitions d'origine : "1 / ∞" sous la barre de santé.
	if equipped in weapon_slots:
		ammo_label.text = "%d / ∞" % ammo[equipped]
		ammo_label.visible = true
	else:
		ammo_label.visible = false
	# Heure du cycle jour et coordonnées, comme HUD.gd d'origine.
	var t: float = fmod(0.35 + m.time / 480.0, 1.0)
	time_label.text = "%02d:%02d" % [int(t * 24.0), int(fmod(t * 1440.0, 60.0))]
	var pp := player_world_pos()
	coord_label.text = "%d, %d" % [int(pp.x), int(pp.z)]
	# Barre de santé : visible si blessé ou récemment touché, fondu sinon.
	if m.hp_bar:
		m.hp_bar.value = hp
		var target_a := 1.0 if hp < 99.0 or health_hide_t > 0.0 else 0.0
		m.hp_bar.modulate.a = lerpf(m.hp_bar.modulate.a, target_a, 0.08)
	var names := {"pistol": "Pistolet", "sniper": "Eye of Reach",
		"saber": "Sabre", "spyglass": "Longue-vue", "compass": "Boussole",
		"lantern": "Lanterne", "map": "Carte", "bucket": "Seau",
		"fruit": "Banane x%d" % fruit_count, "": ""}
	weapon_label.text = String(names.get(equipped, ""))
	if equipped in weapon_slots and reload_left[equipped] > 0.0:
		weapon_label.text += " · rechargement..."
	if carrying:
		weapon_label.text += " · drapeau rouge porté"
	var ship: Dictionary = m.ships[0]
	ship_label.text = "Coque %d %% · voiles %d %%%s%s" % [int(ship.hp),
		int(float(ship.sail_amount) * 100),
		" · ancre jetee" if ship.anchored else " · %.0f noeuds" % (absf(ship.speed) * 0.9),
		" · eau %d %%" % int(float(ship.get("water", 0.0))) if float(ship.get("water", 0.0)) > 3.0 else ""]


# --- Jolt Physics et NavigationServer (Recast natif) -------------------
# Jolt est le moteur physique intégré à Godot 4.4, activé dans
# project.godot. Il simule les tonneaux libres sur chaque pont.
# NavigationServer3D, basé sur Recast et Detour dans le moteur,
# guide les gardes des forts sur le plateau.

var nav_map: RID
var physics_barrels: Array = []

func _physics_process(_delta: float) -> void:
	# Tonneaux Jolt cinematiques amarres au pont : ils suivent la
	# coque (houle, gite, cap) sans derive physique ni chute a la mer.
	for entry in physics_barrels:
		var ship: Dictionary = m.ships[int(entry.ship)]
		var node := entry.node as RigidBody3D
		var sway := Basis(Vector3.RIGHT, sin(m.time * 1.3 + float(entry.phase)) * 0.03) \
			* Basis(Vector3.BACK, cos(m.time * 1.1 + float(entry.phase)) * 0.03)
		node.global_transform = (ship.node as Node3D).global_transform \
			* Transform3D(sway, entry.local)

func _setup_physics_and_nav() -> void:
	for ship in m.ships:
		# Pont Jolt segmente suivant la tonture reelle, pas une dalle
		# unique qui flottait sous la proue et depassait la coque.
		var body := StaticBody3D.new()
		var zs := [7.6, 5.4, 3.3, 1.2, -1.2, -3.3, -5.4, -7.4, -9.1]
		for k in zs.size() - 1:
			var z0: float = zs[k]
			var z1: float = zs[k + 1]
			var zm := (z0 + z1) * 0.5
			var shape := CollisionShape3D.new()
			var box_shape := BoxShape3D.new()
			box_shape.size = Vector3(deck_half_width(zm) * 1.86, 0.35, absf(z0 - z1) + 0.05)
			shape.shape = box_shape
			shape.position = Vector3(0, deck_y(zm) - 0.18, zm)
			body.add_child(shape)
		# Cabine et mats solides pour la physique.
		for cfg in [[Vector3(4.8, 2.2, 3.6), Vector3(0, 4.85, 6.35)],
				[Vector3(0.55, 11.0, 0.55), Vector3(0, 8.6, -4.5)],
				[Vector3(0.55, 13.0, 0.55), Vector3(0, 9.6, 0.15)],
				[Vector3(0.5, 8.5, 0.5), Vector3(0, 8.0, 4.4)]]:
			var shape2 := CollisionShape3D.new()
			var box2 := BoxShape3D.new()
			box2.size = cfg[0]
			shape2.shape = box2
			shape2.position = cfg[1]
			body.add_child(shape2)
		(ship.node as Node3D).add_child(body)
		for i in 2:
			var barrel := RigidBody3D.new()
			barrel.mass = 18.0
			barrel.freeze = true
			barrel.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			var local := Vector3(-2.3 + i * 0.8, deck_y(-5.9) + 0.48, -5.9)
			barrel.position = local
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
			physics_barrels.append({"node": barrel, "ship": ship.id,
				"local": local, "phase": float(ship.id * 2 + i) * 1.7})
	# Navmesh des plateaux de fort, polygones plats bakes en code.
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
