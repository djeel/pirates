class_name CtfLogic
extends RefCounted
## Pure capture-the-flag rules, unit tested headless.

const WIN_SCORE := 3
# Rayon de prise/retour du drapeau. Le fort est une ile de rayon 30
# et la collision garde les navires a 35 du centre : un rayon de 17
# rendait la prise impossible (decouvert en simulation passe 8).
const FLAG_TOUCH_RADIUS := 40.0
const SCORE_RADIUS := 52.0
const BOT_RELOAD_FACTOR := 1.55
var score := [0, 0]
var winner := -1
# flags[home] = {carrier:int(-1 none), pos:Vector2, dropped:bool}
var flags: Array = []
var bases: Array = []

func _init(base_positions: Array) -> void:
	bases = base_positions
	for i in 2:
		flags.append({"carrier": -1, "pos": bases[i], "dropped": false, "dropped_t": 0.0})

# home : equipe proprietaire du drapeau touche. Explicite depuis la
# passe 8 : sans lui, un defenseur pres de son fort prenait le
# drapeau ennemi a distance (bug revele par la simulation).
func touch_flag(ship_id: int, team: int, home: int) -> String:
	var f: Dictionary = flags[home]
	if f.carrier != -1:
		return ""
	if home != team:
		f.carrier = ship_id
		f.dropped = false
		f.dropped_t = 0.0
		return "pickup"
	if f.dropped:
		f.pos = bases[home]
		f.dropped = false
		f.dropped_t = 0.0
		return "return"
	return ""

func drop_flag(ship_id: int, pos: Vector2) -> bool:
	for home in 2:
		var f: Dictionary = flags[home]
		if f.carrier == ship_id:
			f.carrier = -1
			f.dropped = true
			f.dropped_t = 0.0
			f.pos = pos
			return true
	return false

func try_score(ship_id: int, team: int) -> bool:
	var enemy: Dictionary = flags[1 - team]
	if enemy.carrier != ship_id:
		return false
	var own: Dictionary = flags[team]
	if own.carrier != -1 or own.dropped:
		return false
	enemy.carrier = -1
	enemy.dropped = false
	enemy.dropped_t = 0.0
	enemy.pos = bases[1 - team]
	score[team] += 1
	if score[team] >= WIN_SCORE:
		winner = team
	return true

# Avance les minuteurs de drapeau tombe. Rend les equipes dont le
# drapeau vient de rentrer tout seul a la base.
func tick_flags(dt: float) -> Array:
	var returned: Array = []
	for home in 2:
		var f: Dictionary = flags[home]
		if bool(f.dropped) and int(f.carrier) == -1:
			f.dropped_t = float(f.get("dropped_t", 0.0)) + dt
			if float(f.dropped_t) >= FLAG_RETURN_TIME:
				f.pos = bases[home]
				f.dropped = false
				f.dropped_t = 0.0
				returned.append(home)
	return returned

func is_carrier(ship_id: int) -> bool:
	return int(flags[0].carrier) == ship_id or int(flags[1].carrier) == ship_id

static func angle_diff(a: float, b: float) -> float:
	var d := fmod(a - b, TAU)
	if d > PI: d -= TAU
	if d < -PI: d += TAU
	return d

# ---------------------------------------------------------------------------
# Passe 5 : cycle de lumiere lent, sans nuit noire. La phase va de 0 a 1
# sur un cycle complet (duree pilotee par main.gd). Les paliers ci-dessous
# sont interpoles en boucle : aube doree, matin, midi, apres-midi, heure
# doree, crepuscule doux (etoiles et lune, soleil encore a 8 degres),
# puis retour a l'aube. L'elevation ne descend jamais sous 8 degres et
# l'ambient reste lisible : la jouabilite ne casse a aucun moment.
# Fonction pure, testee dans tests/run_tests.gd.
# ---------------------------------------------------------------------------

const DAY_STOPS := [
	# Palette relevee dans la premiere version, puis rafraichie et
	# polie, jamais copiee telle quelle :
	# DayNightCycle.gd : DAY_TOP (0.35, 0.59, 1.0), DAY_BOTTOM
	# (0.0, 0.33, 0.97), DAY_SUN (1.0, 0.95, 0.85), DAY_AMBIENT
	# (0.6, 0.7, 0.9), DAY_CLOUDS blanc, SUNSET_TOP (0.4, 0.2, 0.5),
	# SUNSET_BOTTOM (0.8, 0.3, 0.1), SUNSET_SUN (1.0, 0.5, 0.2).
	# Main.tscn : fog (0.7, 0.8, 0.9), soleil 1.2, ambient 0.3.
	# Ancien water.gdshader, celui reellement affiche : shallow
	# (0.0, 0.9, 1.0), deep (0.02, 0.1, 0.4), foam (0.9, 0.95, 1.0),
	# alpha 0.85, roughness 0.05, specular 0.8. Les uniforms
	# shallow/deep poses par TerrainGenerator (0.22, 0.65, 0.85) et
	# (0.05, 0.25, 0.45) n'existaient pas dans ce shader : sans effet.
	# Terrain d'origine : sable (0.9, 0.85, 0.65), herbe
	# (0.15, 0.7, 0.1), roche (0.45, 0.47, 0.5).
	# Lecture du probleme actuel : horizon pale delave, reflet de ciel
	# laiteux a tout angle, eau profonde terne loin des rives, nuages
	# gris, vignette lourde et ACES sans compensation donnaient le
	# crepuscule constant signale par Jules, malgre un depart matin.
	# Valeurs eau en albedo : la lumiere les multiplie, le rendu
	# vise le turquoise clair d'origine sans cramer au rasant.
	# Ici : jour franc long (plus de 60 pour cent du cycle au-dessus
	# de 30 degres), horizon bleu sature proche de l'origine mais
	# propre, eau turquoise claire, crepuscule court et assume.
	# phase, elevation deg, top, horizon, soleil, energie soleil,
	# ambient, fog, nuage eclaire, nuage ombre, etoiles, saturation,
	# eau profonde, eau claire, exposition, contraste
	# Chaleur Caraibes (retour Jules 2026-12-19 : shaders froids,
	# eclairage pas au bon endroit) : soleil dore meme a midi,
	# fog creme bleute jamais bleu pur, nuages creme et lavande
	# chaude, eau turquoise verdie, saturation relevee pour
	# compenser la desaturation ACES. Elevations et phases
	# inchangées : cycle 270 s conserve, lisible de bout en bout.
	[0.00, 18.0, Color(0.26, 0.48, 0.94), Color(1.00, 0.76, 0.54),
		Color(1.0, 0.78, 0.52), 1.12, 0.46, Color(0.92, 0.76, 0.62),
		Color(1.02, 0.88, 0.74), Color(0.54, 0.56, 0.74), 0.0, 1.14,
		Color(0.02, 0.20, 0.38), Color(0.04, 0.54, 0.62), 1.05, 1.05],
	[0.10, 42.0, Color(0.13, 0.43, 0.97), Color(0.42, 0.72, 0.98),
		Color(1.0, 0.88, 0.66), 1.30, 0.50, Color(0.62, 0.78, 0.92),
		Color(1.02, 0.97, 0.88), Color(0.64, 0.68, 0.86), 0.0, 1.12,
		Color(0.01, 0.23, 0.42), Color(0.02, 0.52, 0.62), 1.04, 1.04],
	[0.30, 68.0, Color(0.10, 0.40, 0.96), Color(0.40, 0.70, 0.97),
		Color(1.0, 0.91, 0.72), 1.38, 0.52, Color(0.60, 0.78, 0.91),
		Color(1.03, 0.98, 0.90), Color(0.63, 0.68, 0.86), 0.0, 1.11,
		Color(0.01, 0.26, 0.44), Color(0.02, 0.58, 0.60), 1.02, 1.04],
	[0.52, 48.0, Color(0.17, 0.46, 0.97), Color(0.44, 0.72, 0.96),
		Color(1.0, 0.89, 0.66), 1.30, 0.50, Color(0.64, 0.78, 0.90),
		Color(1.02, 0.96, 0.86), Color(0.62, 0.66, 0.84), 0.0, 1.12,
		Color(0.01, 0.24, 0.42), Color(0.03, 0.58, 0.62), 1.03, 1.04],
	[0.70, 30.0, Color(0.30, 0.50, 0.93), Color(0.94, 0.78, 0.60),
		Color(1.0, 0.80, 0.52), 1.18, 0.47, Color(0.86, 0.76, 0.70),
		Color(1.02, 0.90, 0.78), Color(0.56, 0.58, 0.76), 0.0, 1.14,
		Color(0.02, 0.21, 0.39), Color(0.04, 0.55, 0.62), 1.05, 1.05],
	[0.82, 16.0, Color(0.36, 0.36, 0.76), Color(1.00, 0.60, 0.36),
		Color(1.0, 0.58, 0.30), 1.05, 0.43, Color(0.90, 0.64, 0.52),
		Color(1.02, 0.76, 0.58), Color(0.48, 0.44, 0.66), 0.0, 1.16,
		Color(0.03, 0.16, 0.35), Color(0.06, 0.43, 0.56), 1.03, 1.06],
	[0.92, 9.0, Color(0.17, 0.27, 0.58), Color(0.80, 0.52, 0.48),
		Color(0.98, 0.60, 0.40), 0.92, 0.38, Color(0.64, 0.56, 0.64),
		Color(0.92, 0.70, 0.64), Color(0.38, 0.40, 0.58), 0.45, 1.10,
		Color(0.02, 0.12, 0.29), Color(0.06, 0.35, 0.49), 1.02, 1.05],
]

static func _ambient_mix(a: Array, b: Array, t: float) -> Color:
	var top: Color = (a[2] as Color).lerp(b[2], t)
	var horizon: Color = (a[3] as Color).lerp(b[3], t)
	var shallow: Color = (a[13] as Color).lerp(b[13], t)
	var sand := Color(0.98, 0.84, 0.58)
	return top * 0.36 + horizon * 0.18 + sand * 0.28 + shallow * 0.18

static func day_palette(phase: float) -> Dictionary:
	var p := fposmod(phase, 1.0)
	var a: Array = DAY_STOPS[DAY_STOPS.size() - 1]
	var b: Array = DAY_STOPS[0]
	var span := 1.0 - float(a[0])
	var t := (p - float(a[0])) / span if p >= float(a[0]) else (p + 1.0 - float(a[0])) / span
	for i in DAY_STOPS.size() - 1:
		var s0: Array = DAY_STOPS[i]
		var s1: Array = DAY_STOPS[i + 1]
		if p >= float(s0[0]) and p < float(s1[0]):
			a = s0
			b = s1
			t = (p - float(s0[0])) / (float(s1[0]) - float(s0[0]))
			break
	t = t * t * (3.0 - 2.0 * t)
	return {
		"elevation_deg": lerpf(float(a[1]), float(b[1]), t),
		"sky_top": (a[2] as Color).lerp(b[2], t),
		"sky_horizon": (a[3] as Color).lerp(b[3], t),
		"sun_color": (a[4] as Color).lerp(b[4], t),
		"sun_energy": lerpf(float(a[5]), float(b[5]), t),
		"ambient_energy": lerpf(float(a[6]), float(b[6]), t),
		"fog_color": (a[7] as Color).lerp(b[7], t),
		"cloud_lit": (a[8] as Color).lerp(b[8], t),
		"cloud_shadow": (a[9] as Color).lerp(b[9], t),
		"star_strength": lerpf(float(a[10]), float(b[10]), t),
		"saturation": lerpf(float(a[11]), float(b[11]), t),
		"water_deep": (a[12] as Color).lerp(b[12], t),
		"water_shallow": (a[13] as Color).lerp(b[13], t),
		"exposure": lerpf(float(a[14]), float(b[14]), t),
		"contrast": lerpf(float(a[15]), float(b[15]), t),
		# Ambient hemisphere approximee en une couleur : ciel du
		# moment + rebond sable chaud + rebond eau turquoise.
		# Avant, ambient bleu pur (0.6, 0.7, 0.9) : ombres froides
		# bleu nuit sur rochers et coques, le froid signale par Jules.
		"ambient_color": _ambient_mix(a, b, t),
		# Rebond sol pour la fill light de main.gd : sable et eau.
		"bounce_color": Color(0.98, 0.84, 0.58).lerp(
			(a[13] as Color).lerp(b[13], t), 0.35),
	}

# ---------------------------------------------------------------------------
# Vagues par contexte (retour Jules 2026-12-19 : trop fortes en
# permanence, meme sur une ile). Avant, 23 boucles spatialisees
# s'additionnaient partout, sans tenir compte des terres, de la
# hauteur ni des murs. Fonctions pures, testees et sondees dans
# tests/lumiere_vagues_tests.gd.
# ---------------------------------------------------------------------------

# Gain relatif en dB selon le contexte de l'auditeur.
# shore_dist signe : positif en mer (distance au rivage), negatif
# dans les terres (profondeur depuis le rivage). height : hauteur
# au dessus de l'eau. interior : 0 dehors, 1 dans l'enceinte d'un fort.
static func wave_context_db(shore_dist: float, height: float,
		interior: float) -> float:
	var inland := clampf(-shore_dist, 0.0, 60.0)
	# Les terres et la vegetation absorbent : -5,5 dB a 10 m du
	# rivage, -11 dB a 20 m, plancher -22 dB au coeur d'une ile.
	var gain := -minf(inland * 0.55, 22.0)
	# En hauteur (vigie, donjon, sommet) le ressac s'eloigne.
	gain -= clampf((height - 4.0) * 0.55, 0.0, 12.0)
	# Murs de fort : le ressac passe en fond feutre.
	gain -= 9.0 * clampf(interior, 0.0, 1.0)
	return gain

# Niveau effectif estime en un point, somme energetique des
# emetteurs avec l'attenuation inverse de Godot approximee :
# base a unit_size, -6 dB par doublement de distance, silence
# au dela de max_distance. emitters : [{pos, db, unit, maxd}].
static func wave_probe_db(emitters: Array, listener: Vector3) -> float:
	var power := 0.0
	for em in emitters:
		var dist: float = listener.distance_to(em.pos)
		if dist > float(em.maxd):
			continue
		var unit := maxf(float(em.unit), 0.1)
		var eff := float(em.db) \
			- 20.0 * log(maxf(dist, unit) / unit) / log(10.0)
		power += pow(10.0, eff / 10.0)
	if power <= 0.0:
		return -80.0
	return 10.0 * log(power) / log(10.0)

# ---------------------------------------------------------------------------
# Passe 6 : vent et allures. Convention du jeu : heading 0 = nord (-z),
# avant = (sin h, -cos h). wind_to = direction vers laquelle le vent
# souffle, meme convention d'angle. point_of_sail = angle entre l'avant
# et la source du vent : 0 face au vent, PI vent arriere.
# Fonctions pures, testees et mesurees dans tests/run_tests.gd.
# ---------------------------------------------------------------------------

static func point_of_sail(heading: float, wind_to: float) -> float:
	return absf(angle_diff(heading, wind_to + PI))

static func wind_factor(heading: float, wind_to: float) -> float:
	# Pas de zone morte frustrante : face au vent on avance encore a
	# 38 % de la vitesse de base. Grand largue le plus rapide, vent
	# arriere rapide mais un peu moins (voiles masquees), travers bon.
	var point := point_of_sail(heading, wind_to)
	var base := 0.38 + 0.62 * pow(sin(point * 0.5), 1.35)
	var reach_bonus := 0.16 * pow(sin(point), 2.0) * sin(point * 0.5)
	return minf(base + reach_bonus, 1.08)

static func sail_fullness(heading: float, wind_to: float) -> float:
	# 0 = voile qui faseye face au vent, 1 = voile pleine au portant.
	var point := point_of_sail(heading, wind_to)
	return clampf(sin(point * 0.5) * 1.25 - 0.08, 0.0, 1.0)

static func allure_name(heading: float, wind_to: float) -> String:
	var deg := rad_to_deg(point_of_sail(heading, wind_to))
	if deg < 35.0:
		return "face au vent"
	if deg < 65.0:
		return "près"
	if deg < 115.0:
		return "travers"
	if deg < 155.0:
		return "grand largue"
	return "vent arrière"

static func compass_name(angle: float) -> String:
	# Angle convention heading : 0 nord, PI/2 est, PI sud, -PI/2 ouest.
	var names := ["nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest"]
	var idx := int(round(fposmod(angle, TAU) / (TAU / 8.0))) % 8
	return names[idx]

# ---------------------------------------------------------------------------
# Passe 7 : combat. Constantes partagees main.gd / tests, fonctions
# pures. Bordées independantes par bord, degats localises selon la
# hauteur et la position longitudinale du boulet dans le repere du
# navire touche (long > 0 vers la proue, lat = ecart lateral).
# Reparation a la base d'origine (choix assume : boucle CTF, les bots
# peuvent l'utiliser, pas de mecanique d'abordage a moitie).
# ---------------------------------------------------------------------------

const BALL_SPEED := 52.0
const BALL_VY := 9.0
const BALL_GRAVITY := 22.0
const BALL_ORIGIN_X := 4.0
const BALL_ORIGIN_Y := 3.4
const CANNON_RANGE := 56.0
const RELOAD_TIME := 2.4
const DMG_HULL := 14.0
const DMG_RUDDER_HULL := 10.0
const DMG_SAIL_HULL := 6.0
const DMG_SAIL := 22.0
const RUDDER_TIME := 5.0
const RESPAWN_TIME := 4.0
# Respawn bot plus long : a 4 s, un defenseur coule revenait plein
# avant meme la fin de l'abordage, aucun kill ne creait de fenetre.
# Le joueur garde 4 s, les bots attendent 8 s.
const BOT_RESPAWN_TIME := 8.0
# Drapeau a la mer : retour automatique apres 35 s sans reprise,
# casse les blocages ou un drapeau tombe est garde indefiniment.
const FLAG_RETURN_TIME := 35.0
const REPAIR_RADIUS := 62.0
const REPAIR_HULL_RATE := 7.0
const REPAIR_SAIL_RATE := 10.0
const SAIL_ZONE_Y := 4.55

static func ball_splash_range() -> float:
	# Portee horizontale jusqu'a y = 0.2, origine comprise.
	var t := (BALL_VY + sqrt(BALL_VY * BALL_VY
		+ 2.0 * BALL_GRAVITY * (BALL_ORIGIN_Y - 0.2))) / BALL_GRAVITY
	return BALL_ORIGIN_X + BALL_SPEED * t

static func hit_zone(local_long: float, local_lat: float, height: float) -> String:
	if height >= SAIL_ZONE_Y:
		if height <= 15.5 and absf(local_long) <= 7.0 and absf(local_lat) <= 4.6:
			return "sails"
		return ""
	if absf(local_long) > 10.0 or absf(local_lat) > 4.4 or height < 0.0:
		return ""
	if local_long < -5.0:
		return "rudder"
	return "hull"

static func damage_for_zone(zone: String) -> Dictionary:
	match zone:
		"hull":
			return {"hull": DMG_HULL, "sail": 0.0}
		"rudder":
			return {"hull": DMG_RUDDER_HULL, "sail": 0.0}
		"sails":
			return {"hull": DMG_SAIL_HULL, "sail": DMG_SAIL}
	return {"hull": 0.0, "sail": 0.0}

static func sail_speed_factor(sail_hp: float) -> float:
	# Voiles en lambeaux : 55 % de la vitesse, jamais immobilise.
	return 0.55 + 0.45 * clampf(sail_hp, 0.0, 100.0) / 100.0

static func rudder_turn_factor(rudder_timer: float) -> float:
	return 0.4 if rudder_timer > 0.0 else 1.0

static func aim_spread_rad(skill: float) -> float:
	# Ecart-type d'azimut des bots selon leur adresse (0.7 a 1.1).
	var t := clampf((skill - 0.7) / 0.4, 0.0, 1.0)
	return lerpf(0.055, 0.018, t)

static func segment_blocked(a: Vector2, b: Vector2, islands: Array) -> bool:
	# Vrai si le segment a-b traverse le disque d'une ile (marge 0.92 :
	# les boulets passent au-dessus des plages basses, pas des sommets).
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.001:
		return false
	for isl in islands:
		var center: Vector2 = isl.pos
		var t := clampf((center - a).dot(ab) / len2, 0.0, 1.0)
		if center.distance_to(a + ab * t) < float(isl.r) * 0.92:
			return true
	return false


# ---------------------------------------------------------------------------
# Equipages a pied : evitement local, ligne de vue et precision.
# Fonctions pures partagees par le pont, les forts et les tests.
# obstacles : [{pos:Vector2, r:float}] ou segments [{a:Vector2, b:Vector2, r:float}]
# ---------------------------------------------------------------------------

static func segment_circle_distance(a: Vector2, b: Vector2, center: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.001:
		return a.distance_to(center)
	var t := clampf((center - a).dot(ab) / len2, 0.0, 1.0)
	return center.distance_to(a + ab * t)

static func segments_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var ab := b - a
	var cd := d - c
	var den := ab.x * cd.y - ab.y * cd.x
	if absf(den) < 0.0001:
		return false
	var ac := c - a
	var t := (ac.x * cd.y - ac.y * cd.x) / den
	var u := (ac.x * ab.y - ac.y * ab.x) / den
	return t > 0.02 and t < 0.98 and u > 0.0 and u < 1.0

static func line_blocked(a: Vector2, b: Vector2, obstacles: Array) -> bool:
	for o in obstacles:
		if o.has("a") and o.has("b"):
			var r := float(o.get("r", 0.5))
			if segment_circle_distance(o.a, o.b, a) <= r \
					or segment_circle_distance(o.a, o.b, b) <= r:
				continue
			if segments_cross(a, b, o.a, o.b):
				return true
			var d := minf(
				minf(segment_circle_distance(a, b, o.a),
					segment_circle_distance(a, b, o.b)),
				minf(segment_circle_distance(o.a, o.b, a),
					segment_circle_distance(o.a, o.b, b)))
			if d < r:
				return true
		elif o.has("pos"):
			var center: Vector2 = o.pos
			var rr := float(o.get("r", 0.5))
			# Un obstacle qui contient le tireur ou la cible est ignore :
			# un garde poste contre un batiment peut tirer vers l'exterieur.
			if a.distance_to(center) > rr and b.distance_to(center) > rr \
					and segment_circle_distance(a, b, center) < rr:
				return true
	return false

static func avoid_obstacles(pos: Vector2, desired: Vector2,
		obstacles: Array, agent_radius := 0.42) -> Vector2:
	if desired.length_squared() < 0.001:
		return Vector2.ZERO
	var dir := desired.normalized()
	var steer := dir
	for o in obstacles:
		var center: Vector2
		var rr: float
		if o.has("a") and o.has("b"):
			var ab: Vector2 = o.b - o.a
			var t := clampf((pos - o.a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			center = o.a + ab * t
			rr = float(o.get("r", 0.5))
		elif o.has("pos"):
			center = o.pos
			rr = float(o.get("r", 0.5))
		else:
			continue
		var away := pos - center
		var dist := away.length()
		var clear := rr + agent_radius
		if dist < clear + 1.15 and dist > 0.001:
			var ahead := dir.dot(-away.normalized())
			if ahead > -0.25:
				var strength := (clear + 1.15 - dist) / 1.15
				var tangent := Vector2(-away.y, away.x).normalized()
				if tangent.dot(dir) < 0.0:
					tangent = -tangent
				steer += away.normalized() * strength * 1.35 \
					+ tangent * strength * 0.9
	return steer.normalized() if steer.length_squared() > 0.001 else dir

static func crew_hit_chance(dist: float, target_speed: float,
		aggression: float, spread: float) -> float:
	var base := clampf(0.58 - dist * 0.009, 0.07, 0.52)
	base -= clampf(target_speed, 0.0, 10.0) * 0.012
	base *= clampf(aggression, 0.55, 1.45)
	base /= clampf(spread, 0.45, 2.2)
	return clampf(base, 0.03, 0.62)

static func crew_fire_interval(reaction: float, roll: float) -> float:
	return lerpf(3.4, 4.6, clampf(roll, 0.0, 1.0)) \
		/ clampf(reaction, 0.4, 1.8)


# ---------------------------------------------------------------------------
# Qualite adaptative : presets purs et resolution dynamique.
# La resolution baisse vite quand le jeu rame, remonte seulement
# apres deux fenetres confortables pour eviter les oscillations.
# ---------------------------------------------------------------------------

const QUALITY_PRESETS := {
	"basse": {"water_subdiv": 128, "particle_ratio": 0.45,
		"wake_interval": 0.20, "cloud_coverage": 0.30,
		"shadow_distance": 0.0, "shadow_blur": 1.0,
		"glow": 0.0, "vignette": 0.18, "fog_end": 720.0,
		"msaa": 0, "dyn_floor": 0.45, "detail_range": 260.0},
	"normale": {"water_subdiv": 192, "particle_ratio": 0.75,
		"wake_interval": 0.11, "cloud_coverage": 0.38,
		"shadow_distance": 380.0, "shadow_blur": 2.2,
		"glow": 0.28, "vignette": 0.32, "fog_end": 980.0,
		"msaa": 2, "dyn_floor": 0.55, "detail_range": 430.0},
	"haute": {"water_subdiv": 256, "particle_ratio": 1.0,
		"wake_interval": 0.07, "cloud_coverage": 0.44,
		"shadow_distance": 520.0, "shadow_blur": 3.0,
		"glow": 0.40, "vignette": 0.38, "fog_end": 1150.0,
		"msaa": 4, "dyn_floor": 0.70, "detail_range": 0.0},
}
const DYN_STEPS := [1.0, 0.85, 0.70, 0.55, 0.45]

static func quality_preset(name: String) -> Dictionary:
	return QUALITY_PRESETS.get(name, QUALITY_PRESETS["normale"])

static func dynamic_scale_next(current: float, fps: float,
		good_windows: int, floor_scale: float) -> Dictionary:
	var idx := DYN_STEPS.find(current)
	if idx < 0:
		idx = 0
		for i in DYN_STEPS.size():
			if current <= float(DYN_STEPS[i]) + 0.001:
				idx = i
	var floor_idx := DYN_STEPS.size() - 1
	for i in DYN_STEPS.size():
		if float(DYN_STEPS[i]) <= floor_scale + 0.001:
			floor_idx = i
			break
	var good := 0
	if fps < 28.0:
		idx = mini(idx + 2, floor_idx)
	elif fps < 45.0:
		idx = mini(idx + 1, floor_idx)
	elif fps > 58.0:
		good = good_windows + 1
		if good >= 2:
			idx = maxi(idx - 1, 0)
			good = 0
	return {"scale": float(DYN_STEPS[idx]), "good_windows": good}

# ---------------------------------------------------------------------------
# Passe 8 : bots coordonnes et difficulte.
# assign_roles est pure : elle recoit l'etat simplifie des navires et
# des drapeaux, rend un role par navire. Roles : porteur, escorte,
# intercepteur, retour, defenseur, attaquant, reparation.
# Coordination : un seul intercepteur principal sur le voleur, un seul
# retour sur le drapeau tombe, une escorte pres du porteur, les
# attaquants prennent des couloirs differents (gere dans main.gd).
# ---------------------------------------------------------------------------

# La difficulte ne s'applique qu'a l'equipe rouge, celle d'en face :
# avant equilibrage elle ralentissait aussi les allies du joueur,
# facile ne donnait aucun avantage net. Les allies restent en normal.
const DIFFICULTIES := {
	"facile": {"speed": 0.86, "spread": 1.7, "reaction": 0.6,
		"aggression": 0.75, "decision": 0.85, "flee_hp": 32.0},
	"normal": {"speed": 1.0, "spread": 1.0, "reaction": 1.0,
		"aggression": 1.0, "decision": 0.5, "flee_hp": 24.0},
	"difficile": {"speed": 1.08, "spread": 0.6, "reaction": 1.45,
		"aggression": 1.3, "decision": 0.32, "flee_hp": 18.0},
}

static func difficulty_params(name: String) -> Dictionary:
	return DIFFICULTIES.get(name, DIFFICULTIES["normal"])

# Parametres d'une equipe : les violets (joueur et allies) restent
# toujours en normal, les rouges portent la difficulte choisie.
static func difficulty_params_for_team(name: String, team: int) -> Dictionary:
	if team == 0:
		return DIFFICULTIES["normal"]
	return difficulty_params(name)

# ships_info : [{id, team, pos, hp, sail_hp, repairing, sinking}]
# flags_info : [{carrier, pos, dropped}] indexe par equipe proprietaire
# bases : [Vector2, Vector2]. flee_hp : seuil de reparation.
# loot_info (optionnel, hook butin) : [{pos:Vector2, value:float,
# taken:bool}]. Un butin de valeur >= 50 a moins de 170 m d'un bot
# libre, drapeaux a la maison et equipe au complet, detourne ce bot
# en role "butin" : objectif secondaire, jamais au prix du drapeau.
static func assign_roles(ships_info: Array, flags_info: Array,
		bases: Array, flee_hp: float, aggression: float = 1.0,
		flee_by_team: Array = [], aggression_by_team: Array = [],
		loot_info: Array = []) -> Dictionary:
	var roles := {}
	for team in 2:
		var team_flee: float = float(flee_by_team[team]) \
			if flee_by_team.size() > team else flee_hp
		var team_aggression: float = float(aggression_by_team[team]) \
			if aggression_by_team.size() > team else aggression
		var mates: Array = []
		for s in ships_info:
			if int(s.team) == team and float(s.get("sinking", 0.0)) == 0.0:
				mates.append(s)
		if mates.is_empty():
			continue
		var own_flag: Dictionary = flags_info[team]
		var enemy_flag: Dictionary = flags_info[1 - team]
		var free: Array = []
		for s in mates:
			var id := int(s.id)
			if int(enemy_flag.carrier) == id:
				roles[id] = "porteur"
			elif bool(s.get("human", false)):
				# Le joueur choisit son poste : il ne consomme ni le
				# role d'escorte, ni celui d'intercepteur ou de retour.
				roles[id] = "joueur"
			elif float(s.hp) < team_flee or (bool(s.get("repairing", false))
					and (float(s.hp) < 72.0 or float(s.sail_hp) < 68.0)):
				# Fuite et reparation, sauf porteur qui rentre deja.
				roles[id] = "reparation"
			else:
				free.append(s)
		if free.is_empty():
			continue
		# Tri par distance a un point, pour designer les plus proches.
		var by_dist := func(point: Vector2) -> Array:
			var sorted := free.duplicate()
			sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return (a.pos as Vector2).distance_to(point) \
					< (b.pos as Vector2).distance_to(point))
			return sorted
		var taken := {}
		var claim := func(s: Dictionary, role: String) -> void:
			roles[int(s.id)] = role
			taken[int(s.id)] = true
		# Drapeau propre vole : le plus proche du voleur intercepte,
		# un deuxieme seulement si l'equipe est au complet.
		if int(own_flag.carrier) != -1:
			var thief_pos: Vector2 = own_flag.pos
			for s in ships_info:
				if int(s.id) == int(own_flag.carrier):
					thief_pos = s.pos
			var sorted: Array = by_dist.call(thief_pos)
			claim.call(sorted[0], "intercepteur")
		# Drapeau propre tombe : le plus proche le rend.
		elif bool(own_flag.dropped):
			var sorted: Array = by_dist.call(own_flag.pos)
			for s in sorted:
				if not taken.has(int(s.id)):
					claim.call(s, "retour")
					break
		# Double prise : les deux drapeaux sont portes, personne ne
		# peut marquer. L'escorte devient second intercepteur, sinon
		# les deux porteurs attendent a leur base indefiniment
		# (mesure sim : 5167 s d'attente de porteur sur 6 manches).
		var standoff: bool = int(own_flag.carrier) != -1 \
			and int(enemy_flag.carrier) != -1
		if standoff:
			var thief_pos2: Vector2 = own_flag.pos
			for s in ships_info:
				if int(s.id) == int(own_flag.carrier):
					thief_pos2 = s.pos
			var sorted2: Array = by_dist.call(thief_pos2)
			for s in sorted2:
				if not taken.has(int(s.id)):
					claim.call(s, "intercepteur")
					break
		# Porteur allie : le plus proche libre escorte.
		elif int(enemy_flag.carrier) != -1:
			var carrier_pos: Vector2 = enemy_flag.pos
			for s in ships_info:
				if int(s.id) == int(enemy_flag.carrier):
					carrier_pos = s.pos
			var sorted: Array = by_dist.call(carrier_pos)
			for s in sorted:
				if not taken.has(int(s.id)):
					claim.call(s, "escorte")
					break
		# Reste : un defenseur pres de la base si personne ne defend
		# deja le drapeau, les autres attaquent.
		var rest: Array = []
		for s in free:
			if not taken.has(int(s.id)):
				rest.append(s)
		# Voleur en approche finale et aucun porteur allie a escorter :
		# le dernier libre renforce l'interception au lieu d'attaquer.
		if int(own_flag.carrier) != -1 and int(enemy_flag.carrier) == -1 \
				and rest.size() >= 2:
			var thief_home_dist := 1.0e9
			for s in ships_info:
				if int(s.id) == int(own_flag.carrier):
					thief_home_dist = (s.pos as Vector2).distance_to(bases[1 - team])
			if thief_home_dist < 155.0:
				var nearest_rest: Dictionary = rest[0]
				var nearest_d := 1.0e9
				for s in rest:
					var dd: float = (s.pos as Vector2).distance_to(bases[team])
					if dd < nearest_d:
						nearest_d = dd
						nearest_rest = s
				roles[int(nearest_rest.id)] = "intercepteur"
				rest.erase(nearest_rest)
		# Raid coordonne, equipe au complet et drapeaux a la maison :
		# un bot en abordage epingle le defenseur ennemi pres de son
		# fort pendant que l'attaquant court le drapeau. Un butin
		# proche et valable passe avant l'abordage, mais seulement
		# dans les memes conditions calmes.
		var flags_home: bool = int(own_flag.carrier) == -1 \
			and not bool(own_flag.dropped) \
			and int(enemy_flag.carrier) == -1 \
			and not bool(enemy_flag.dropped)
		if flags_home and rest.size() >= 3:
			var loot_claimed := false
			for loot in loot_info:
				if loot_claimed or bool(loot.get("taken", false)) \
						or float(loot.get("value", 0.0)) < 50.0:
					continue
				var loot_pos: Vector2 = loot.pos
				var best_loot_ship: Dictionary = {}
				var best_loot_d := 170.0
				for s in rest:
					var dd: float = (s.pos as Vector2).distance_to(loot_pos)
					if dd < best_loot_d:
						best_loot_d = dd
						best_loot_ship = s
				if not best_loot_ship.is_empty():
					roles[int(best_loot_ship.id)] = "butin"
					rest.erase(best_loot_ship)
					loot_claimed = true
			if not loot_claimed:
				var defender: Dictionary = {}
				var defender_d := 125.0
				for s in ships_info:
					if int(s.team) == team or float(s.get("sinking", 0.0)) > 0.0:
						continue
					var dd2: float = (s.pos as Vector2).distance_to(bases[1 - team])
					if dd2 < defender_d:
						defender_d = dd2
						defender = s
				if not defender.is_empty():
					var best_raid: Dictionary = rest[0]
					var best_raid_d := 1.0e9
					for s in rest:
						var dd3: float = (s.pos as Vector2).distance_to(defender.pos)
						if dd3 < best_raid_d:
							best_raid_d = dd3
							best_raid = s
					roles[int(best_raid.id)] = "abordage"
					rest.erase(best_raid)
		if not rest.is_empty():
			var has_defender := false
			for s in free:
				if roles.get(int(s.id), "") in ["intercepteur", "retour"]:
					has_defender = true
			# Le defenseur est le plus proche de la base, sauf si un
			# attaquant est deja loin devant (il continue son raid).
			var sorted := rest.duplicate()
			sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return (a.pos as Vector2).distance_to(bases[team]) \
					< (b.pos as Vector2).distance_to(bases[team]))
			# Agressivite : difficile ne laisse personne en defense,
			# facile en laisse deux si l'equipe est au complet.
			var defenders_wanted := 1
			if team_aggression >= 1.3:
				defenders_wanted = 0
			elif team_aggression < 0.85 and rest.size() >= 3:
				defenders_wanted = 2
			var defenders := 0
			for i in sorted.size():
				var s: Dictionary = sorted[i]
				var far_forward: bool = (s.pos as Vector2).distance_to(bases[1 - team]) < 150.0
				if not has_defender and rest.size() >= 2 and not far_forward \
						and defenders < defenders_wanted:
					roles[int(s.id)] = "defenseur"
					defenders += 1
				else:
					roles[int(s.id)] = "attaquant"
	return roles
