extends SceneTree
## Capture des personnages coniques de AssetsCharacters sur fond
## neutre : 3 angles (face depuis -Z, trois-quarts avant droit,
## profil depuis +X) pour les 2 couleurs d'equipe et les 3
## variantes, puis les etats walk, swim, aim, shoot, carry, dead
## en trois-quarts, et un groupe des deux equipes. Verifie au
## passage les AABB : hauteur idle, corps mort a plat, corps en
## nage allonge vers -Z.
## Sortie : ~/workspace/pirates-fps/captures/perso/<nom>.png
## Lancement, comme les autres capture_* :
## xvfb-run ~/tools/godot44/godot --path godot_project \
##   --resolution 900x900 --script res://tests/capture_characters.gd

const Perso := preload("res://scripts/ctf/assets_characters.gd")
const OUT_DIR := "/workspace/pirates-fps/captures/perso/"
# Couleurs d'equipe de main.gd : Violets, Rouges.
const VIOLET := Color(0.49, 0.23, 0.93)
const ROUGE := Color(0.85, 0.22, 0.16)
const VIEWS := {
	"face": Vector3(0.0, 0.16, -1.0),
	"trois_quarts": Vector3(0.85, 0.5, -1.0),
	"profil": Vector3(1.0, 0.16, 0.0),
	"dos": Vector3(-0.4, 0.3, 1.0),
}

var _cam: Camera3D
var _ground: MeshInstance3D
var _holder: Node3D
var _out_dir: String
var _count := 0
var _failures := 0


func _init() -> void:
	_run.call_deferred()


func _aabb_of(node: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var box: AABB = mi.global_transform * mi.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child in n.get_children():
			stack.append(child)
	return result


func _check(label: String, ok: bool, detail: String) -> void:
	print("CHECK ", label, " ", "OK" if ok else "ECHEC", " ", detail)
	if not ok:
		_failures += 1


## Cadre le sujet par son AABB, sol sous le bas de l'AABB, puis
## capture chaque vue demandee sous <name>_<vue>.png (ou <name>.png
## si une seule vue "trois_quarts" est demandee avec suffix=false).
func _shoot(subject: Node3D, name: String, views: Array,
		suffix := true) -> AABB:
	_holder.add_child(subject)
	await process_frame
	var box := _aabb_of(subject)
	var center := box.get_center()
	var radius: float = maxf(box.size.length() * 0.5, 0.05)
	subject.position = -center
	_ground.position.y = -box.size.y * 0.5 - 0.015
	var dist := radius / tan(deg_to_rad(_cam.fov * 0.5)) * 1.10
	print("SUJET ", name, " taille=", box.size, " centre=", center)
	for view_name in views:
		var dir: Vector3 = VIEWS[view_name].normalized()
		_cam.position = dir * dist
		_cam.look_at(Vector3.ZERO, Vector3.UP)
		await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		var file: String = name + ("_" + view_name if suffix else "") \
				+ ".png"
		img.save_png(_out_dir + file)
		_count += 1
		print("CAP ", _out_dir + file, " ", img.get_size())
	_holder.remove_child(subject)
	subject.queue_free()
	await process_frame
	return box


func _run() -> void:
	_out_dir = OS.get_environment("HOME") + OUT_DIR
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.70, 0.68, 0.64)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.90, 0.88, 0.84)
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	root.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 140, 0)
	fill.light_energy = 0.35
	root.add_child(fill)

	_ground = MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(40, 40)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.48, 0.46, 0.43)
	gmat.roughness = 1.0
	gm.material = gmat
	_ground.mesh = gm
	root.add_child(_ground)

	_cam = Camera3D.new()
	_cam.fov = 32.0
	root.add_child(_cam)
	_cam.current = true

	_holder = Node3D.new()
	root.add_child(_holder)

	# Idle, 3 angles, 2 couleurs, 3 variantes.
	var combos := [
		["violet_capitaine", VIOLET, 0],
		["rouge_matelot", ROUGE, 1],
		["violet_barbu", VIOLET, 2],
	]
	for combo in combos:
		var p := Perso.make_pirate(combo[1], combo[2])
		Perso.animate(p, "idle", 0.6)
		var views := ["face", "trois_quarts", "profil"]
		if combo[2] == 0:
			views.append("dos")
		var box := await _shoot(p, combo[0], views)
		_check(combo[0] + " hauteur", box.size.y > 1.65
				and box.size.y < 2.15, "y=%.2f" % box.size.y)
		_check(combo[0] + " sol", box.position.y > -0.03,
				"bas=%.3f" % box.position.y)

	# Etats, capitaine violet, trois-quarts ; profil en plus pour
	# walk et swim (verification avant -Z et corps horizontal).
	var states := [
		["etat_walk", "walk", 0.34, ["trois_quarts", "profil"]],
		["etat_swim", "swim", 0.45, ["trois_quarts", "profil"]],
		["etat_aim", "aim", 0.6, ["trois_quarts"]],
		["etat_shoot", "shoot", 0.05, ["trois_quarts"]],
		["etat_carry", "carry", 0.34, ["trois_quarts"]],
		["etat_dead", "dead", 1.2, ["trois_quarts", "profil"]],
	]
	for st in states:
		var p := Perso.make_pirate(VIOLET, 0)
		Perso.animate(p, st[1], st[2])
		var box := await _shoot(p, st[0], st[3], st[3].size() > 1)
		if st[1] == "dead":
			_check("dead a plat", box.size.y < 0.95,
					"y=%.2f z=%.2f" % [box.size.y, box.size.z])
		if st[1] == "swim":
			_check("swim allonge", box.size.z > 1.45
					and box.size.y < 1.5,
					"y=%.2f z=%.2f" % [box.size.y, box.size.z])

	# Groupe : les deux equipes cote a cote, variantes melangees,
	# pour juger silhouettes et lisibilite des couleurs de loin.
	var group := Node3D.new()
	var crew := [
		[VIOLET, 0, -1.5, "idle", 0.6],
		[VIOLET, 1, -0.9, "walk", 0.34],
		[VIOLET, 2, -0.3, "carry", 0.34],
		[ROUGE, 2, 0.3, "idle", 1.4],
		[ROUGE, 0, 0.9, "aim", 0.6],
		[ROUGE, 1, 1.5, "walk", 0.67],
	]
	for c in crew:
		var p := Perso.make_pirate(c[0], c[1])
		p.position.x = c[2]
		Perso.animate(p, c[3], c[4])
		group.add_child(p)
	await _shoot(group, "groupe", ["face", "trois_quarts"])

	print("PERSO_CAPTURE_OK count=", _count, " echecs=", _failures)
	quit(1 if _failures > 0 else 0)
