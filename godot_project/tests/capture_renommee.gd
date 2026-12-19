extends SceneTree
## Captures renommée : carte en main avec croix, bannière de
## livraison, fin victoire avec titre, fin égalité au temps.
## Usage sous Xvfb :
## RENOMMEE_CAPTURE_OUT=/tmp/renommee xvfb-run -a godot --path . \
##   --resolution 1280x720 -s tests/capture_renommee.gd

var out := "/tmp/renommee-captures"


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + shot_name + ".png")
	print("CAP ", shot_name, " ", img.get_size())


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var env_out := OS.get_environment("RENOMMEE_CAPTURE_OUT")
	if env_out != "":
		out = env_out
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.tutorial_seen = true
	scene._start_game()
	for i in 60:
		scene._process(1.0 / 30.0)
	# État de partie lisible : or, renommée, un coffre marqué.
	scene.butin_clear_chests()
	scene.butin_register_chest("coffre_capture", Vector2(0, -95), 120, true)
	scene.butin_register_chest("coffre_sud", Vector2(0, 105), 80)
	scene.renommee.add_gold(0, 140, 85)
	scene.renommee.add_gold(1, 60, 40)
	scene.logic.score = [1, 1]
	scene.match_time = 214.0
	# Carte en main levée.
	scene.fps.equip("map")
	scene.fps.item_raised = true
	for i in 10:
		scene._process(1.0 / 30.0)
		scene.fps.item_raised = true
	assert(scene.map_overlay.visible, "carte en main visible")
	await shot("renommee_carte")
	# Bannière de livraison : message court + contexte or et renommée.
	scene.fps.item_raised = false
	scene.butin_deliver_chest(0, "coffre_capture")
	for i in 20:
		scene._process(1.0 / 30.0)
	assert(scene.top_panel.visible, "bannière de contexte visible")
	await shot("renommee_banniere")
	# Fin victoire aux captures : titre gagné, or, renommée, points.
	scene.logic.score = [3, 1]
	scene.match_time = 372.0
	scene._finish_match(0, "captures")
	for i in 30:
		scene._process(1.0 / 30.0)
	assert(scene.end_panel.visible, "écran de fin visible")
	await shot("renommee_fin_victoire")
	# Fin égalité au temps : points combinés égaux, dite proprement.
	scene._restart()
	scene.renommee.add_gold(0, 100, 60)
	scene.renommee.add_gold(1, 250, 60)
	scene.logic.score = [2, 1]
	scene.match_time = 480.0
	scene._finish_match(scene.renommee.decide(scene.logic.score), "temps")
	for i in 30:
		scene._process(1.0 / 30.0)
	assert(scene.end_label.text.contains("Égalité"), "égalité affichée")
	await shot("renommee_fin_egalite")
	quit(0)
