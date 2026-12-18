extends SceneTree
var failures := 0
func check(cond: bool, label: String) -> void:
	if cond:
		print("BOUCLE OK ", label)
	else:
		failures += 1
		print("BOUCLE FAIL ", label)
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	check(scene.game_state == "menu", "menu au lancement")
	scene.tutorial_seen = true
	scene._start_game()
	check(scene.game_state == "playing", "partie lancee")
	check(scene.fps.mode == "deck" and scene.fps.hp == 100.0, "spawn sur le pont")
	scene.fps.damage_player(200.0)
	check(scene.fps.dead_t > 0.0, "mort declenchee")
	for i in 100:
		scene._process(0.1)
	check(scene.fps.dead_t <= 0.0 and scene.fps.hp == 100.0, "respawn vie pleine")
	for i in 30:
		scene._process(0.1)
	scene._restart()
	check(scene.game_state == "playing" and scene.logic.score == [0, 0],
		"rejouer remet la partie a zero")
	scene._go_menu()
	check(scene.game_state == "menu", "retour menu")
	if failures == 0:
		print("BOUCLE SMOKE OK")
		quit(0)
	else:
		print("BOUCLE SMOKE FAILURES ", failures)
		quit(1)
