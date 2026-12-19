extends SceneTree
## Tests d'integration update Butin et renommee : les coutures entre
## butin (coffres physiques), renommee (or, titres, minuteur), mer
## vivante (secrets) et equilibrage (loot_points, role butin).
## Scene reelle CTF.tscn, joueur bot pour ne pas toucher la
## persistance locale.
## Usage : godot --headless --path godot_project \
##   -s tests/integration_butin_tests.gd

var failures := 0
var checks := 0


func check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("INTEGRATION OK ", label)
	else:
		failures += 1
		print("INTEGRATION FAIL ", label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://scenes/CTF.tscn").instantiate()
	scene.player_is_bot = true
	root.add_child(scene)
	await create_timer(0.6).timeout
	scene.set_process(false)
	var butin: Node = scene.butin
	var renommee: RefCounted = scene.renommee
	var mer: Node = scene.mer
	check(butin != null and mer != null and renommee != null,
		"les quatre modules sont branches")

	# Registre carte : les vrais coffres, aucune rumeur.
	check(renommee.chests.size() == butin.chests.size(),
		"registre = coffres physiques (%d)" % renommee.chests.size())
	var rumeur := false
	var registre_fidele := true
	for id in renommee.chests:
		if String(id).begins_with("rumeur"):
			rumeur = true
	for chest in butin.chests:
		var entry: Dictionary = renommee.chests.get(
			"coffre_%d" % int(chest.id), {})
		if entry.is_empty() or int(entry.value) != int(chest.value) \
				or (entry.pos as Vector2).distance_to(
					Vector2(chest.pos.x, chest.pos.z)) > 0.01:
			registre_fidele = false
	check(not rumeur, "aucune rumeur au registre")
	check(registre_fidele, "positions et valeurs du registre reelles")
	var target: Dictionary = renommee.chest_target(scene.ships[0].pos)
	check(not target.is_empty()
		and String(target.id).begins_with("coffre_"),
		"croix carte sur un vrai coffre : " + String(target.id))

	# loot_points equilibrage : coffres prenables seulement, maudit
	# jamais propose aux bots.
	scene._refresh_roles()
	var loot: Array = scene.loot_points
	var prenables := 0
	for chest in butin.chests:
		if String(chest.state) in ["sol", "flotte"]:
			prenables += 1
	check(loot.size() == prenables,
		"loot_points = coffres prenables (%d)" % loot.size())
	var loot_ok := true
	for entry in loot:
		if float(entry.value) < 50.0 or not entry.has("pos") \
				or not entry.has("taken"):
			loot_ok = false
	check(loot_ok, "loot_points formes {pos, value, taken}")

	# Role butin equilibrage > vrai chasseur butin, un par equipe.
	# Etat propre : la scene a pu assigner un chasseur au demarrage.
	for ship in scene.ships:
		ship.erase("butin_cible")
		ship.erase("butin_coffre")
		ship.role = "attaquant"
	for chest in butin.chests:
		chest.reserve_ship = -1
	butin.team_cooldown = [0.0, 0.0]
	var hunter: Dictionary = scene.ships[4]
	hunter.role = "butin"
	butin.update(0.05)
	check(hunter.has("butin_cible"),
		"role butin converti en chasseur de coffre")
	var second: Dictionary = scene.ships[5]
	second.role = "butin"
	butin.update(0.05)
	check(not second.has("butin_cible")
		and String(second.role) == "attaquant",
		"un seul chasseur par equipe")
	hunter.erase("butin_cible")
	for chest in butin.chests:
		if int(chest.reserve_ship) == int(hunter.id):
			chest.reserve_ship = -1

	# Livraison coffre : or et renommee une seule fois, source unique.
	var chest: Dictionary = butin.chests[0]
	var value: int = int(chest.value)
	butin.deliver(chest, 0, "joueur")
	check(renommee.gold[0] == value,
		"or livre compte une fois : %d" % renommee.gold[0])
	check(renommee.renown[0] == 25 + value / 20,
		"renommee coffre 25 + valeur/20 : %d" % renommee.renown[0])
	check(int(butin.or_equipe[0]) == renommee.gold[0]
		and int(butin.renommee[0]) == renommee.renown[0],
		"miroir butin aligne sur renommee")
	butin.deliver(chest, 0, "joueur")
	check(renommee.gold[0] == value, "pas de double livraison")
	check(not renommee.chests["coffre_%d" % int(chest.id)].active,
		"coffre livre retire de la croix")

	# Secret mer vivante : meme voie, or et renommee d'equipe.
	var secret: Dictionary = mer.secrets[0]
	var svalue: int = int(secret.value)
	mer.carried = {"kind": secret.kind, "label": secret.label,
		"value": svalue, "secret": secret}
	mer._deliver()
	check(renommee.gold[0] == value + svalue,
		"secret livre ajoute son or a l'equipe")
	check(renommee.renown[0] == 25 + value / 20 + 10 + svalue / 20,
		"renommee secret 10 + valeur/20")
	check(mer.gold_secrets == svalue,
		"sous-total secrets conserve, pas un second compteur")

	# Mains pleines : pas de secret pendant un coffre porte.
	var secret2: Dictionary = mer.secrets[1]
	scene.fps.mode = "world"
	scene.fps.world_pos = (secret2.node as Node3D).position \
		+ Vector3(1.0, 0, 0)
	butin.player_chest_id = int(butin.chests[1].id)
	check(mer.prompt_text() == "" and not mer.try_pickup(),
		"secret refuse mains pleines de coffre")
	butin.player_chest_id = -1
	check(mer.try_pickup(), "secret pris mains libres")
	mer.carried = {}
	secret2.state = "cache"
	(secret2.node as Node3D).visible = true

	# Minuteur 8 minutes en simulation : fin aux points, pas de
	# persistance ecrite en mode bot.
	scene.logic.score = [1, 1]
	scene.match_time = 479.0
	scene._process(0.5)
	check(scene.game_state == "playing", "manche vivante a 479,5 s")
	scene._process(1.0)
	check(scene.game_state == "ended" and renommee.finished
		and renommee.ended_by == "temps",
		"fin au temps a 480 s en simulation")
	check(renommee.result_winner == 0,
		"vainqueur aux points : or violet decide a captures egales")

	# Restart : totaux a zero, registre repeuple de vrais coffres.
	scene._restart()
	check(renommee.gold == [0, 0] and renommee.renown == [0, 0]
		and not renommee.finished, "restart totaux a zero")
	check(renommee.chests.size() == butin.chests.size()
		and butin.active_count() == 5,
		"restart registre et coffres repeuples")
	check(mer.gold_secrets == 0 and mer.carried.is_empty(),
		"restart secrets remis")

	print("INTEGRATION %s checks=%d failures=%d" % [
		"OK" if failures == 0 else "ECHECS", checks, failures])
	quit(1 if failures > 0 else 0)
