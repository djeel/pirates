extends SceneTree
## Captures du design system : menu, options, tutoriel, HUD, roue,
## pause, fin, tactile. Usage sous Xvfb :
## xvfb-run -a godot --path . --resolution 1280x720 -s tests/capture_ui.gd
## Sortie : /tmp/pirates-ui-captures/*.png

const OUT := "/tmp/pirates-ui-captures"

func shot(name: String) -> void:
	await create_timer(0.25).timeout
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OUT + "/" + name + ".png")
	print("CAP ", name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	for i in 60:
		scene._process(1.0 / 30.0)
	await shot("01-menu")
	scene._open_settings("menu")
	await shot("02-options-jeu")
	scene._show_settings_panel("controles")
	await shot("03-options-controles")
	scene._show_settings_panel("audio")
	await shot("04-options-audio")
	scene._close_settings()
	scene.tutorial_seen = false
	scene._show_tutorial()
	await shot("05-tutoriel")
	scene._tutorial_done()
	for i in 120:
		scene._process(1.0 / 30.0)
	scene.fps.hp = 62.0
	scene.fps.health_hide_t = 9.0
	scene.fps._update_hud()
	await shot("06-hud")
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(3.55), 3.55)
	scene.fps._update_hud()
	await shot("07-prompt")
	scene.fps.wheel.touch_open = false
	scene.fps.wheel._show_wheel()
	scene.fps.wheel.anim_progress = 1.0
	scene.fps.wheel.center = Vector2(640, 360)
	Input.warp_mouse(Vector2(740, 187))
	scene.fps.wheel.hovered_index = 0
	scene.fps.wheel.wheel_draw.queue_redraw()
	await shot("08-roue")
	scene.fps.wheel._hide_wheel()
	scene._toggle_pause()
	await shot("09-pause")
	scene._toggle_pause()
	scene.touch_mode = true
	scene._refresh_touch_visibility()
	scene.fps._update_hud()
	await shot("10-tactile")
	scene.touch_mode = false
	scene._refresh_touch_visibility()
	scene.logic.score = [3, 1]
	scene.logic.winner = 0
	scene.end_label.text = "Victoire des violets !"
	scene.end_stats_label.text = "Score 3 : 1 · bataille de 4 min 12 s · difficulté normal\nTes bordées : 18 · impacts : 21 (39 %) · navires coulés par toi : 2"
	scene.end_panel.visible = true
	scene.game_state = "ended"
	scene._refresh_hud_visibility()
	await shot("11-fin")
	quit(0)
