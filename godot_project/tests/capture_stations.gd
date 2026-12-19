extends SceneTree
## Captures des stations du navire (assets_stations.gd), 3 angles par
## station, barre en plus de face cote barreur et de profil.
## Usage : xvfb-run ~/tools/godot44/godot --path . --resolution 960x720
##   -s tests/capture_stations.gd
## Sortie : ~/workspace/pirates-fps/captures/stations/station_*.png
## Azimut camera : 0 = cote poupe (+Z, point de vue du barreur),
## 90 = tribord (+X), 180 = cote proue (-Z). Proue du navire vers -Z.
## Verifie aussi la coplanarite chiffree des manches de barre, des
## manivelles du treuil et des barres du cabestan ; code retour 1 si
## un ecart depasse 1 mm.

const Stations := preload("res://scripts/ctf/assets_stations.gd")

var cam: Camera3D
var out_dir := ""

func _shot(file_name: String, az_deg: float, el_deg: float,
		dist: float, target_y: float) -> void:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	var target := Vector3(0, target_y, 0)
	cam.position = target + Vector3(sin(az) * cos(el), sin(el),
		cos(az) * cos(el)) * dist
	cam.look_at(target, Vector3.UP)
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir + "/" + file_name + ".png")
	print("CAP ", file_name, " az=", az_deg, " el=", el_deg, " ", img.get_size())

func _beam_ends(mi: MeshInstance3D) -> Array:
	var h: float = (mi.mesh as CylinderMesh).height
	var axis: Vector3 = mi.basis.y.normalized()
	return [mi.position - axis * h * 0.5, mi.position + axis * h * 0.5]

func _check_geometry() -> bool:
	var ok := true
	# Barre : extremites des 8 manches et rayons a z = 0 dans le rotor.
	var helm: Node3D = Stations.make_helm()
	var rotor: Node3D = helm.get_node("wheel_rotor")
	var zs: Array = []
	for i in 8:
		var tip: Node3D = rotor.get_node("handle_tip_%d" % i)
		zs.append(tip.position.z)
		for part in ["spoke_%d" % i, "handle_%d" % i]:
			for end in _beam_ends(rotor.get_node(part)):
				zs.append((end as Vector3).z)
	var z_min: float = zs.min()
	var z_max: float = zs.max()
	print("GEOM barre manches z min=", z_min, " max=", z_max,
		" ecart=", z_max - z_min, " (", zs.size(), " points)")
	if z_max - z_min > 0.001:
		ok = false
	var rim: MeshInstance3D = rotor.get_node("rim")
	var aabb: AABB = rim.transform * rim.mesh.get_aabb()
	print("GEOM barre anneau AABB taille=", aabb.size,
		" (plan XY si z petit devant x et y)")
	if aabb.size.z > 0.12 or aabb.size.x < 1.2 or aabb.size.y < 1.2:
		ok = false
	helm.free()
	# Treuil : chaque manivelle dans un plan YZ, x constant par bras.
	var winch: Node3D = Stations.make_sail_winch()
	var wrotor: Node3D = winch.get_node("winch_rotor")
	for child in wrotor.get_children():
		if child.name.begins_with("crank_arm"):
			var ends := _beam_ends(child)
			var dx: float = absf((ends[0] as Vector3).x
				- (ends[1] as Vector3).x)
			print("GEOM treuil ", child.name, " ecart x du bras=", dx)
			if dx > 0.001:
				ok = false
	winch.free()
	# Cabestan : pointes des barres toutes a la meme hauteur.
	var capstan: Node3D = Stations.make_anchor_capstan()
	var crotor: Node3D = capstan.get_node("capstan_rotor")
	var ys: Array = []
	for i in 6:
		ys.append((crotor.get_node("bar_tip_%d" % i) as Node3D).position.y)
	print("GEOM cabestan barres y min=", ys.min(), " max=", ys.max())
	if float(ys.max()) - float(ys.min()) > 0.001:
		ok = false
	capstan.free()
	print("GEOM ", "OK" if ok else "ECHEC")
	return ok

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	out_dir = OS.get_environment("HOME") \
		+ "/workspace/pirates-fps/captures/stations"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var geom_ok := _check_geometry()
	# Decor minimal : pont en planches selon Z, ciel bleu franc.
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.35, 0.65, 0.90)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.82, 0.90)
	e.ambient_light_energy = 0.75
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	root.add_child(sun)
	for i in 17:
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.1, 9.0)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.42, 0.27) if i % 2 == 0 \
			else Color(0.48, 0.36, 0.23)
		m.roughness = 0.9
		bm.material = m
		plank.mesh = bm
		plank.position = Vector3(-3.36 + float(i) * 0.42, -0.05, 0)
		root.add_child(plank)
	cam = Camera3D.new()
	cam.fov = 42.0
	root.add_child(cam)
	await process_frame
	var jobs := [
		["barre", Stations.make_helm(), 0.95, 4.0],
		["canon", Stations.make_cannon(1.0), 0.55, 3.9],
		["treuil", Stations.make_sail_winch(), 0.55, 3.8],
		["cabestan", Stations.make_anchor_capstan(), 0.60, 4.2],
		["trappe", Stations.make_repair_hatch(), 0.25, 3.6],
		["tonneau", Stations.make_barrel(), 0.50, 3.0],
		["caisse_munitions", Stations.make_ammo_crate(), 0.50, 3.2],
		["caisse_bananes", Stations.make_banana_crate(), 0.50, 3.2],
	]
	for job in jobs:
		var key: String = job[0]
		var station: Node3D = job[1]
		root.add_child(station)
		# Poses de demonstration des noeuds animables.
		match key:
			"barre":
				station.get_node("wheel_rotor").rotation.z = 0.30
			"canon":
				station.get_node("barrel_pivot").rotation.z = 0.16
			"treuil":
				station.get_node("winch_rotor").rotation.x = 0.55
			"cabestan":
				station.get_node("capstan_rotor").rotation.y = 0.35
			"trappe":
				station.get_node("hatch_lid").rotation.x = -0.55
		await _shot("station_" + key + "_a", 38.0, 24.0, job[3], job[2])
		await _shot("station_" + key + "_b", -52.0, 16.0, job[3], job[2])
		await _shot("station_" + key + "_c", 145.0, 34.0, job[3], job[2])
		if key == "barre":
			# Face cote barreur : camera en +Z, regard vers la proue.
			await _shot("station_barre_face_barreur", 0.0, 8.0, 3.7, 0.95)
			# Profil : camera tribord, plan de la roue vu par la tranche.
			await _shot("station_barre_profil", 90.0, 6.0, 3.7, 0.95)
		station.queue_free()
		await process_frame
	print("STATIONS_CAPTURE_", "OK" if geom_ok else "GEOM_ECHEC")
	quit(0 if geom_ok else 1)
