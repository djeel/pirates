extends SceneTree
## Tests logique renommée, butin, titres, fin au temps, persistance.
## Lancer : godot --headless --path godot_project -s tests/renommee_tests.gd

var checks := 0
var failures := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("ECHEC " + msg)


func _init() -> void:
	var Renommee = load("res://scripts/ctf/renommee.gd")
	var r = Renommee.new()

	# Titres aux seuils exacts.
	check(Renommee.title_for(0) == "Mousse", "0 renommée, Mousse")
	check(Renommee.title_for(39) == "Mousse", "39, encore Mousse")
	check(Renommee.title_for(40) == "Flibustier", "40, Flibustier")
	check(Renommee.title_for(99) == "Flibustier", "99, Flibustier")
	check(Renommee.title_for(100) == "Capitaine", "100, Capitaine")
	check(Renommee.title_for(199) == "Capitaine", "199, Capitaine")
	check(Renommee.title_for(200) == "Légende", "200, Légende")
	check(Renommee.title_for(999) == "Légende", "au-delà, Légende")
	check(Renommee.next_title(85).missing == 15, "manque 15 pour Capitaine")
	check(Renommee.next_title(200).is_empty(), "Légende, rien après")

	# Renommée de capture : 1 capture Flibustier, 2 Capitaine.
	r.on_capture(0)
	check(r.renown[0] == 60 and Renommee.title_for(r.renown[0]) == "Flibustier",
		"une capture fait Flibustier")
	r.on_capture(0)
	check(Renommee.title_for(r.renown[0]) == "Capitaine",
		"deux captures font Capitaine")

	# Coffres : marqué prioritaire même plus loin, sinon plus proche.
	r.register_chest("proche", Vector2(10, 0), 80)
	r.register_chest("loin_marque", Vector2(200, 0), 150, true)
	r.register_chest("moyen", Vector2(60, 0), 100)
	var target: Dictionary = r.chest_target(Vector2.ZERO)
	check(target.id == "loin_marque" and target.marked,
		"le coffre marqué prime sur le plus proche")
	r.set_chest_state("loin_marque", true, false)
	target = r.chest_target(Vector2.ZERO)
	check(target.id == "proche" and int(target.dist) == 10,
		"sans marque, le plus proche")
	r.set_chest_state("proche", false)
	check(r.chest_target(Vector2.ZERO).id == "moyen",
		"coffre inactif ignoré")

	# Livraison : or, renommée 25 + valeur/20, une seule fois.
	var detail: Dictionary = r.deliver_chest(0, "moyen")
	check(detail.value == 100 and detail.renown_gain == 30,
		"livraison 100 or, +30 renommée")
	check(r.gold[0] == 100 and r.renown[0] == 150, "totaux après livraison")
	check(r.deliver_chest(0, "moyen").is_empty(), "pas de double livraison")
	check(r.deliver_chest(0, "inconnu").is_empty(), "coffre inconnu refusé")
	check(r.delivery_banner(0, detail).contains("+100 or"),
		"bannière de livraison courte et claire")

	# Points combinés : capture 150 + or. Le butin départage.
	check(r.points(0, [2, 2]) == 400, "2 captures et 100 or, 400 points")
	check(r.decide([2, 2]) == 0, "à captures égales, l'or décide")
	r.add_gold(1, 300)
	check(r.decide([2, 1]) == 1, "gros butin renverse une capture d'écart")
	r.add_gold(0, 50)
	check(r.decide([2, 1]) == Renommee.TIE, "égalité exacte dite égalité")
	check(r.end_lines([2, 1])[1].contains("capture = 150"),
		"pondération affichée en fin de manche")

	# Horloge : 8 minutes, dernière minute une fois, expiration une fois.
	var r2 = Renommee.new()
	check(Renommee.MATCH_SECONDS == 480.0, "manche de 8 minutes")
	check(r2.check_clock(60.0) == "", "rien à signaler à 1 minute")
	check(r2.check_clock(419.0) == "", "rien avant la dernière minute")
	check(r2.check_clock(420.0) == "derniere_minute", "alerte dernière minute")
	check(r2.check_clock(430.0) == "", "alerte une seule fois")
	check(r2.in_final_minute(), "minuteur visible en fin de partie")
	check(Renommee.format_clock(r2.time_left()) == "0:50", "reste 0:50")
	check(r2.check_clock(480.0) == "temps", "expiration à 8 minutes")
	r2.finish(r2.decide([1, 0]), "temps")
	check(r2.finished and r2.result_winner == 0 and r2.ended_by == "temps",
		"fin au temps, vainqueur aux points")
	check(r2.check_clock(500.0) == "", "plus rien après la fin")

	# Rumeurs par défaut, remplacées par le bloc butin.
	var islands := []
	for i in 9:
		islands.append({"pos": Vector2(i * 40 - 160, i * 10 - 40), "r": 20.0})
	var r3 = Renommee.new()
	r3.seed_rumors(islands)
	check(r3.chests.size() == 3, "trois rumeurs semées")
	r3.seed_rumors(islands)
	check(r3.chests.size() == 3, "pas de double semis")
	r3.clear_chests()
	r3.register_chest("vrai_coffre", Vector2(5, 5), 90, true)
	r3.seed_rumors(islands)
	check(r3.chests.size() == 1, "le bloc butin garde la main")

	# Reset de manche : totaux à zéro, coffres réactivés.
	r.reset_match()
	check(r.gold == [0, 0] and r.renown == [0, 0] and not r.finished,
		"reset propre")
	check(r.chest_target(Vector2.ZERO).id == "proche",
		"coffres réactivés au reset")

	# Persistance user:// : meilleur titre et or total, idempotente.
	var path := "user://pirates_renommee_test.cfg"
	var r4 = Renommee.new()
	r4.save_path = path
	r4.load_persistence()
	var gold_before: int = r4.lifetime_gold
	r4.add_gold(0, 130, 110)
	var commit: Dictionary = r4.commit_persistence(0)
	check(commit.lifetime_gold == gold_before + 130, "or total cumulé")
	check(commit.best_title == "Capitaine" or commit.best_title == "Légende",
		"meilleur titre au moins Capitaine")
	var again: Dictionary = r4.commit_persistence(0)
	check(again.lifetime_gold == commit.lifetime_gold,
		"commit idempotent par manche")
	var r5 = Renommee.new()
	r5.save_path = path
	r5.load_persistence()
	check(r5.lifetime_gold == commit.lifetime_gold
		and r5.best_title() == commit.best_title,
		"relecture persistance fidèle")

	if failures > 0:
		print("RENOMMEE ECHECS=", failures, " checks=", checks)
		quit(1)
		return
	print("RENOMMEE OK checks=", checks)
	quit(0)
