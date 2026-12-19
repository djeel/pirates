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

const DS := preload("res://scripts/ui/design.gd")
const Items := preload("res://scripts/ctf/assets_items.gd")
const Stations := preload("res://scripts/ctf/assets_stations.gd")
const Characters := preload("res://scripts/ctf/assets_characters.gd")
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
var view_base_pos := {}  # nom > position de repos du noeud
var view_base_rot := {}  # nom > rotation de repos du noeud
var raised_blend := 0.0  # 0 repos bas droite, 1 item leve au centre
var fruit_tween: Tween
var bucket_tween: Tween
var compass_needle: Node3D
var lantern_light: OmniLight3D
var lantern_flame: Node3D
var bucket_handle: Node3D
var bucket_water: Node3D
var scope_overlay: Control
# HUD epure : sante en segments bas gauche, arme et munitions bas
# droite, etat du navire bas gauche, prompt une ligne. Tout en
# fondu contextuel, rien de permanent, pas d'heure ni de coordonnees
# (le soleil et la boussole en main disent ca dans le monde).
var health_bar: Control
var health_alpha := 0.0
var health_hide_t := 0.0
var weapon_show_t := 0.0
var ship_show_t := 0.0
var last_ship_sig := ""
var wheel: CanvasLayer
var pickups: Array = []  # bananes et caisses de munitions du monde
var crosshair: Control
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
# Viewmodel facon Sea of Thieves : ancre bas droite, reculee a
# 0,65 m, echelle reduite par item. Les modeles assets_items sont
# en metres reels (Eye of Reach 1,32 m, seau 0,24 m de diametre) :
# a 0,5 m et echelle 1 ils remplissaient l'ecran. Pas de camera
# viewmodel separee : l'ancre et les echelles compensent le FOV
# monde, les FOV de visee longue-vue et Eye of Reach restent ceux
# d'origine. Pose par item : position, rotation, echelle.
const HAND_REST := Vector3(0.30, -0.28, -0.65)
const VIEW_POSES := {
	"pistol": [Vector3(0.0, 0.0, 0.0), Vector3(0.02, 0.10, 0.02), 0.78],
	"sniper": [Vector3(-0.02, -0.03, -0.06), Vector3(0.01, 0.09, 0.01), 0.57],
	"saber": [Vector3(0.0, 0.03, 0.0), Vector3(-0.05, 0.22, 0.25), 0.66],
	"spyglass": [Vector3(0.02, 0.02, -0.05), Vector3(-0.15, 0.10, 0.0), 0.72],
	"compass": [Vector3(0.0, 0.04, 0.02), Vector3(-0.55, 0.0, 0.05), 0.90],
	"lantern": [Vector3(0.03, 0.15, -0.02), Vector3(0.0, 0.20, 0.0), 0.74],
	"bucket": [Vector3(0.0, -0.01, 0.0), Vector3(0.12, 0.15, 0.0), 0.70],
	"map": [Vector3(-0.27, 0.07, -0.06), Vector3(-0.55, 0.12, 0.03), 0.68],
	"fruit": [Vector3(0.0, 0.10, 0.0), Vector3(0.0, 0.0, 0.28), 0.82],
}
# Ancre quand l'item est leve : visee au centre pour les armes,
# lecture au centre bas pour boussole et carte, lanterne avancee.
# Longue-vue et Eye of Reach descendent sous la lunette.
const HAND_RAISED := {
	"pistol": Vector3(0.0, -0.13, -0.62),
	"sniper": Vector3(0.0, -0.30, -0.68),
	"spyglass": Vector3(0.0, -0.30, -0.68),
	"compass": Vector3(0.0, -0.26, -0.60),
	"map": Vector3(0.27, -0.15, -0.68),
	"lantern": Vector3(0.16, -0.12, -0.66),
}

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

# Butin (butin.gd, branche par main) : mains pleines quand un coffre
# est porte. Tous les hooks fps passent par ce test unique.
func _butin_carrying() -> bool:
	return m != null and m.butin != null and m.butin.player_carrying()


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
	raised_blend = 0.0
	if wheel:
		wheel.current_item = equipped
	carrying = false
	dead_t = 0.0
	breath = 12.0
	_sync_viewmodel_visibility()
	# Spawn : sante, arme et navire visibles un instant, puis fondu.
	health_hide_t = 4.0
	weapon_show_t = 3.0
	ship_show_t = 3.5
	last_ship_sig = ""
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
var _ladder_mesh: ArrayMesh
var _wheel_mesh: ArrayMesh
var _humanoid_meshes := {}
var _wood_mat: Material
var _crew_mat: Material

func _shared_wood_mat() -> Material:
	if _wood_mat == null:
		_wood_mat = m.mat(Color(0.42, 0.29, 0.16), 0.85)
	return _wood_mat

func _append_primitive(st: SurfaceTool, mesh: Mesh,
		pos: Vector3, rot := Vector3.ZERO) -> void:
	st.append_from(mesh, 0, Transform3D(Basis.from_euler(rot), pos))

func _add_wheel(ship: Dictionary) -> void:
	# Barre refaite (assets_stations.gd) : anneau plan XY transversal,
	# manches radiaux coplanaires, rotor pivotant sur l'axe du moyeu (Z).
	var helm: Node3D = Stations.make_helm()
	helm.position = Vector3(0, deck_y(ST_HELM.y), ST_HELM.y)
	(ship.node as Node3D).add_child(helm)
	ship["wheel"] = helm.get_node("wheel_rotor")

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
	# Stations refaites (assets_stations.gd), pivots documentes.
	var wy := deck_y(ST_SAIL.y)
	var winch: Node3D = Stations.make_sail_winch()
	winch.position = Vector3(ST_SAIL.x, wy, ST_SAIL.y)
	root.add_child(winch)
	ship["winch_rotor"] = winch.get_node("winch_rotor")
	_beam_local(root, Vector3(ST_SAIL.x, wy + 0.8, ST_SAIL.y),
		Vector3(0, 6.4, 0.15), 0.03, Color(0.55, 0.45, 0.30))
	var ay := deck_y(ST_ANCHOR.y)
	var capstan: Node3D = Stations.make_anchor_capstan()
	capstan.position = Vector3(0, ay, ST_ANCHOR.y)
	root.add_child(capstan)
	ship["capstan_rotor"] = capstan.get_node("capstan_rotor")
	var ry := deck_y(ST_REPAIR.y)
	var hatch: Node3D = Stations.make_repair_hatch()
	hatch.position = Vector3(ST_REPAIR.x, ry, ST_REPAIR.y)
	root.add_child(hatch)
	var bucket_prop: Node3D = Items.make_bucket()
	bucket_prop.scale = Vector3(1.6, 1.6, 1.6)
	bucket_prop.position = Vector3(ST_REPAIR.x - 0.95, ry + 0.32, ST_REPAIR.y + 0.55)
	root.add_child(bucket_prop)
	var barrel_prop: Node3D = Stations.make_barrel()
	barrel_prop.position = Vector3(2.55, deck_y(-3.4), -3.4)
	root.add_child(barrel_prop)
	var ammo_prop: Node3D = Stations.make_ammo_crate()
	ammo_prop.position = Vector3(-2.35, deck_y(1.75), 1.75)
	root.add_child(ammo_prop)
	var banana_prop: Node3D = Stations.make_banana_crate()
	banana_prop.position = Vector3(2.35, deck_y(-1.75), -1.75)
	root.add_child(banana_prop)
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
	# Modeles refaits assets_items.gd : avant -Z, pivot a la prise.
	# Un noeud par item sous l'ancre, pose et echelle VIEW_POSES,
	# tous masques sauf l'equipe : _sync_viewmodel_visibility est
	# la seule autorite, appelee a l'equipement et a chaque frame.
	hand_anchor = Node3D.new()
	hand_anchor.name = "HandAnchor"
	hand_anchor.position = HAND_REST
	m.cam.add_child(hand_anchor)
	for key in VIEW_POSES:
		var node: Node3D = Items.make_item(key)
		node.position = VIEW_POSES[key][0]
		node.rotation = VIEW_POSES[key][1]
		node.scale = Vector3.ONE * float(VIEW_POSES[key][2])
		node.visible = false
		hand_anchor.add_child(node)
		view_nodes[key] = node
		view_base_pos[key] = node.position
		view_base_rot[key] = node.rotation
	compass_needle = (view_nodes["compass"] as Node3D).get_node("needle")
	lantern_flame = (view_nodes["lantern"] as Node3D).get_node("flame")
	bucket_handle = (view_nodes["bucket"] as Node3D).get_node("handle")
	bucket_water = (view_nodes["bucket"] as Node3D).get_node("water")
	lantern_light = OmniLight3D.new()
	lantern_light.light_color = Color(1.0, 0.85, 0.5)
	lantern_light.light_energy = 0.0
	lantern_light.omni_range = 15.0
	lantern_light.omni_attenuation = 1.0
	lantern_flame.add_child(lantern_light)
	lantern_on = false
	_sync_lantern()
	var scope_layer := CanvasLayer.new()
	scope_layer.layer = 5
	add_child(scope_layer)
	scope_overlay = load("res://scripts/ui/ScopeOverlay.gd").new()
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.visible = false
	scope_layer.add_child(scope_overlay)
	_sync_viewmodel_visibility()


# Un seul item visible : l'equipe, hors station, vivant, mains
# libres. Coffre porte, station ou mort : rien en main.
func _sync_viewmodel_visibility() -> void:
	if hand_anchor:
		hand_anchor.visible = not _butin_carrying() and dead_t <= 0.0
	for key in view_nodes:
		(view_nodes[key] as Node3D).visible = key == equipped \
			and station == "" and dead_t <= 0.0 \
			and not _butin_carrying()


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
	if _butin_carrying():
		return
	if item_name != "" and not view_nodes.has(item_name):
		return
	equipped = item_name
	item_raised = false
	# Roue synchronisee : reselecter un objet apres une bascule
	# clavier l'equipe, au lieu de le ranger sur un etat perime.
	if wheel:
		wheel.current_item = item_name
	if item_name in weapon_slots:
		active_slot = weapon_slots.find(item_name)
		# Rechargement auto si l'arme rangée était vide, comme l'original.
		if ammo[item_name] <= 0 and reload_left[item_name] <= 0.0:
			reload_wait[item_name] = 0.4
	swap_t = WeaponStats.SWAP_TIME
	weapon_show_t = 3.0
	# Bascule immediate, sans attendre la prochaine frame camera.
	_sync_viewmodel_visibility()

func cycle_weapon() -> void:
	var order := ["pistol", "sniper", "saber"]
	var idx := order.find(equipped)
	equip(order[(idx + 1) % order.size()] if idx >= 0 else "pistol")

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
	weapon_show_t = 2.0
	m._show_msg("Banane ramassée (%d)." % fruit_count)

func refill_ammo() -> void:
	ammo = {"pistol": 1, "sniper": 1}
	reload_left = {"pistol": 0.0, "sniper": 0.0}
	reload_wait = {"pistol": 0.0, "sniper": 0.0}
	weapon_show_t = 3.0
	m._show_msg("Munitions refaites.")
	m._play_ui("ui_switch")


func _build_hud() -> void:
	# HUD epure facon Sea of Thieves : l'info par le monde, l'ecran
	# seulement en contexte. Sante en segments bas gauche, arme et
	# munitions bas droite, prompt une ligne, point de visee discret.
	# Ni heure, ni coordonnees, ni pastilles permanentes.
	var layer: Control = m.hud_root
	health_bar = Control.new()
	DS.place(health_bar, Control.PRESET_BOTTOM_LEFT,
		Vector2(20, -34), Vector2(210, 12))
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.modulate.a = 0.0
	health_bar.visible = false
	health_bar.draw.connect(_draw_health)
	layer.add_child(health_bar)
	var dot := ColorRect.new()
	dot.color = Color(DS.CREAM, 0.65)
	DS.place(dot, Control.PRESET_CENTER, Vector2(-1.5, -1.5), Vector2(3, 3))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	layer.add_child(dot)
	crosshair = dot
	prompt_label = DS.hud_label(layer, "", 17, DS.CREAM,
		HORIZONTAL_ALIGNMENT_CENTER, true)
	DS.place(prompt_label, Control.PRESET_CENTER_BOTTOM,
		Vector2(-280, -104), Vector2(560, 32))
	prompt_label.modulate.a = 0.0
	prompt_label.visible = false
	weapon_label = DS.hud_label(layer, "", 18, DS.CREAM,
		HORIZONTAL_ALIGNMENT_RIGHT, false)
	DS.place(weapon_label, Control.PRESET_BOTTOM_RIGHT,
		Vector2(-240, -64), Vector2(220, 32))
	weapon_label.modulate.a = 0.0
	weapon_label.visible = false
	ship_label = DS.hud_label(layer, "", 16, DS.SAND,
		HORIZONTAL_ALIGNMENT_LEFT, false)
	DS.place(ship_label, Control.PRESET_BOTTOM_LEFT,
		Vector2(18, -70), Vector2(320, 30))
	ship_label.modulate.a = 0.0
	ship_label.visible = false

# Sante en 5 segments inclines, remplissage partiel du segment
# courant, couleur selon le niveau. Visible blesse ou en changement.
func _draw_health() -> void:
	var gap := 5.0
	var seg_w := (health_bar.size.x - gap * 4.0) / 5.0
	var h := 10.0
	var slant := 3.0
	var col := DS.health_color(hp)
	for i in 5:
		var x := float(i) * (seg_w + gap)
		var pts := PackedVector2Array([
			Vector2(x + slant, 1), Vector2(x + seg_w, 1),
			Vector2(x + seg_w - slant, 1 + h), Vector2(x, 1 + h)])
		health_bar.draw_colored_polygon(pts, Color(DS.INK, 0.45))
		var frac := clampf((hp - float(i) * 20.0) / 20.0, 0.0, 1.0)
		if frac > 0.0:
			var w := seg_w * frac
			var fill := PackedVector2Array([
				Vector2(x + slant, 1), Vector2(x + w, 1),
				Vector2(x + w - slant * frac, 1 + h), Vector2(x, 1 + h)])
			health_bar.draw_colored_polygon(fill, col)
		health_bar.draw_polyline(
			PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
			Color(DS.CREAM, 0.35), 1.0)

func _touch_prompt(text: String) -> String:
	# Meme prompt, gestes tactiles a la place des touches.
	if not m.touch_mode:
		return text
	var out := text
	out = out.replace("F >", "ACTION >").replace("[F]", "ACTION")
	out = out.replace("F lâcher", "ACTION lâcher")
	out = out.replace("F arrêter", "ACTION arrêter")
	out = out.replace("F monter", "ACTION monter")
	out = out.replace("F enjamber", "ACTION enjamber")
	out = out.replace("clic tirer", "TIRER")
	out = out.replace("G se propulser", "ACTION se propulser")
	out = out.replace("Z monter · S descendre", "Joystick monter / descendre")
	out = out.replace("Espace surface · Ctrl plonger",
		"SAUT surface · joystick bas plonger")
	out = out.replace("Espace surface", "SAUT surface")
	out = out.replace("Q/D gouverner", "Joystick gouverner")
	out = out.replace("Z hisser · S carguer", "Joystick hisser / carguer")
	out = out.replace("viser ·", "glisser pour viser ·")
	return out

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
# Deux matelots par navire, trois gardes par fort. Les matelots ont des
# postes coherents avec le pont agrandi : canons du bord menace,
# reparation pres des caisses, vigie a la proue quand le navire porte
# le drapeau, patrouille entre les mats sinon. Les gardes suivent le
# navmesh Recast du fort, qui exclut murs, tours et batiments, puis
# interceptent un intrus sans se superposer. Acquisition, ligne de
# vue et precision dependent de la difficulte.

const DECK_OBSTACLES := [
	{"pos": Vector2(0.0, -4.5), "r": 0.38},
	{"pos": Vector2(0.0, 0.15), "r": 0.42},
	{"pos": Vector2(0.0, 4.4), "r": 0.38},
	{"pos": Vector2(0.0, 3.55), "r": 0.72},
	{"pos": Vector2(-2.75, -3.5), "r": 0.68},
	{"pos": Vector2(2.75, -3.5), "r": 0.68},
	{"pos": Vector2(-2.75, 0.0), "r": 0.68},
	{"pos": Vector2(2.75, 0.0), "r": 0.68},
	{"pos": Vector2(-2.75, 3.5), "r": 0.68},
	{"pos": Vector2(2.75, 3.5), "r": 0.68},
	{"pos": Vector2(-2.2, -6.8), "r": 0.62},
	{"pos": Vector2(2.35, 2.9), "r": 0.62},
	{"pos": Vector2(2.2, -7.0), "r": 0.68},
	{"pos": Vector2(-2.4, 2.6), "r": 0.68},
	{"pos": Vector2(-2.0, -1.7), "r": 0.85},
]
const DECK_PATROL := [
	Vector3(1.85, 0, -6.1), Vector3(1.9, 0, -1.6),
	Vector3(-1.9, 0, 1.7), Vector3(-1.85, 0, -5.2),
	Vector3(0.9, 0, -7.7), Vector3(-1.25, 0, 3.25),
]
const FORT_POSTS := [
	Vector2(7.4, 0.0), Vector2(8.3, -5.5), Vector2(0.5, 0.5),
	Vector2(-0.5, -7.2), Vector2(-0.2, 4.2), Vector2(7.4, 3.8),
]

var fort_obstacles: Array = [[], []]
var last_player_pos := Vector3.ZERO
var player_speed_est := 0.0

func _append_colored_box(st: SurfaceTool, size: Vector3,
		pos: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var arrays := bm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for i in verts.size():
			st.set_normal(normals[i])
			st.set_color(col)
			st.add_vertex(verts[i] + pos)
	else:
		for idx in indices:
			st.set_normal(normals[idx])
			st.set_color(col)
			st.add_vertex(verts[idx] + pos)

func _humanoid(team: int, variant := 1) -> Node3D:
	# Personnages coniques refaits (assets_characters.gd), pivot sol,
	# avant -Z, variantes capitaine, matelot, barbu.
	return Characters.make_pirate(m.TEAM_COLORS[team], variant % 3)

func fort_local_to_world(team: int, uv: Vector2) -> Vector3:
	var bp: Vector2 = m.bases[team]
	var dir_c := 1.0 if team == 0 else -1.0
	var p := Vector2(bp.x + dir_c * uv.x, bp.y + uv.y)
	return Vector3(p.x, ground_height(p), p.y)

func fort_world_to_local(team: int, world: Vector3) -> Vector2:
	var bp: Vector2 = m.bases[team]
	var dir_c := 1.0 if team == 0 else -1.0
	return Vector2(dir_c * (world.x - bp.x), world.z - bp.y)

func _new_crew(team: int, ship_id: int, fort: int, slot: int,
		node: Node3D) -> Dictionary:
	return {"team": team, "ship": ship_id, "fort": fort, "slot": slot,
		"node": node, "local": Vector3.ZERO, "home_local": Vector3.ZERO,
		"world": Vector3.ZERO, "home_world": Vector3.ZERO,
		"hp": 60.0, "shoot_t": rng.randf_range(1.2, 3.2),
		"think_t": rng.randf() * 0.22, "patrol_i": slot,
		"patrol_t": rng.randf_range(2.0, 5.0), "target": Vector3.ZERO,
		"path": PackedVector3Array(), "path_i": 0,
		"path_target": Vector3(9999, 0, 9999), "alert": 0.0,
		"target_kind": "", "target_crew": {}, "target_pos": Vector3.ZERO,
		"target_speed": 0.0, "last_pos": Vector3.ZERO, "vel": Vector3.ZERO,
		"enemy_side": 1.0, "enemy_dist": 999.0, "respawn": 0.0,
		"role": "patrouille"}

func _build_crew() -> void:
	for ship in m.ships:
		for i in 2:
			var node := _humanoid(ship.team, i + ship.team)
			add_child(node)
			var c := _new_crew(ship.team, ship.id, -1, i, node)
			c.local = Vector3(1.85 if i == 0 else -1.85, 0,
				-2.0 + i * 3.8)
			c.local.y = deck_y(c.local.z)
			c.home_local = c.local
			c.target = c.local
			crew.append(c)
	for team in 2:
		for i in 3:
			var node := _humanoid(team, i + team + 1)
			add_child(node)
			var c := _new_crew(team, -1, team, i, node)
			c.world = fort_local_to_world(team, FORT_POSTS[i])
			c.home_world = c.world
			c.target = c.world
			c.patrol_i = i
			crew.append(c)
	reset_crew()

func reset_crew() -> void:
	for c in crew:
		c.hp = 60.0
		c.respawn = 0.0
		c.alert = 0.0
		c.target_kind = ""
		c.target_crew = {}
		c.path = PackedVector3Array()
		c.path_i = 0
		c.shoot_t = rng.randf_range(1.2, 3.2)
		c.patrol_i = int(c.slot)
		if c.ship >= 0:
			c.local = c.home_local
			c.target = c.local
		else:
			c.world = c.home_world
			c.target = c.world
		var node := c.node as Node3D
		node.visible = true
		node.position = crew_world_pos(c)
		c.last_pos = node.position

func crew_world_pos(c: Dictionary) -> Vector3:
	if c.ship >= 0:
		var ship: Dictionary = m.ships[c.ship]
		return (ship.node as Node3D).to_global(c.local)
	return c.world

func damage_crew(c: Dictionary, dmg: float) -> void:
	if c.hp <= 0.0:
		return
	c.hp -= dmg
	c.alert = 1.0
	m._burst(crew_world_pos(c) + Vector3(0, 1.2, 0), Color(0.75, 0.15, 0.12), 10, 4.0)
	if c.hp <= 0.0:
		c.respawn = 9.0
		c.target_kind = ""
		if m.butin:
			m.butin.on_crew_death(c)
		(c.node as Node3D).visible = false
		m._show_msg("Matelot %s à terre !" % m.TEAM_NAMES[c.team].to_lower())

func _crew_los(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var obstacles: Array = []
	for col in m.colliders_near(a, b, 9.0):
		if float(col.top) <= minf(from.y, to.y) + 1.05:
			continue
		obstacles.append(col)
	if m.Logic.line_blocked(a, b, obstacles):
		return false
	# Terrain : un garde sur le plateau ne tire pas a travers la
	# pente du fort, et un matelot ne tire pas a travers une ile.
	for i in range(1, 12):
		var t := float(i) / 12.0
		var p := from.lerp(to, t)
		if ground_height(Vector2(p.x, p.z)) > p.y + 0.35:
			return false
	return true

func _crew_think(c: Dictionary, dt: float) -> void:
	var pos := crew_world_pos(c)
	# Gardes et matelots : la difficulte ne touche que les rouges,
	# les allies du joueur restent en normal.
	var diff: Dictionary = m.difficulty_params_for_team(int(c.team))
	var best_kind := ""
	var best_crew: Dictionary = {}
	var best_pos := Vector3.ZERO
	var best_speed := 0.0
	var best_score := 1.0e9
	var max_range := 46.0 if c.ship >= 0 else 40.0
	if c.team == 1 and dead_t <= 0.0 and m.game_state == "playing":
		var ppos := player_world_pos()
		var dist := pos.distance_to(ppos)
		if dist < max_range and _crew_los(pos + Vector3(0, 1.45, 0),
				ppos + Vector3(0, 1.25, 0)):
			best_kind = "player"
			best_pos = ppos
			best_speed = player_speed_est
			best_score = dist - (10.0 if carrying else 0.0) - (18.0 if _butin_carrying() else 0.0)
	for other in crew:
		if other.team == c.team or float(other.hp) <= 0.0:
			continue
		var opos := crew_world_pos(other)
		var dist2 := pos.distance_to(opos)
		if dist2 >= max_range or dist2 >= best_score:
			continue
		if _crew_los(pos + Vector3(0, 1.45, 0), opos + Vector3(0, 1.25, 0)):
			best_kind = "crew"
			best_crew = other
			best_pos = opos
			best_speed = (other.vel as Vector3).length()
			best_score = dist2
	c.target_kind = best_kind
	c.target_crew = best_crew
	c.target_pos = best_pos
	c.target_speed = best_speed
	if best_kind != "":
		c.alert = clampf(c.alert + dt * float(diff.reaction) / 0.55, 0.0, 1.0)
	else:
		c.alert = clampf(c.alert - dt * 0.35, 0.0, 1.0)
	if c.ship >= 0:
		var ship: Dictionary = m.ships[c.ship]
		c.enemy_dist = 999.0
		for other_ship in m.ships:
			if other_ship.team == c.team or other_ship.sinking > 0.0:
				continue
			var d: float = ship.pos.distance_to(other_ship.pos)
			if d < c.enemy_dist:
				c.enemy_dist = d
				var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
				var right := Vector2(-fwd.y, fwd.x)
				c.enemy_side = signf(right.dot(
					(other_ship.pos - ship.pos).normalized()))
				if c.enemy_side == 0.0:
					c.enemy_side = 1.0

func _deck_post(c: Dictionary) -> Vector3:
	var ship: Dictionary = m.ships[c.ship]
	var slot := int(c.slot)
	# Boucle Sea of Thieves : un matelot repare, l'autre ecoque.
	if float(ship.get("water", 0.0)) > 18.0 and slot == 1:
		c.role = "seau"
		ship["water"] = maxf(0.0, float(ship.water) - 0.12)
		return Vector3(1.3, 0, 1.55)
	if float(ship.hp) < 68.0 and slot == 0:
		c.role = "reparation"
		ship.hp = minf(100.0, float(ship.hp) + 0.05)
		return Vector3(-1.35, 0, 2.55)
	c.role = "patrouille"
	# Intrus sur le meme pont : garder une distance de tir, pas de melee.
	if c.target_kind != "" and c.alert > 0.35:
		var ship_node := ship.node as Node3D
		var tlocal := ship_node.to_local(c.target_pos)
		if absf(tlocal.x) < 5.0 and tlocal.z > -11.0 and tlocal.z < 9.0:
			var away := Vector2(c.local.x - tlocal.x, c.local.z - tlocal.z)
			if away.length() < 0.1:
				away = Vector2(1.0 if slot == 0 else -1.0, 0.0)
			var goal := Vector2(tlocal.x, tlocal.z) + away.normalized() * 5.2
			goal.x = clampf(goal.x, -2.35, 2.35)
			goal.y = clampf(goal.y, -8.4, 3.9)
			return Vector3(goal.x, 0, goal.y)
	if float(c.enemy_dist) < 82.0:
		var gz := -3.5 if slot == 0 else 0.0
		if float(ship.hp) < 68.0:
			gz = 0.0
		return Vector3(float(c.enemy_side) * 1.82, 0, gz)
	match String(ship.role):
		"porteur":
			return Vector3(0.9, 0, -7.65) if slot == 0 \
				else Vector3(1.25, 0, 3.25)
		"reparation":
			return Vector3(-1.35, 0, 2.55) if slot == 0 \
				else Vector3(1.3, 0, 1.55)
		"defenseur", "intercepteur":
			return Vector3(1.82 if slot == 0 else -1.82, 0,
				-3.5 if slot == 0 else 0.0)
	return DECK_PATROL[(int(c.patrol_i) + slot * 3) % DECK_PATROL.size()]

func _fort_goal(c: Dictionary) -> Vector3:
	if m.butin:
		var butin_goal: Dictionary = m.butin.crew_goal(c)
		if bool(butin_goal.active):
			return butin_goal.pos
	var team := int(c.fort)
	var ppos := player_world_pos()
	var bp: Vector2 = m.bases[team]
	var intruder := team == 1 and dead_t <= 0.0 \
		and (Vector2(ppos.x, ppos.z).distance_to(bp) < 36.0 or carrying
			or _butin_carrying())
	if intruder and c.alert > 0.2:
		var offset := Vector3(float(int(c.slot) - 1) * 3.2, 0,
			2.6 if int(c.slot) == 1 else -1.8)
		var goal := ppos + offset
		var uv := fort_world_to_local(team, goal)
		uv.x = clampf(uv.x, -8.8, 11.8)
		uv.y = clampf(uv.y, -8.0, 8.0)
		return fort_local_to_world(team, uv)
	if c.target_kind == "crew" and c.alert > 0.35:
		var away: Vector3 = c.world - c.target_pos
		away.y = 0.0
		if away.length() < 0.1:
			away = Vector3(1, 0, 0)
		var goal2: Vector3 = c.target_pos + away.normalized() * 7.0
		var uv2 := fort_world_to_local(team, goal2)
		uv2.x = clampf(uv2.x, -8.8, 10.0)
		uv2.y = clampf(uv2.y, -8.0, 8.0)
		return fort_local_to_world(team, uv2)
	return fort_local_to_world(team,
		FORT_POSTS[int(c.patrol_i) % FORT_POSTS.size()])

func _separation(c: Dictionary, pos2: Vector2, same_ship: bool) -> Vector2:
	var push := Vector2.ZERO
	for other in crew:
		if other == c or float(other.hp) <= 0.0:
			continue
		if same_ship and int(other.ship) != int(c.ship):
			continue
		if not same_ship and int(other.fort) != int(c.fort):
			continue
		var o2: Vector2
		if same_ship:
			o2 = Vector2(other.local.x, other.local.z)
		else:
			o2 = Vector2(other.world.x, other.world.z)
		var d := pos2 - o2
		var dist := d.length()
		if dist > 0.01 and dist < 1.25:
			push += d.normalized() * (1.25 - dist) * 1.6
	return push

func _update_crew(dt: float) -> void:
	var ppos := player_world_pos()
	if dt > 0.0 and last_player_pos != Vector3.ZERO:
		player_speed_est = lerpf(player_speed_est,
			clampf(ppos.distance_to(last_player_pos) / dt, 0.0, 12.0), 0.25)
	last_player_pos = ppos
	for c in crew:
		var node := c.node as Node3D
		if c.ship >= 0 and float(m.ships[c.ship].sinking) > 0.0:
			node.visible = false
			c.alert = 0.0
			c.target_kind = ""
			continue
		if c.hp <= 0.0:
			c.respawn -= dt
			if c.respawn <= 0.0:
				c.hp = 60.0
				c.alert = 0.0
				c.path = PackedVector3Array()
				if c.ship >= 0:
					c.local = c.home_local
				else:
					c.world = c.home_world
				node.visible = true
			continue
		node.visible = true
		c.think_t -= dt
		if c.think_t <= 0.0:
			var think_dt := 0.22
			c.think_t = think_dt + rng.randf() * 0.05
			_crew_think(c, think_dt)
		c.patrol_t -= dt
		var speed := 2.15
		if c.alert > 0.35:
			speed = 3.15
		if m.butin:
			speed *= m.butin.crew_speed_factor(c)
		if c.ship >= 0:
			var goal := _deck_post(c)
			if String(m.ships[c.ship].role) not in ["porteur", "reparation"] \
					and float(c.enemy_dist) >= 82.0 \
					and c.target_kind == "" and c.patrol_t <= 0.0:
				c.patrol_t = rng.randf_range(4.0, 7.0)
				c.patrol_i = (int(c.patrol_i) + 1) % DECK_PATROL.size()
				goal = _deck_post(c)
			var here := Vector2(c.local.x, c.local.z)
			var to := Vector2(goal.x, goal.z) - here
			if to.length() > 0.38:
				var dir: Vector2 = m.Logic.avoid_obstacles(here, to, DECK_OBSTACLES)
				dir = (dir + _separation(c, here, true)).normalized()
				here += dir * speed * dt
				here.x = clampf(here.x,
					-deck_half_width(here.y) + 0.42,
					deck_half_width(here.y) - 0.42)
				here.y = clampf(here.y, -8.9, 4.3)
				# Resolution dure apres evitement : aucun matelot ne
				# traverse un mat, un canon ou la barre.
				for pass_i in 2:
					for o in DECK_OBSTACLES:
						var away2: Vector2 = here - o.pos
						var clear2 := float(o.r) + 0.42
						if away2.length() < clear2 and away2.length() > 0.001:
							here = o.pos + away2.normalized() * clear2
				c.local.x = here.x
				c.local.z = here.y
			c.local.y = deck_ground(c.local)
			node.position = crew_world_pos(c)
			var face := node.position
			if to.length() > 0.38:
				face = (m.ships[c.ship].node as Node3D).to_global(
					Vector3(goal.x, c.local.y, goal.z))
			elif c.target_kind != "":
				face = c.target_pos
			if face.distance_to(node.position) > 0.2:
				node.rotation.y = atan2(-(face.x - node.position.x),
					-(face.z - node.position.z))
		else:
			var goal2 := _fort_goal(c)
			if c.target_kind == "" and c.patrol_t <= 0.0:
				c.patrol_t = rng.randf_range(5.0, 9.0)
				c.patrol_i = (int(c.patrol_i) + 1) % FORT_POSTS.size()
				goal2 = _fort_goal(c)
			if (c.path as PackedVector3Array).is_empty() \
					or (c.path_target as Vector3).distance_to(goal2) > 2.0:
				c.path = nav_path(c.world, goal2)
				c.path_i = 1 if (c.path as PackedVector3Array).size() > 1 else 0
				c.path_target = goal2
			var waypoint := goal2
			var path: PackedVector3Array = c.path
			while int(c.path_i) < path.size() \
					and Vector2(c.world.x, c.world.z).distance_to(
						Vector2(path[int(c.path_i)].x,
							path[int(c.path_i)].z)) < 0.65:
				c.path_i = int(c.path_i) + 1
			if int(c.path_i) < path.size():
				waypoint = path[int(c.path_i)]
			var here2 := Vector2(c.world.x, c.world.z)
			var to2 := Vector2(waypoint.x, waypoint.z) - here2
			if to2.length() > 0.42:
				var dir2 := to2.normalized()
				dir2 = (dir2 + _separation(c, here2, false)).normalized()
				c.world.x += dir2.x * speed * dt
				c.world.z += dir2.y * speed * dt
				c.world = m.resolve_colliders(c.world, 0.42)
				node.rotation.y = atan2(-dir2.x, -dir2.y)
			elif c.target_kind != "":
				node.rotation.y = atan2(-(c.target_pos.x - c.world.x),
					-(c.target_pos.z - c.world.z))
			c.world.y = ground_height_at(Vector2(c.world.x, c.world.z), c.world.y)
			# Gardes solides : donjon, batiments et murs les arretent,
			# le navmesh disque seul les laissait traverser.
			c.world = m.resolve_colliders(c.world, 0.42)
			node.position = c.world
		var pos := node.position
		if dt > 0.0:
			c.vel = (pos - (c.last_pos as Vector3)) / dt
		c.last_pos = pos
		var spd: float = (c.vel as Vector3).length()
		var state := "walk" if spd > 0.35 else "idle"
		if c.alert >= 1.0 and c.target_kind != "":
			state = "aim"
		Characters.animate(node, state, m.time + float(c.slot) * 1.7,
			clampf(spd / 2.2, 0.6, 1.8))
		c.shoot_t -= dt
		if m.game_state != "playing" or c.alert < 1.0 \
				or c.target_kind == "" or c.shoot_t > 0.0 \
				or c.has("butin_coffre"):
			continue
		var target_pos: Vector3 = c.target_pos
		if c.target_kind == "player":
			if dead_t > 0.0:
				continue
			target_pos = ppos
		elif not (c.target_crew as Dictionary).is_empty():
			if float(c.target_crew.hp) <= 0.0:
				continue
			target_pos = crew_world_pos(c.target_crew)
		var dist := pos.distance_to(target_pos)
		var max_range := 46.0 if c.ship >= 0 else 40.0
		if dist > max_range or not _crew_los(pos + Vector3(0, 1.45, 0),
				target_pos + Vector3(0, 1.25, 0)):
			continue
		var diff: Dictionary = m.difficulty_params_for_team(int(c.team))
		c.shoot_t = m.Logic.crew_fire_interval(
			float(diff.reaction), rng.randf())
		node.rotation.y = atan2(-(target_pos.x - pos.x),
			-(target_pos.z - pos.z))
		var muzzle := pos + Vector3(0, 1.42, 0)
		var chest := target_pos + Vector3(0, 1.2, 0)
		var chance: float = m.Logic.crew_hit_chance(dist,
			float(c.target_speed), float(diff.aggression),
			float(diff.spread))
		var hit := rng.randf() < chance
		var end := chest
		if not hit:
			end += Vector3(rng.randf_range(-1.4, 1.4),
				rng.randf_range(-0.5, 0.9), rng.randf_range(-1.4, 1.4))
		_spawn_tracer(muzzle, end)
		if dist < 75.0:
			m._play("shoot", muzzle, -15.0)
			m._burst(muzzle + (chest - muzzle).normalized() * 0.7,
				Color(1, 0.75, 0.4), 5, 2.6)
		if hit:
			if c.target_kind == "player":
				damage_player(rng.randf_range(6.0, 11.0))
			elif not (c.target_crew as Dictionary).is_empty():
				damage_crew(c.target_crew, rng.randf_range(9.0, 15.0))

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
		if m.butin:
			m.butin.on_player_death()
		m._show_msg("Tu es à terre... retour au navire.")

# --- Monde, sol, positions ---------------------------------------------

func ground_height(p: Vector2) -> float:
	# Source unique main.gd : fond marin, tabliers, iles. Plus de
	# plancher fictif a -3 m ni de coupe a 1,35 r.
	var best: float = m.ground_height_world(p)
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

# Sol complet : terrain/fort/quai plus sommet des rochers
# franchissables (support_height dans main.gd). Sans ça le joueur
# était repoussé des rochers et ne pouvait jamais tenir dessus.
func ground_height_at(p: Vector2, feet_y: float) -> float:
	return maxf(ground_height(p), m.support_height(p, feet_y))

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
			# Clic droit maintenu : viser ou lever l'objet au centre.
			if HAND_RAISED.has(equipped) and not _butin_carrying():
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
			KEY_V:
				if m.butin and m.butin.drop_player_chest():
					return true
			KEY_X:
				if _butin_carrying():
					m.butin.drop_player_chest()
					return true
				# Ranger / ressortir l'objet, comme l'original.
				if equipped == "":
					equip(last_equipped if last_equipped != "" else "pistol")
				else:
					last_equipped = equipped
					equip("")
				return true
			KEY_B:
				if fruit_count <= 0:
					m._show_msg("Plus de banane.")
					return true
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
	weapon_show_t = 3.0
	m._show_msg("Banane mangée, +40 PV (%d restantes)." % fruit_count)
	var node: Node3D = view_nodes.get("fruit")
	if node:
		if fruit_tween and fruit_tween.is_valid():
			fruit_tween.kill()
		var base: Vector3 = view_base_pos.get("fruit", Vector3.ZERO)
		fruit_tween = create_tween()
		fruit_tween.tween_property(node, "position",
			base + Vector3(-0.30, 0.10, 0.30), 0.4).set_ease(Tween.EASE_OUT)
		fruit_tween.tween_interval(0.2)
		fruit_tween.tween_property(node, "position", base, 0.3) \
			.set_ease(Tween.EASE_IN)


func attack() -> void:
	if _butin_carrying():
		return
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
				if bucket_tween and bucket_tween.is_valid():
					bucket_tween.kill()
				var base_x: float = (view_base_rot.get("bucket",
					Vector3.ZERO) as Vector3).x
				bucket_tween = create_tween()
				bucket_tween.tween_property(node, "rotation:x",
					base_x - 1.05, 0.2)
				bucket_tween.tween_property(node, "rotation:x",
					base_x + 0.26, 0.15)
				bucket_tween.tween_property(node, "rotation:x",
					base_x, 0.25)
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
		lantern_flame.visible = lantern_on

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
	weapon_show_t = 3.0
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
	# Secret de mer vivante a portee : prioritaire, rien d'autre
	# n'est interactif sur une ile a cette distance.
	if mode in ["world", "swim"] and m.mer and m.mer.try_pickup():
		return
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
	# Butin : prise du coffre, ou mains pleines devant une station.
	if m.butin and m.butin.try_interact():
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
	if ship.has("winch_rotor"):
		(ship.winch_rotor as Node3D).rotation.x = -float(ship.sail_amount) * 6.0
	if ship.has("capstan_rotor") and float(ship.get("anchor_t", 0.0)) > 0.0:
		(ship.capstan_rotor as Node3D).rotation.y += dt * 2.2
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
	weapon_show_t = maxf(0.0, weapon_show_t - dt)
	ship_show_t = maxf(0.0, ship_show_t - dt)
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
				weapon_show_t = 2.5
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
		_update_hud(dt)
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
	_update_hud(dt)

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
	if m.butin:
		speed = minf(speed, m.butin.speed_cap(mode))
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
		if m.butin:
			climb_v *= m.butin.climb_factor()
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
		var gy := ground_height_at(Vector2(world_pos.x, world_pos.z), world_pos.y)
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
	var ground_w := ground_height_at(Vector2(world_pos.x, world_pos.z), world_pos.y)
	var water_y: float = m.wave_height(Vector2(world_pos.x, world_pos.z), m.time)
	if mode == "swim":
		world_pos += wish * speed * dt
		world_pos = m.resolve_colliders(world_pos, 0.5)
		world_pos = _push_out_of_hulls(world_pos)
		# Sol recalculé après déplacement : le bord d'un rocher
		# marin monte vite, la fenêtre de sortie se ratait.
		ground_w = maxf(ground_w, ground_height_at(
			Vector2(world_pos.x, world_pos.z), world_pos.y))
		# Surface, plongee Ctrl ou bouton tactile, remontee Espace,
		# souffle limite, fond marin respecte.
		var dive := Input.is_key_pressed(KEY_CTRL) or touch_dive
		var target_y := water_y - 0.55
		if jump:
			target_y = water_y + 0.30
		elif dive:
			# Plongee franche : on descend vers le tablier et les
			# coraux, le souffle et le fond reel bornent la visite.
			target_y = water_y - 6.8
		world_pos.y = lerpf(world_pos.y, target_y, clampf(dt * 2.8, 0.0, 1.0))
		world_pos.y = maxf(world_pos.y, ground_w + 0.35)
		if eye_pos().y < water_y - 0.15:
			breath -= dt
			if breath <= 0.0:
				breath = 1.5
				damage_player(4.0)
				m._show_msg("Tu manques d'air, remonte avec Espace !")
		else:
			breath = minf(12.0, breath + dt * 7.0)
		# Sortie de l'eau seulement sur une pente douce ou le bord
		# bas d'un rocher (step-up), pas un mur de quai ou de fort.
		if ground_w > water_y - 0.45 and ground_w < water_y + 0.9 \
				and world_pos.y < ground_w + 0.55:
			mode = "world"
			world_pos.y = ground_w
			touch_dive = false
		return input_v.length() > 0.1
	var prev_world := world_pos
	var step_move := wish * speed * dt
	world_pos += step_move
	# Pente : une falaise ne se remonte pas en marchant. Au sol, la
	# montee par metre horizontal est bornee (environ 40 degres),
	# avec une marche franche de 0,45 m pour les seuils. Les rochers
	# franchissables restent exemptes, ils sont faits pour monter.
	if vel_y <= 0.5 and prev_world.y <= ground_w + 0.55:
		var cand2 := Vector2(world_pos.x, world_pos.z)
		var cand_ground := ground_height_at(cand2, prev_world.y)
		var allowed := ground_w + 0.03 + step_move.length() * 0.90
		var on_rock: bool = m.support_height(cand2, prev_world.y) \
			>= cand_ground - 0.01
		# Marche franche (terrasse, quai) : montee unique puis plat
		# derriere, contrairement a une pente qui continue de monter.
		var ahead2 := cand2 + Vector2(step_move.x, step_move.z) \
			.normalized() * 1.3 if step_move.length() > 0.01 else cand2
		var step_edge: bool = cand_ground - ground_w <= 0.68 \
			and ground_height_at(ahead2, cand_ground) \
				<= cand_ground + 0.30
		if cand_ground > allowed and not on_rock and not step_edge:
			var slid := false
			for cand in [prev_world + Vector3(step_move.x, 0, 0),
					prev_world + Vector3(0, 0, step_move.z)]:
				var cg := ground_height_at(Vector2(cand.x, cand.z),
					prev_world.y)
				var slide_len := Vector2(cand.x - prev_world.x,
					cand.z - prev_world.z).length()
				if cg <= ground_w + 0.03 + slide_len * 0.90:
					world_pos = cand
					slid = true
					break
			if not slid:
				world_pos = prev_world
	world_pos = m.resolve_colliders(world_pos)
	world_pos = _push_out_of_hulls(world_pos)
	ground_w = ground_height_at(
		Vector2(world_pos.x, world_pos.z), world_pos.y)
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
	if not carrying and not _butin_carrying() and enemy.carrier == -1:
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
			m.renommee_on_capture(0)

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
			and station == "" and not _butin_carrying():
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
	# Main : un seul objet visible, celui equipe, rien aux stations,
	# rien mains pleines, rien mort. Voir _sync_viewmodel_visibility.
	_sync_viewmodel_visibility()
	if not hand_anchor:
		return
	# Balancement de marche, descente au changement d'item, arme
	# baissee en sprint, le tout autour de l'ancre bas droite.
	var sway := sin(bob_t * 0.5) * 0.018
	var dip := -0.34 * clampf(swap_t / WeaponStats.SWAP_TIME, 0.0, 1.0)
	var sprinting := Input.is_key_pressed(KEY_SHIFT) \
		and input_v.length() > 0.1 and station == "" and mode != "swim" \
		and not _butin_carrying()
	var sprint_dip := -0.55 if sprinting else 0.0
	var rest := HAND_REST + Vector3(sway,
		absf(sin(bob_t)) * 0.018 + dip + sprint_dip, 0.0)
	# Item leve : transition douce vers l'ancre centrale, retour
	# doux au repos. Le balancement s'efface en visee.
	var want_raised := item_raised and HAND_RAISED.has(equipped) \
		and station == "" and not _butin_carrying() and dead_t <= 0.0
	raised_blend = lerpf(raised_blend, 1.0 if want_raised else 0.0,
		clampf(dt * 10.0, 0.0, 1.0))
	if raised_blend > 0.001 and HAND_RAISED.has(equipped):
		hand_anchor.position = rest.lerp(HAND_RAISED[equipped],
			smoothstep(0.0, 1.0, raised_blend))
	else:
		hand_anchor.position = rest
	# Recul et rechargement relatifs a la pose de base, pour les
	# deux armes : une arme rangee en plein rechargement retrouve
	# sa pose exacte quand on la ressort.
	for w_name in weapon_slots:
		var node: Node3D = view_nodes[w_name]
		var base_pos: Vector3 = view_base_pos[w_name]
		var base_rot: Vector3 = view_base_rot[w_name]
		var lift := 0.0
		var pitch_off := 0.0
		if reload_left[w_name] > 0.0:
			var delay := float(WeaponStats.WEAPONS[w_name].reload_delay)
			var prog := clampf(1.0 - reload_left[w_name] / delay, 0.0, 1.0)
			lift = sin(prog * PI) * 0.14
			pitch_off = -sin(prog * PI) * 0.52
		var kick := 0.0
		if w_name == equipped and recoil_t < 0.6:
			kick = exp(-recoil_t * 9.0)
		node.position = base_pos + Vector3(0.0, lift, kick * 0.09)
		node.rotation = base_rot + Vector3(pitch_off + kick * 0.16, 0.0, 0.0)
	if view_nodes.has("saber"):
		var saber: Node3D = view_nodes["saber"]
		var saber_base: Vector3 = view_base_rot["saber"]
		if equipped == "saber" and swing_t < 0.55:
			var t := swing_t / 0.55
			saber.rotation = saber_base + Vector3(
				-sin(t * PI) * 1.5, -sin(t * PI) * 0.9, 0.0)
		else:
			saber.rotation = saber_base
	if compass_needle:
		compass_needle.rotation.y = yaw  # l'aiguille rouge reste au nord
	if bucket_handle:
		bucket_handle.rotation.x = sin(m.time * 2.1) * 0.18
	if bucket_water:
		bucket_water.visible = float(m.ships[deck_ship].get("water", 0.0)) > 1.0
	if lantern_flame and lantern_on:
		var flicker := 1.0 + sin(m.time * 13.0) * 0.08 \
			+ sin(m.time * 29.0) * 0.04
		lantern_flame.scale = Vector3.ONE * flicker
	if lantern_light and item_raised and equipped == "lantern":
		lantern_light.omni_range = 25.0
	elif lantern_light:
		lantern_light.omni_range = 15.0

func _update_hud(dt := 1.0 / 60.0) -> void:
	if not prompt_label:
		return
	if m.game_state != "playing":
		prompt_label.visible = false
		if crosshair:
			crosshair.visible = false
		return
	# Prompt contextuel minimal, une ligne : touche et verbe, le
	# reste s'apprend au tutoriel et se relit en pause.
	var st := nearest_station()
	prompt = ""
	if mode == "climb" and climb_kind == "hull":
		prompt = "Échelle · Z monter · S descendre · F enjamber"
	elif mode == "climb":
		prompt = "Mât · Z monter · S descendre · F lâcher"
	elif station == "helm":
		prompt = "Barre · Q/D gouverner · F lâcher"
	elif station == "sail":
		prompt = "Voiles · Z hisser · S carguer · F lâcher"
	elif station == "repair":
		prompt = "Réparation · planches %d · F arrêter" % planks
	elif station == "cannon":
		prompt = "Canon · clic tirer · G se propulser · F lâcher" \
			if cannon_reload <= 0.0 else "Canon · rechargement…"
	elif not nearest_hull_ladder().is_empty():
		prompt = "F > échelle de coque"
	elif not st.is_empty():
		var pk2 := nearest_pickup()
		if not pk2.is_empty() and float(pk2.dist) < float(st[5]):
			prompt = "F > " + ("banane" if pk2.kind == "food" else "munitions")
		else:
			prompt = String(st[4])
	else:
		var pk := nearest_pickup()
		if not pk.is_empty():
			prompt = "F > " + ("banane" if pk.kind == "food"
				else "munitions")
		elif m.mer and m.mer.prompt_text() != "":
			prompt = m.mer.prompt_text()
		elif mode == "swim":
			prompt = "Souffle %d s · Espace surface" % int(ceil(breath)) \
				if breath < 8.0 else "Nage · Espace surface · Ctrl plonger"
	if m.butin and station == "" and mode != "climb":
		var butin_prompt: String = m.butin.prompt_text()
		if butin_prompt != "" and not (_butin_carrying()
				and not nearest_hull_ladder().is_empty()):
			prompt = butin_prompt
	prompt = _touch_prompt(prompt)
	if prompt != "":
		prompt_label.text = prompt
	prompt_label.modulate.a = DS.fade_toward(prompt_label.modulate.a,
		0.95 if prompt != "" else 0.0, dt)
	prompt_label.visible = prompt_label.modulate.a > 0.01
	# Collisions tactile : prompt, arme, navire et sante passent
	# au-dessus du joystick et des boutons, jamais dessous.
	var vp := get_viewport().get_visible_rect().size
	var prompt_font := prompt_label.get_theme_font("font")
	var text_w := prompt_font.get_string_size(prompt_label.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var prompt_w := clampf(text_w + 44.0, 180.0, vp.x - 32.0)
	prompt_label.custom_minimum_size = Vector2(prompt_w, 38)
	prompt_label.size = Vector2(prompt_w, 38)
	var prompt_y := -252.0 if m.touch_mode else -108.0
	DS.place(prompt_label, Control.PRESET_CENTER_BOTTOM,
		Vector2(-prompt_w / 2.0, prompt_y), Vector2(prompt_w, 38))
	DS.place(weapon_label, Control.PRESET_BOTTOM_RIGHT,
		Vector2(-240, -300 if m.touch_mode else -66), Vector2(220, 34))
	DS.place(ship_label, Control.PRESET_BOTTOM_LEFT,
		Vector2(20, -286 if m.touch_mode else -72), Vector2(340, 32))
	DS.place(health_bar, Control.PRESET_BOTTOM_LEFT,
		Vector2(36 if m.touch_mode else 20,
			-248 if m.touch_mode else -34), Vector2(210, 12))
	# Sante : pleine et stable, elle disparait. Blesse, soin ou
	# banane en main, elle revient.
	var health_target := 1.0 if hp < 99.0 or health_hide_t > 0.0 \
		or equipped == "fruit" else 0.0
	health_alpha = DS.fade_toward(health_alpha, health_target, dt)
	health_bar.modulate.a = health_alpha
	health_bar.visible = health_alpha > 0.01
	if health_bar.visible:
		health_bar.queue_redraw()
	# Arme et munitions : au changement, au tir, au rechargement,
	# arme levee. Sinon l'objet en main suffit. Drapeau porte :
	# rappel discret permanent, il est dans le dos, invisible en FPS.
	var names := {"pistol": "Pistolet", "sniper": "Eye of Reach",
		"saber": "Sabre", "spyglass": "Longue-vue", "compass": "Boussole",
		"lantern": "Lanterne", "map": "Carte", "bucket": "Seau",
		"fruit": "Banane x%d" % fruit_count, "": ""}
	var weapon_text := String(names.get(equipped, ""))
	var reloading: bool = equipped in weapon_slots \
		and float(reload_left[equipped]) > 0.0
	if equipped in weapon_slots:
		weapon_text += " · " + ("●" if int(ammo[equipped]) > 0 else "○")
	if reloading:
		weapon_text += " · rechargement…"
	if carrying:
		weapon_text += " · ◆ drapeau porté"
	if _butin_carrying():
		weapon_text = "◆ coffre porté"
	if weapon_text != "":
		weapon_label.text = weapon_text
	else:
		# Mains vides : pas d'ancien nom d'item en fondu.
		weapon_label.modulate.a = 0.0
	var weapon_target := 0.0
	if weapon_text != "":
		if weapon_show_t > 0.0 or item_raised or reloading:
			weapon_target = 1.0
		elif carrying or _butin_carrying():
			weapon_target = 0.6
	weapon_label.modulate.a = DS.fade_toward(
		weapon_label.modulate.a, weapon_target, dt)
	weapon_label.visible = weapon_label.modulate.a > 0.01
	# Navire : aux stations et quand son etat change (coque, voiles,
	# ancre, eau). Danger eau ou coque basse : reste affiche.
	var ship: Dictionary = m.ships[0]
	var water := float(ship.get("water", 0.0))
	var sig := "%d|%d|%s|%d" % [int(round(ship.hp)),
		int(round(float(ship.sail_amount) * 100.0)), ship.anchored,
		int(round(water / 5.0))]
	if last_ship_sig != "" and sig != last_ship_sig:
		ship_show_t = 3.5
	last_ship_sig = sig
	ship_label.text = "Coque %d %% · voiles %d %%%s%s" % [int(ship.hp),
		int(float(ship.sail_amount) * 100),
		" · ancre jetée" if ship.anchored
			else (" · %.0f noeuds" % (absf(ship.speed) * 0.9)
				if station == "helm" else ""),
		" · eau %d %%" % int(water) if water > 3.0 else ""]
	var ship_target := 1.0 if station in ["helm", "sail", "repair"] \
		or ship_show_t > 0.0 or water > 10.0 or ship.hp < 35.0 else 0.0
	ship_label.modulate.a = DS.fade_toward(
		ship_label.modulate.a, ship_target, dt)
	ship_label.visible = ship_label.modulate.a > 0.01
	# Point de visee : seulement arme en main ou au canon, jamais en
	# visee longue-vue ou Eye of Reach (la lunette parle), ni roue
	# ouverte, ni a la barre.
	if crosshair:
		crosshair.visible = dead_t <= 0.0 \
			and station in ["", "cannon"] \
			and mode not in ["climb", "fly"] \
			and equipped in ["pistol", "sniper", "saber"] and not _butin_carrying() \
			and not (item_raised and equipped in ["sniper", "spyglass"]) \
			and not (wheel and wheel.is_open)


# --- Jolt Physics et NavigationServer (Recast natif) -------------------
# Jolt est le moteur physique intégré à Godot 4.4, activé dans
# project.godot. Il simule les tonneaux libres sur chaque pont.
# NavigationServer3D, basé sur Recast et Detour dans le moteur,
# guide les gardes des forts. Le navmesh est une grille de cellules
# partageant leurs sommets, donc connectees pour Detour, avec des
# trous la ou les colliders du fort interdisent le passage : murs,
# tours, donjon, batiments, mat du drapeau et cargaison. Le couloir
# de porte vers le centre est inclus, le reste de l'ile ne l'est pas.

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
var nav_regions: Array = []
var nav_polygon_count := 0

func _exit_tree() -> void:
	for region in nav_regions:
		if (region as RID).is_valid():
			NavigationServer3D.free_rid(region)
	nav_regions.clear()
	if nav_map.is_valid():
		NavigationServer3D.free_rid(nav_map)
		nav_map = RID()

func _fort_obstacles_local(team: int) -> Array:
	var out: Array = []
	var bp: Vector2 = m.bases[team]
	for col in m.colliders:
		if float(col.top) < 6.4:
			continue
		if col.has("a"):
			var a := fort_world_to_local(team, Vector3(col.a.x, 0, col.a.y))
			var b := fort_world_to_local(team, Vector3(col.b.x, 0, col.b.y))
			if a.length() < 20.0 or b.length() < 20.0:
				out.append({"a": a, "b": b, "r": float(col.r)})
		else:
			var center: Vector2 = col.pos
			if center.distance_to(bp) < 20.0:
				out.append({"pos": fort_world_to_local(team,
					Vector3(center.x, 0, center.y)), "r": float(col.r)})
	return out

func _nav_cell_free(uv: Vector2, obstacles: Array) -> bool:
	var inside := uv.x >= -10.2 and uv.x <= 10.2 \
		and uv.y >= -9.2 and uv.y <= 9.2
	var gate := uv.x > 10.2 and uv.x <= 13.4 \
		and uv.y >= -7.5 and uv.y <= -3.5
	if not inside and not gate:
		return false
	for o in obstacles:
		if o.has("a"):
			if m.Logic.segment_circle_distance(o.a, o.b, uv) \
					< float(o.r) + 0.42:
				return false
		elif uv.distance_to(o.pos) < float(o.r) + 0.42:
			return false
	return true

func _build_fort_navmesh(team: int) -> NavigationMesh:
	var obstacles := _fort_obstacles_local(team)
	fort_obstacles[team] = obstacles
	var step := 1.0
	# Grille decalee pour centrer une colonne de cellules sur la
	# porte (v = -5.5), entre les deux tours de porte.
	var u_min := -10.0
	var u_max := 14.0
	var v_min := -9.0
	var v_max := 9.0
	var verts := PackedVector3Array()
	var vert_index := {}
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.42
	nav_mesh.agent_height = 1.8
	nav_mesh.cell_size = 0.5
	nav_mesh.cell_height = 0.25
	var iu := 0
	while u_min + float(iu) * step < u_max:
		var iv := 0
		while v_min + float(iv) * step < v_max:
			var center := Vector2(
				u_min + (float(iu) + 0.5) * step,
				v_min + (float(iv) + 0.5) * step)
			if _nav_cell_free(center, obstacles):
				var poly := PackedInt32Array()
				for corner in [[iu, iv], [iu + 1, iv],
						[iu + 1, iv + 1], [iu, iv + 1]]:
					var key := "%d,%d" % [corner[0], corner[1]]
					if not vert_index.has(key):
						var uv := Vector2(
							u_min + float(corner[0]) * step,
							v_min + float(corner[1]) * step)
						vert_index[key] = verts.size()
						verts.append(fort_local_to_world(team, uv))
					poly.append(int(vert_index[key]))
				nav_mesh.add_polygon(poly)
				nav_polygon_count += 1
			iv += 1
		iu += 1
	nav_mesh.vertices = verts
	return nav_mesh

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
	NavigationServer3D.map_set_cell_size(nav_map, 0.5)
	NavigationServer3D.map_set_cell_height(nav_map, 0.25)
	nav_polygon_count = 0
	for team in 2:
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(region, nav_map)
		NavigationServer3D.region_set_navigation_mesh(region,
			_build_fort_navmesh(team))
		nav_regions.append(region)
	# Les regions doivent etre synchronisees avant la premiere requete.
	NavigationServer3D.map_force_update(nav_map)

func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not nav_map.is_valid():
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(nav_map, from, to, true)
