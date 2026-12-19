extends SceneTree
## Captures refonte UI : tous les ecrans, etats et tactile.
## Desktop : xvfb-run -a godot --path . --resolution 1280x720 \
##   -s tests/capture_ui2.gd -- desktop
## Mobile : xvfb-run -a godot --path . --resolution 844x390 \
##   -s tests/capture_ui2.gd -- mobile
## Sortie : ~/workspace/pirates-fps/captures/ui2/<prefixe>-*.png

var out := ""
var prefix := "desktop"

func shot(name: String) -> void:
	await create_timer(0.3).timeout
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + prefix + "-" + name + ".png")
	print("CAP ", prefix, "-", name, " ", img.get_size())

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		prefix = String(args[0])
	out = OS.get_environment("HOME") + "/workspace/pirates-fps/captures/ui2"
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	if prefix == "mobile":
		scene.touch_mode = true
	root.add_child(scene)
	await create_timer(0.6).timeout
	# Rendu 3D allege sous Xvfb : l'UI reste a pleine resolution.
	scene._on_quality_chosen("basse")
	root.scaling_3d_scale = 0.5
	if prefix == "mobile":
		scene._apply_ui_scale()
		await create_timer(0.3).timeout
	for i in 60:
		scene._process(1.0 / 30.0)
	await shot("01-menu")
	(scene.nav_groups["menu"]["options"] as Button).grab_focus()
	await shot("02-menu-focus")
	scene._open_settings("menu")
	await shot("03-options-jeu")
	scene._show_settings_panel("controles")
	await shot("04-options-controles")
	scene._show_settings_panel("audio")
	await shot("05-options-audio")
	scene._close_settings()
	scene.tutorial_seen = false
	scene._show_tutorial()
	await shot("06-tutoriel")
	scene._tutorial_done()
	for i in 120:
		scene._process(1.0 / 30.0)
	scene.fps.hp = 62.0
	scene.fps.health_hide_t = 9.0
	scene.fps.weapon_show_t = 9.0
	scene._show_hud_banner(9.0)
	scene._update_hud_epure(1.0 / 30.0, scene.ships[0])
	scene.fps._update_hud()
	await shot("07-hud")
	scene.fps.local_pos = Vector3(0, scene.fps.deck_y(3.55), 3.55)
	scene.fps._update_hud()
	await shot("08-prompt")
	scene.fps.wheel.touch_open = prefix == "mobile"
	scene.fps.wheel._show_wheel()
	scene.fps.wheel.anim_progress = 1.0
	var vp := root.get_visible_rect().size
	scene.fps.wheel.center = vp / 2.0
	Input.warp_mouse(vp / 2.0 + Vector2(90, -150))
	scene.fps.wheel._update_hover(vp / 2.0 + Vector2(90, -150))
	scene.fps.wheel.wheel_draw.queue_redraw()
	await shot("09-roue")
	scene.fps.wheel._hide_wheel()
	scene._toggle_pause()
	await shot("10-pause")
	var resume_btn := scene.nav_groups["pause"]["reprendre"] as Button
	resume_btn.disabled = true
	await shot("11-pause-disabled")
	resume_btn.disabled = false
	scene._toggle_pause()
	scene.touch_mode = true
	scene._refresh_touch_visibility()
	scene.fps.hp = 62.0
	scene.fps.health_hide_t = 9.0
	scene.fps._update_hud()
	await shot("12-tactile")
	scene.touch_mode = false
	scene._refresh_touch_visibility()
	scene.logic.score = [3, 1]
	scene.logic.winner = 0
	scene.end_label.text = "Victoire des violets !"
	scene.end_title_label.text = "Capitaine de renom"
	scene.end_stats_label.text = "Score 3 : 1 · bataille de 4 min 12 s · difficulté normal\nTes bordées : 18 · impacts : 21 (39 %) · navires coulés par toi : 2"
	scene.end_panel.visible = true
	scene.game_state = "ended"
	scene._refresh_hud_visibility()
	await shot("13-fin")
	quit(0)
