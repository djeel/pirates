extends SceneTree
## Rapport de performance mesure.
## Usage reel (rendu) : xvfb-run godot --path . --resolution 1280x720 -s tests/perf_report.gd -- [qualite] [frames]
## En headless, seuls les compteurs statiques sont valables : draw
## calls, primitives et objets valent zero, le temps par frame ne
## couvre que la logique CPU. Les temps sous Xvfb sont du rendu
## logiciel : ils ne disent rien du FPS sur un vrai GPU, ils servent
## a comparer avant/apres dans les memes conditions.
## Sortie : totaux, puis MeshInstance, surfaces, triangles et
## casters d'ombre par categorie (ancetre nomme le plus proche).

func _category(node: Node, scene: Node) -> String:
	var cur: Node = node
	while cur != null and cur != scene:
		var n := String(cur.name)
		if n.begins_with("Ile_"):
			return "iles"
		if n.begins_with("Fort_"):
			return "forts"
		if n == "Navigation":
			return "navigation"
		if n in ["helm", "cannon", "sail_winch", "anchor_capstan",
				"repair_hatch", "supply_barrel", "ammo_crate",
				"banana_crate"]:
			return "stations"
		if n in ["pistol", "sniper", "saber", "spyglass", "compass",
				"lantern", "map", "bucket", "fruit", "plank",
				"HandAnchor", "PistolInstance", "SniperInstance"]:
			return "items_viewmodel"
		cur = cur.get_parent()
	return "autre_navires_bots"

func count_nodes(node: Node, scene: Node, acc: Dictionary) -> void:
	acc.nodes += 1
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		acc.mesh_instances += 1
		if mi.is_visible_in_tree():
			acc.visible_mesh_instances += 1
		var cat := _category(mi, scene)
		if not acc.cats.has(cat):
			acc.cats[cat] = {"mi": 0, "visibles": 0, "surfaces": 0,
				"triangles": 0, "casters": 0}
		var c: Dictionary = acc.cats[cat]
		c.mi += 1
		if mi.is_visible_in_tree():
			c.visibles += 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			acc.casters += 1
			c.casters += 1
		var mesh := mi.mesh
		if mesh:
			acc.unique_meshes[mesh.get_instance_id()] = true
			for s in mesh.get_surface_count():
				acc.surfaces += 1
				c.surfaces += 1
				var arrays := mesh.surface_get_arrays(s)
				var verts = arrays[Mesh.ARRAY_VERTEX]
				var idx = arrays[Mesh.ARRAY_INDEX]
				var tris := 0
				if idx != null and idx.size() > 0:
					tris = idx.size() / 3
				elif verts != null:
					tris = verts.size() / 3
				acc.triangles += tris
				c.triangles += tris
	if node is GPUParticles3D:
		acc.particle_emitters += 1
		acc.particles_max += (node as GPUParticles3D).amount
	for child in node.get_children():
		count_nodes(child, scene, acc)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var quality: String = args[0] if args.size() > 0 else "normale"
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	root.add_child(scene)
	await create_timer(0.3).timeout
	scene.quality_name = quality
	scene._apply_quality_runtime()
	scene.game_state = "playing"
	# Chauffe : shaders et premieres frames hors mesure.
	for i in 60:
		await process_frame
	var frames := int(args[1]) if args.size() > 1 else 150
	var draw_calls := 0.0
	var primitives := 0.0
	var objects := 0.0
	var t0 := Time.get_ticks_msec()
	for i in frames:
		await process_frame
		draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	var acc := {"nodes": 0, "mesh_instances": 0,
		"visible_mesh_instances": 0, "surfaces": 0, "casters": 0,
		"triangles": 0, "particle_emitters": 0, "particles_max": 0,
		"cats": {}, "unique_meshes": {}}
	count_nodes(scene, scene, acc)
	print("PERF qualite=%s frames=%d temps=%.2fs ms_par_frame=%.1f (rendu logiciel Xvfb si applicable)" % [
		quality, frames, elapsed, elapsed * 1000.0 / frames])
	print("PERF draw_calls_moy=%.0f primitives_moy=%.0f objets_moy=%.0f" % [
		draw_calls / frames, primitives / frames, objects / frames])
	print("PERF statique noeuds=%d mesh_instances=%d visibles=%d surfaces=%d triangles=%d casters_ombre=%d meshes_uniques=%d emetteurs_particules=%d particules_max=%d" % [
		acc.nodes, acc.mesh_instances, acc.visible_mesh_instances,
		acc.surfaces, acc.triangles, acc.casters,
		acc.unique_meshes.size(),
		acc.particle_emitters, acc.particles_max])
	var cat_names: Array = acc.cats.keys()
	cat_names.sort()
	for cat in cat_names:
		var c: Dictionary = acc.cats[cat]
		print("PERF cat=%s mi=%d visibles=%d surfaces=%d triangles=%d casters=%d" % [
			cat, c.mi, c.visibles, c.surfaces, c.triangles, c.casters])
	print("PERF preset eau_subdiv=%d particules=%.2f sillage=%.2fs plancher_dyn=%.2f" % [
		scene.water_subdiv, scene.quality_particle_ratio,
		scene.quality_wake_interval, scene.quality_dyn_floor])
	print("PERF memoire_statique_mo=%.1f" % [
		float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0])
	quit(0)
