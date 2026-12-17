extends SceneTree
## Simulation bots contre bots sur le vrai jeu, pas manuel fixe
## dt = 1/30 s : deterministe, plus fidele qu'un time_scale eleve
## (a x8 le dt de frame depassait 0.13 s et faussait les combats).
## Usage : godot --headless --path . -s tests/sim_bots.gd -- [manches] [duree_max_s] [difficulte]
## Chaque manche : adresses des bots et phase du vent randomisees
## (graine fixe par manche, reproductible), premier a 3 captures ou
## duree max atteinte (equipe en tete gagne, egalite si score egal).

const DT := 1.0 / 30.0

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var matches: int = int(args[0]) if args.size() > 0 else 10
	var max_seconds: float = float(args[1]) if args.size() > 1 else 600.0
	var difficulty: String = args[2] if args.size() > 2 else "normal"
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	scene.set_difficulty(difficulty)
	root.add_child(scene)
	scene.set_process(false)
	await create_timer(0.2).timeout
	var wins := [0, 0]
	var draws := 0
	var timeouts := 0
	var total_captures := [0, 0]
	var durations: Array = []
	var capture_times: Array = []
	var sinkings := 0
	var role_counts := {}
	var role_samples := 0
	for match_i in matches:
		var mrng := RandomNumberGenerator.new()
		mrng.seed = 91000 + match_i * 131
		seed(91000 + match_i * 131)
		scene.rng.seed = 91000 + match_i * 131
		scene.wind_phase = mrng.randf_range(0.0, 2400.0)
		for ship in scene.ships:
			ship.skill = mrng.randf_range(0.75, 1.05)
		scene._restart()
		var start_time: float = scene.time
		var last_capture_time: float = scene.time
		var last_score := [0, 0]
		var was_sinking := {}
		var winner := -1
		var max_steps := int(max_seconds / DT)
		for step in max_steps:
			scene._process(DT)
			if step % 30 == 0:
				role_samples += 1
				for ship in scene.ships:
					role_counts[ship.role] = int(role_counts.get(ship.role, 0)) + 1
			if step % 1800 == 1799:
				await process_frame
			for ship in scene.ships:
				var sinking: bool = ship.sinking > 0.0
				if sinking and not bool(was_sinking.get(ship.id, false)):
					sinkings += 1
				was_sinking[ship.id] = sinking
			for team in 2:
				if scene.logic.score[team] > last_score[team]:
					capture_times.append(scene.time - last_capture_time)
					last_capture_time = scene.time
					last_score[team] = scene.logic.score[team]
			if scene.logic.winner != -1:
				winner = scene.logic.winner
				break
		if winner == -1:
			timeouts += 1
			if scene.logic.score[0] > scene.logic.score[1]:
				winner = 0
			elif scene.logic.score[1] > scene.logic.score[0]:
				winner = 1
		var duration: float = scene.time - start_time
		durations.append(duration)
		total_captures[0] += scene.logic.score[0]
		total_captures[1] += scene.logic.score[1]
		if winner == -1:
			draws += 1
		else:
			wins[winner] += 1
		print("SIM manche %d score %d:%d vainqueur %s duree %.0fs" % [
			match_i + 1, scene.logic.score[0], scene.logic.score[1],
			"nul" if winner == -1 else scene.TEAM_NAMES[winner], duration])
	var avg_duration := 0.0
	for d in durations:
		avg_duration += d
	avg_duration /= maxf(1.0, float(durations.size()))
	var avg_capture := 0.0
	for c in capture_times:
		avg_capture += c
	avg_capture /= maxf(1.0, float(capture_times.size()))
	print("SIM RESUME manches=%d difficulte=%s dt=1/30 manuel duree_moy=%.0fs victoires violets=%d rouges=%d nuls=%d timeouts=%d" % [
		matches, difficulty, avg_duration, wins[0], wins[1], draws, timeouts])
	print("SIM captures totales violets=%d rouges=%d (moy/manche %.2f / %.2f) temps_moyen_capture=%.0fs navires_coules=%d" % [
		total_captures[0], total_captures[1],
		float(total_captures[0]) / matches, float(total_captures[1]) / matches,
		avg_capture, sinkings])
	var role_parts: Array = []
	for role in role_counts:
		role_parts.append("%s %.0f%%" % [role,
			100.0 * float(role_counts[role]) / maxf(1.0, float(role_samples * 6))])
	print("SIM roles (echantillons %d) : %s" % [role_samples, ", ".join(role_parts)])
	quit(0)
