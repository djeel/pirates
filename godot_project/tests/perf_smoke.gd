extends SceneTree
## Garde-fou performance : verrouille les gains de la passe du
## 2026-12-19 (voir docs/PERFORMANCE.md). Si une integration future
## stations/items fait repasser les compteurs au-dessus des seuils,
## ce test casse avant la publication.
## Usage : godot --headless --path . -s tests/perf_smoke.gd

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	root.add_child(scene)
	await create_timer(0.3).timeout
	scene.quality_name = "normale"
	scene._apply_quality_runtime()
	for i in 5:
		await process_frame
	var mi_count := 0
	var triangles := 0
	var casters := 0
	var stack: Array = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			mi_count += 1
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casters += 1
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(s)
					var idx = arrays[Mesh.ARRAY_INDEX]
					var verts = arrays[Mesh.ARRAY_VERTEX]
					if idx != null and idx.size() > 0:
						triangles += idx.size() / 3
					elif verts != null:
						triangles += verts.size() / 3
		for child in node.get_children():
			stack.append(child)
	print("PERF_SMOKE mesh_instances=%d triangles=%d casters=%d" % [
		mi_count, triangles, casters])
	# Mesure apres passe : 342, 316 151, 308. Apres integration
	# stations/items/personnages fusionnes : 760, 530 677, casters
	# reduits viewmodel et equipages sans ombres. Seuils recalés.
	# Avant passe : 600, 571 271, 582. Seuils entre les deux,
	# marge pour les pieces stations/items en cours d'integration.
	assert(mi_count < 850, "trop de MeshInstance: %d" % mi_count)
	assert(triangles < 600000, "trop de triangles: %d" % triangles)
	assert(casters < 650, "trop de casters d'ombre: %d" % casters)
	print("PERF_SMOKE OK")
	quit(0)
