extends SceneTree
## Capture des items de AssetsItems sur fond neutre, 3 angles par item :
## face (depuis +Z, cote porteur), trois-quarts (depuis +X +Y +Z),
## cote (depuis +X, profil). Sert a verifier orientations et pivots :
## avant = -Z, haut = +Y, droite = +X (voir assets_items.gd).
## Sortie : ~/workspace/pirates-fps/captures/items/<item>_<angle>.png
## Lancement, comme les autres capture_* :
## xvfb-run ~/tools/godot44/godot --path godot_project \
##   --resolution 900x900 --script res://tests/capture_items.gd

const AssetsItems := preload("res://scripts/ctf/assets_items.gd")
const OUT_DIR := "/workspace/pirates-fps/captures/items/"
const VIEWS := {
	"face": Vector3(0.0, 0.14, 1.0),
	"trois_quarts": Vector3(0.85, 0.55, 1.0),
	"cote": Vector3(1.0, 0.18, 0.0),
}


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


func _run() -> void:
	var out_dir: String = OS.get_environment("HOME") + OUT_DIR
	DirAccess.make_dir_recursive_absolute(out_dir)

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

	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(40, 40)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.48, 0.46, 0.43)
	gmat.roughness = 1.0
	gm.material = gmat
	ground.mesh = gm
	root.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 32.0
	root.add_child(cam)
	cam.current = true

	var holder := Node3D.new()
	root.add_child(holder)

	var count := 0
	for item_name in AssetsItems.ITEM_NAMES:
		var item: Node3D = AssetsItems.make_item(item_name)
		holder.add_child(item)
		await process_frame
		var box := _aabb_of(item)
		var center := box.get_center()
		var radius: float = maxf(box.size.length() * 0.5, 0.05)
		item.position = -center
		ground.position.y = -box.size.y * 0.5 - 0.015
		var dist := radius / tan(deg_to_rad(cam.fov * 0.5)) * 1.08
		print("ITEM ", item_name, " taille=", box.size, " centre=", center)
		for view_name in VIEWS:
			var dir: Vector3 = VIEWS[view_name].normalized()
			cam.position = dir * dist
			cam.look_at(Vector3.ZERO, Vector3.UP)
			await process_frame
			await process_frame
			var img := root.get_texture().get_image()
			var path: String = out_dir + item_name + "_" + view_name + ".png"
			img.save_png(path)
			count += 1
			print("CAP ", path, " ", img.get_size())
		holder.remove_child(item)
		item.queue_free()
		await process_frame
	print("ITEMS_CAPTURE_OK count=", count)
	quit(0)
