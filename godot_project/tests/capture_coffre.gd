extends SceneTree
## Capture du coffre isole sur fond neutre, 3 angles par variante
## (pipeline assets : face +Z serrure, trois-quarts, cote +X poignee),
## plus la vue portee mains et coffre de face.
## Sortie : ~/workspace/pirates-fps/captures/coffre/*.png
## Lancement : xvfb-run ~/tools/godot44/godot --path godot_project
##   --resolution 900x900 --script res://tests/capture_coffre.gd

const Butin := preload("res://scripts/ctf/butin.gd")
const OUT := "/workspace/pirates-fps/captures/coffre/"
const VIEWS := {
	"face": Vector3(0.0, 0.55, 2.6),
	"trois_quarts": Vector3(1.9, 1.35, 2.2),
	"cote": Vector3(2.7, 0.55, 0.0),
	"dessus": Vector3(0.4, 3.0, 0.9),
}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(
		OS.get_environment("HOME") + OUT)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.70, 0.68, 0.64)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.90, 0.88, 0.84)
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(30, 30)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.48, 0.46, 0.43)
	gmat.roughness = 1.0
	gm.material = gmat
	ground.mesh = gm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 34.0
	root.add_child(cam)
	for kind in ["commun", "rare", "maudit"]:
		var chest := Butin.make_chest(kind)
		root.add_child(chest)
		for view_name in VIEWS:
			cam.position = VIEWS[view_name]
			cam.look_at(Vector3(0, 0.36, 0), Vector3.UP)
			await process_frame
			await process_frame
			var img := root.get_texture().get_image()
			img.save_png(OS.get_environment("HOME") + OUT
				+ kind + "_" + view_name + ".png")
			print("CAP coffre ", kind, " ", view_name)
		chest.queue_free()
		await process_frame
	# Vue portee : mains, avant-bras violets, serrure face camera.
	var carried := Butin.make_carried_view("rare",
		Color(0.49, 0.23, 0.93))
	carried.position = Vector3(0, 0.55, 0)
	root.add_child(carried)
	cam.position = Vector3(0, 0.62, 2.4)
	cam.look_at(Vector3(0, 0.42, 0), Vector3.UP)
	await process_frame
	await process_frame
	var img2 := root.get_texture().get_image()
	img2.save_png(OS.get_environment("HOME") + OUT + "porte_face.png")
	print("CAP coffre porte_face")
	print("COFFRE_CAPTURES_OK")
	quit(0)
