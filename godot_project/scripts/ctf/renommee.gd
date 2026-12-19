extends RefCounted
## Renommée, butin et fin de manche (update « Butin et renommée »).
##
## Module séparé, logique pure testée headless
## (tests/renommee_tests.gd). Il ne connaît ni le monde ni le HUD :
## main.gd le branche par des hooks minimaux, documentés ici.
##
## Hooks pour le bloc butin (coffres physiques, creusage, portage) :
##   main.butin_clear_chests()            retire les rumeurs par défaut
##   main.butin_register_chest(id, pos, valeur, marque)
##   main.butin_deliver_chest(team, id)   livraison au fort : or,
##                                        renommée, bannière courte
##   main.butin_add_gold(team, montant, renommee)
## Sans bloc butin, main sème trois coffres de rumeur sur les îles
## centrales : la croix de la carte guide déjà, la livraison réelle
## arrivera avec les coffres physiques.
##
## Règles décidées en lead :
##   manche de 8 minutes, puis vainqueur aux points combinés,
##   points = captures x 150 + or livré. Une capture vaut donc un
##   gros coffre et demi : le drapeau reste le cœur, le butin
##   départage et peut renverser une manche serrée.
##   renommée : capture +60, coffre livré +25 (+1 par 20 pièces).
##   titres : Mousse 0, Flibustier 40, Capitaine 100, Légende 200.
##   Deux captures font un Capitaine, la Légende demande les trois
##   captures plus du butin, ou deux captures et une belle moisson.

const MATCH_SECONDS := 480.0  # 8 minutes par défaut
const FINAL_MINUTE := 60.0    # minuteur visible à partir d'ici
const CAPTURE_POINTS := 150
const RENOWN_CAPTURE := 60
const RENOWN_CHEST := 25
const TITLES := [
	[0, "Mousse"],
	[40, "Flibustier"],
	[100, "Capitaine"],
	[200, "Légende"],
]
const SAVE_PATH := "user://pirates_renommee.cfg"
const TIE := 2  # result_winner : -1 en cours, 0/1 équipe, 2 égalité

var gold := [0, 0]
var renown := [0, 0]
var chests := {}  # id > {pos:Vector2, value:int, active:bool, marked:bool}
var clock := 0.0  # secondes de manche écoulées, synchronisé par main
var warned_final_minute := false
var finished := false
var result_winner := -1
var ended_by := ""  # "" en cours, "captures", "temps"
# Persistance locale : meilleur titre jamais gagné et or total livré
# par l'équipe du joueur, toutes manches confondues.
var save_path := SAVE_PATH
var best_title_rank := 0
var lifetime_gold := 0
var persisted := false  # commit une seule fois par manche


func reset_match() -> void:
	gold = [0, 0]
	renown = [0, 0]
	clock = 0.0
	warned_final_minute = false
	finished = false
	result_winner = -1
	ended_by = ""
	persisted = false
	for id in chests:
		chests[id].active = true


# --- Coffres : registre lu par la carte en main ---

func register_chest(id: String, pos: Vector2, value := 100,
		marked := false, active := true) -> void:
	chests[id] = {"pos": pos, "value": maxi(0, value),
		"active": active, "marked": marked}


func clear_chests() -> void:
	chests.clear()


func set_chest_state(id: String, active: bool, marked := false) -> void:
	if chests.has(id):
		chests[id].active = active
		chests[id].marked = marked


# Coffre visé par la croix de la carte : le marqué actif le plus
# proche d'abord, sinon l'actif le plus proche. {} si aucun.
func chest_target(from_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INF
	for marked_pass in [true, false]:
		for id in chests:
			var c: Dictionary = chests[id]
			if not c.active or bool(c.marked) != marked_pass:
				continue
			var d := from_pos.distance_to(c.pos)
			if d < best_dist:
				best_dist = d
				best = {"id": id, "pos": c.pos, "value": c.value,
					"marked": c.marked, "dist": d}
		if not best.is_empty():
			return best
	return best


# Trois rumeurs par défaut sur les îles centrales, seulement si le
# registre est vide. Le bloc butin les remplace par clear + register.
func seed_rumors(islands: Array) -> void:
	if not chests.is_empty() or islands.size() < 7:
		return
	register_chest("rumeur_centre", islands[6].pos, 120)
	register_chest("rumeur_nord", islands[0].pos, 80)
	register_chest("rumeur_sud", islands[1].pos, 80)


# --- Or et renommée ---

func add_gold(team: int, amount: int, renown_gain := 0) -> Dictionary:
	gold[team] = maxi(0, gold[team] + amount)
	renown[team] = maxi(0, renown[team] + renown_gain)
	return {"gold": gold[team], "renown": renown[team]}


func on_capture(team: int) -> int:
	renown[team] += RENOWN_CAPTURE
	return renown[team]


# Livraison d'un coffre au fort. Retourne {} si coffre inconnu ou
# déjà livré, sinon le détail pour la bannière.
func deliver_chest(team: int, id: String) -> Dictionary:
	if not chests.has(id) or not chests[id].active:
		return {}
	chests[id].active = false
	chests[id].marked = false
	var value := int(chests[id].value)
	var gain := RENOWN_CHEST + value / 20
	add_gold(team, value, gain)
	return {"id": id, "value": value, "renown_gain": gain,
		"gold": gold[team], "renown": renown[team],
		"title": title_for(renown[team])}


func points(team: int, captures: Array) -> int:
	return int(captures[team]) * CAPTURE_POINTS + gold[team]


# --- Titres ---

static func title_rank_for(renown_value: int) -> int:
	var rank := 0
	for i in TITLES.size():
		if renown_value >= int(TITLES[i][0]):
			rank = i
	return rank


static func title_for(renown_value: int) -> String:
	return String(TITLES[title_rank_for(renown_value)][1])


# Prochain titre et renommée manquante, {} si déjà Légende.
static func next_title(renown_value: int) -> Dictionary:
	var rank := title_rank_for(renown_value)
	if rank >= TITLES.size() - 1:
		return {}
	return {"title": String(TITLES[rank + 1][1]),
		"missing": int(TITLES[rank + 1][0]) - renown_value}


# --- Temps de manche ---

func time_left() -> float:
	return maxf(0.0, MATCH_SECONDS - clock)


func in_final_minute() -> bool:
	return time_left() <= FINAL_MINUTE


static func format_clock(seconds: float) -> String:
	var s := int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [s / 60, s % 60]


# Décision aux points combinés : 0, 1, ou TIE si égalité exacte.
func decide(captures: Array) -> int:
	var p0 := points(0, captures)
	var p1 := points(1, captures)
	if p0 == p1:
		return TIE
	return 0 if p0 > p1 else 1


# À appeler chaque frame de jeu avec le temps de manche. Retourne
# "derniere_minute" une fois, "temps" à expiration une fois, "" sinon.
func check_clock(match_seconds: float) -> String:
	clock = match_seconds
	if finished:
		return ""
	if clock >= MATCH_SECONDS:
		return "temps"
	if in_final_minute() and not warned_final_minute:
		warned_final_minute = true
		return "derniere_minute"
	return ""


func finish(winner: int, by: String) -> void:
	finished = true
	result_winner = winner
	ended_by = by


# --- Textes courts, partagés bannière, carte et fin ---

func context_line(captures: Array) -> String:
	return "Or %d : %d · Renommée %d : %d" % [
		gold[0], gold[1], renown[0], renown[1]]


func delivery_banner(team: int, detail: Dictionary) -> String:
	var who := "Ton équipage" if team == 0 else "Les rouges"
	return "%s livre un coffre : +%d or, renommée %d (%s)" % [
		who, int(detail.value), int(detail.renown), String(detail.title)]


# Lignes de l'écran de fin, sans le titre principal.
func end_lines(captures: Array) -> Array:
	var lines := []
	lines.append("Captures %d : %d · Or %d : %d · Renommée %d : %d" % [
		int(captures[0]), int(captures[1]), gold[0], gold[1],
		renown[0], renown[1]])
	lines.append("Points %d : %d (capture = %d, or = 1 par pièce)" % [
		points(0, captures), points(1, captures), CAPTURE_POINTS])
	return lines


# --- Persistance user:// ---

func load_persistence() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		best_title_rank = clampi(int(cfg.get_value(
			"renommee", "meilleur_titre", 0)), 0, TITLES.size() - 1)
		lifetime_gold = maxi(0, int(cfg.get_value(
			"renommee", "or_total", 0)))


func best_title() -> String:
	return String(TITLES[best_title_rank][1])


# Enregistre la manche du joueur : or total cumulé, meilleur titre.
# Idempotent par manche, reset_match réarme.
func commit_persistence(player_team := 0) -> Dictionary:
	if persisted:
		return {"best_title": best_title(), "lifetime_gold": lifetime_gold,
			"new_best": false}
	persisted = true
	lifetime_gold += gold[player_team]
	var rank := title_rank_for(renown[player_team])
	var new_best := rank > best_title_rank
	best_title_rank = maxi(best_title_rank, rank)
	var cfg := ConfigFile.new()
	cfg.set_value("renommee", "meilleur_titre", best_title_rank)
	cfg.set_value("renommee", "or_total", lifetime_gold)
	cfg.save(save_path)
	return {"best_title": best_title(), "lifetime_gold": lifetime_gold,
		"new_best": new_best}
