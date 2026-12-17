class_name CtfLogic
extends RefCounted
## Pure capture-the-flag rules, unit tested headless.

const WIN_SCORE := 3
var score := [0, 0]
var winner := -1
# flags[home] = {carrier:int(-1 none), pos:Vector2, dropped:bool}
var flags: Array = []
var bases: Array = []

func _init(base_positions: Array) -> void:
	bases = base_positions
	for i in 2:
		flags.append({"carrier": -1, "pos": bases[i], "dropped": false})

func touch_flag(ship_id: int, team: int) -> String:
	for home in 2:
		var f: Dictionary = flags[home]
		if f.carrier != -1:
			continue
		if home != team:
			f.carrier = ship_id
			f.dropped = false
			return "pickup"
		if f.dropped:
			f.pos = bases[home]
			f.dropped = false
			return "return"
	return ""

func drop_flag(ship_id: int, pos: Vector2) -> bool:
	for home in 2:
		var f: Dictionary = flags[home]
		if f.carrier == ship_id:
			f.carrier = -1
			f.dropped = true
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
	enemy.pos = bases[1 - team]
	score[team] += 1
	if score[team] >= WIN_SCORE:
		winner = team
	return true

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
	# phase, elevation deg, top, horizon, soleil, energie soleil,
	# ambient, fog, nuage eclaire, nuage ombre, etoiles, saturation
	[0.00, 10.0, Color(0.16, 0.30, 0.52), Color(0.99, 0.66, 0.42),
		Color(1.0, 0.72, 0.46), 0.94, 0.54, Color(0.86, 0.68, 0.55),
		Color(1.0, 0.82, 0.68), Color(0.40, 0.44, 0.58), 0.0, 1.14],
	[0.18, 32.0, Color(0.12, 0.36, 0.62), Color(0.70, 0.80, 0.78),
		Color(1.0, 0.88, 0.70), 1.04, 0.64, Color(0.60, 0.70, 0.72),
		Color(1.0, 0.96, 0.90), Color(0.50, 0.56, 0.68), 0.0, 1.10],
	[0.42, 57.0, Color(0.10, 0.38, 0.68), Color(0.52, 0.74, 0.86),
		Color(1.0, 0.96, 0.86), 1.10, 0.70, Color(0.52, 0.68, 0.78),
		Color(1.02, 1.0, 0.98), Color(0.56, 0.62, 0.74), 0.0, 1.08],
	[0.66, 38.0, Color(0.11, 0.34, 0.60), Color(0.82, 0.74, 0.58),
		Color(1.0, 0.90, 0.72), 1.05, 0.66, Color(0.74, 0.74, 0.68),
		Color(1.0, 0.94, 0.84), Color(0.48, 0.54, 0.66), 0.0, 1.11],
	[0.85, 14.0, Color(0.14, 0.28, 0.54), Color(1.0, 0.62, 0.36),
		Color(1.0, 0.68, 0.40), 0.96, 0.56, Color(0.88, 0.64, 0.50),
		Color(1.0, 0.78, 0.60), Color(0.38, 0.40, 0.56), 0.08, 1.16],
	[0.94, 8.0, Color(0.10, 0.20, 0.44), Color(0.78, 0.48, 0.46),
		Color(0.98, 0.58, 0.42), 0.80, 0.50, Color(0.62, 0.50, 0.52),
		Color(0.88, 0.66, 0.62), Color(0.30, 0.34, 0.50), 0.85, 1.12],
]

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
	}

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
