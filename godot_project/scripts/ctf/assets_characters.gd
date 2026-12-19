class_name AssetsCharacters
extends RefCounted
## Fabrique de personnages pirates coniques, low-poly a facettes.
##
## Silhouette : grand cone tronque pour le manteau (couleur d'equipe),
## tete sphere a facettes, chapeau selon variante, bras et jambes en
## segments pivotes. Lisible de loin, de dos comme de face : le cone
## d'equipe et le chapeau portent l'identite, les details (boutons
## dores, ceinture, foulard, bottes) ne servent qu'a courte distance.
##
## Orientation de reference, identique aux autres fabriques :
## - avant = -Z (nez, pointe des bottes, regard), haut = +Y,
##   droite du personnage = +X
## - origine = pivot au sol, entre les bottes ; hauteur environ
##   1,85 m selon variante (1,75 matelot, 1,88 capitaine, le
##   chapeau conique du barbu monte a environ 2,1 m)
## - aucun noeud ne depasse sous y = 0 en pose idle
##
## Variantes (make_pirate(team_color, variant)) :
## - 0 capitaine : tricorne noir a liseret dore, cache-oeil, boucle
##   d'oreille doree, manteau standard
## - 1 matelot : bandana couleur d'equipe noue sur le cote, manteau
##   plus fin, peau plus foncee
## - 2 barbu : grand chapeau conique couleur d'equipe foncee a
##   pompon dore, barbe, manteau et epaules plus larges
## La couleur d'equipe teinte manteau, manches, bandana ou chapeau
## conique, foulard et revers de bottes : passer TEAM_COLORS[team]
## de main.gd, ou toute autre couleur.
##
## Noeuds nommes (enfants du noeud retourne, sauf mention) :
## - "body" : pivot au sol, porte tout le personnage ; c'est lui
##   qu'animate fait bobber, pencher, nager et tomber. Le noeud
##   racine retourne n'est jamais touche par animate : position et
##   cap restent a l'appelant.
## - "head" (enfant de body) : pivot au cou, chapeau inclus
## - "arm_l" / "arm_r" : pivots d'epaule, geometrie vers -Y au repos
## - "forearm_l" / "forearm_r" : pivots de coude, enfants des bras
## - "hand_l" / "hand_r" : ancres vides au centre des mains,
##   enfants des avant-bras (attacher arme, drapeau, seau...)
## - "leg_l" / "leg_r" : pivots de hanche, botte incluse
##
## Animation procedurale, sans dependance :
##   var p := AssetsCharacters.make_pirate(couleur, 1)
##   add_child(p)
##   # chaque frame :
##   AssetsCharacters.animate(p, "walk", temps_ecoule, vitesse)
## animate pose des rotations absolues, deterministes en t : aucun
## etat interne, on peut appeler avec n'importe quel t, dans
## n'importe quel ordre. Etats : "idle", "walk", "swim", "aim",
## "shoot", "dead", "carry". t est en secondes ; pour "shoot" et
## "dead", t compte depuis le debut de l'evenement (recul qui
## s'amortit, chute sur environ 0,55 s puis repos). speed est un
## multiplicateur sans unite : 1 = allure normale, il regle la
## frequence et l'amplitude de walk, swim et carry. En "swim", le
## corps est horizontal, tete vers -Z, et s'etend depuis le pivot
## vers -Z : placer la racine a la surface de l'eau, le cone reste
## a moitie immerge. Changer d'etat d'une frame a l'autre peut
## produire un petit saut de pose : c'est assume, les poses sont
## franches et lisibles plutot que fondues.
##
## Rendu : chaque groupe (corps, tete, bras, avant-bras, jambes)
## est fusionne en un seul ArrayMesh a couleurs de sommets et
## normales plates par face, soit 9 draw calls par personnage,
## un seul materiau partage. Aucun asset externe.

const HEIGHT := 1.85
const VARIANTS: Array[String] = ["capitaine", "matelot", "barbu"]
const STATES: Array[String] = [
	"idle", "walk", "swim", "aim", "shoot", "dead", "carry",
]

# Palette DA (bois chaud, laiton, creme, encre marine, or en filet).
const CREAM := Color(0.94, 0.89, 0.76)
const LEATHER := Color(0.30, 0.18, 0.10)
const LEATHER_DARK := Color(0.19, 0.12, 0.08)
const GOLD := Color(0.90, 0.72, 0.32)
const BRASS := Color(0.78, 0.58, 0.22)
const INK := Color(0.13, 0.11, 0.12)
const PANTS := Color(0.24, 0.22, 0.26)
const BEARD := Color(0.28, 0.17, 0.10)
const SKINS: Array[Color] = [
	Color(0.82, 0.62, 0.45),
	Color(0.60, 0.40, 0.27),
	Color(0.92, 0.72, 0.55),
]

static var _mat: StandardMaterial3D = null


## Personnage complet, pivot au sol, avant -Z. variant borne a
## 0..2. Le noeud retourne est pret a ajouter a la scene et a
## passer a animate chaque frame.
static func make_pirate(team_color: Color, variant := 0) -> Node3D:
	var v := clampi(variant, 0, 2)
	var skin: Color = SKINS[v]
	var team := team_color
	var team_dark := team_color.darkened(0.38)
	var team_light := team_color.lightened(0.22)
	# Largeurs du cone selon variante : fin, standard, massif.
	var coat_bot: float = [0.34, 0.31, 0.37][v]
	var coat_top: float = [0.19, 0.17, 0.22][v]

	var root := Node3D.new()
	root.name = "Pirate"
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)

	# --- Corps statique : cone manteau et ses details. ---
	var parts: Array = []
	# Jupe du manteau, plus large et plus foncee, ourlet dore.
	_cone(parts, coat_bot - 0.01, coat_bot + 0.045, 0.16,
			Vector3(0, 0.58, 0), team_dark, Vector3.ZERO, 10)
	_cone(parts, coat_bot + 0.05, coat_bot + 0.055, 0.035,
			Vector3(0, 0.515, 0), GOLD, Vector3.ZERO, 10)
	# Cone principal, de la jupe aux epaules.
	_cone(parts, coat_top, coat_bot, 0.78,
			Vector3(0, 0.91, 0), team, Vector3.ZERO, 10)
	# Pans arriere du manteau : silhouette de dos.
	for side in [-1.0, 1.0]:
		_box(parts, Vector3(0.17, 0.36, 0.045),
				Vector3(side * 0.12, 0.50, coat_bot - 0.03),
				team_dark, Vector3(0.16, 0, side * 0.06))
	# Chemise creme qui depasse devant, foulard d'equipe au cou.
	_cone(parts, 0.115, 0.16, 0.36, Vector3(0, 1.15, -0.085),
			CREAM, Vector3.ZERO, 8)
	_torus(parts, 0.105, 0.175, Vector3(0, 1.315, 0), team_dark)
	_sphere(parts, 0.05, Vector3(0, 1.27, -0.165), team_dark)
	# Ceinture cuir, boucle doree devant.
	var belt_r: float = coat_bot - (coat_bot - coat_top) * 0.55 + 0.012
	_cone(parts, belt_r - 0.008, belt_r + 0.008, 0.115,
			Vector3(0, 0.96, 0), LEATHER_DARK, Vector3.ZERO, 10)
	_box(parts, Vector3(0.11, 0.085, 0.035),
			Vector3(0, 0.96, -belt_r - 0.008), GOLD)
	_box(parts, Vector3(0.06, 0.045, 0.04),
			Vector3(0, 0.96, -belt_r - 0.01), LEATHER_DARK)
	# Double rangee de boutons dores suivant la pente du cone.
	for row_y in [1.22, 1.11]:
		var r_at: float = coat_bot - (coat_bot - coat_top) \
				* ((row_y - 0.52) / 0.78)
		for side in [-1.0, 1.0]:
			_sphere(parts, 0.021,
					Vector3(side * 0.085, row_y, -r_at + 0.012),
					GOLD, Vector3.ZERO, Vector3(1, 1, 0.55))
	# Epaules et epaulettes dorees.
	for side in [-1.0, 1.0]:
		_sphere(parts, 0.125, Vector3(side * 0.21, 1.27, 0), team,
				Vector3.ZERO, Vector3(1, 0.82, 1))
		_sphere(parts, 0.085, Vector3(side * 0.25, 1.335, 0), GOLD,
				Vector3.ZERO, Vector3(1.15, 0.42, 1.15))
	# Cou.
	_cone(parts, 0.07, 0.08, 0.14, Vector3(0, 1.34, 0), skin,
			Vector3.ZERO, 8)
	body.add_child(_build(parts, "coat"))

	# --- Tete : pivot au cou, chapeau inclus. ---
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 1.36, 0)
	body.add_child(head)
	var hp: Array = []
	_sphere(hp, 0.19, Vector3(0, 0.16, 0), skin,
			Vector3.ZERO, Vector3(0.96, 1.02, 0.98))
	# Oreilles, nez conique vers -Z, yeux, bouche.
	for side in [-1.0, 1.0]:
		_sphere(hp, 0.045, Vector3(side * 0.18, 0.15, 0), skin,
				Vector3.ZERO, Vector3(0.5, 1, 0.8))
		_sphere(hp, 0.023, Vector3(side * 0.068, 0.20, -0.168), INK)
	_cone(hp, 0.004, 0.036, 0.095, Vector3(0, 0.145, -0.20), skin,
			Vector3(-PI / 2.0, 0, 0), 6)
	_box(hp, Vector3(0.075, 0.02, 0.025), Vector3(0, 0.065, -0.172),
			Color(0.45, 0.22, 0.18))
	if v == 0:
		# Cache-oeil sur l'oeil droit du personnage (+X) et sangle.
		_cone(hp, 0.048, 0.048, 0.02, Vector3(0.068, 0.20, -0.175),
				INK, Vector3(PI / 2.0, 0, 0), 8)
		_torus(hp, 0.175, 0.195, Vector3(0, 0.19, 0), INK,
				Vector3(0.35, 0, 0.55))
		_torus(hp, 0.02, 0.036, Vector3(-0.19, 0.085, 0), GOLD,
				Vector3(0, PI / 2.0, 0))
		_hat_tricorne(hp, team)
	elif v == 1:
		_torus(hp, 0.02, 0.036, Vector3(0.19, 0.085, 0), GOLD,
				Vector3(0, PI / 2.0, 0))
		_hat_bandana(hp, team, team_dark)
	else:
		# Barbe conique et moustache.
		_cone(hp, 0.135, 0.05, 0.40, Vector3(0, -0.07, -0.105),
				BEARD, Vector3(0.20, 0, 0), 8)
		_box(hp, Vector3(0.13, 0.035, 0.04), Vector3(0, 0.085, -0.17),
				BEARD)
		_hat_conique(hp, team, team_dark)
	head.add_child(_build(hp, "head_mesh"))

	# --- Bras et jambes, segments pivotes. ---
	for side in [-1.0, 1.0]:
		var suffix := "_l" if side < 0.0 else "_r"
		var arm := Node3D.new()
		arm.name = "arm" + suffix
		arm.position = Vector3(side * 0.26, 1.26, 0)
		body.add_child(arm)
		var ap: Array = []
		# Manche conique couleur d'equipe, evasee au coude.
		_cone(ap, 0.068, 0.10, 0.36, Vector3(side * 0.03, -0.16, 0),
				team, Vector3(0, 0, side * 0.10), 8)
		_cone(ap, 0.105, 0.115, 0.07, Vector3(side * 0.06, -0.325, 0),
				team_dark, Vector3(0, 0, side * 0.10), 8)
		arm.add_child(_build(ap, "sleeve"))

		var forearm := Node3D.new()
		forearm.name = "forearm" + suffix
		forearm.position = Vector3(side * 0.075, -0.35, 0)
		arm.add_child(forearm)
		var fp: Array = []
		_cone(fp, 0.048, 0.062, 0.30, Vector3(side * 0.012, -0.14, 0),
				skin, Vector3(0, 0, side * 0.05), 8)
		_cone(fp, 0.058, 0.066, 0.06, Vector3(side * 0.022, -0.26, 0),
				CREAM, Vector3(0, 0, side * 0.05), 8)
		_sphere(fp, 0.064, Vector3(side * 0.03, -0.345, -0.01), skin,
				Vector3.ZERO, Vector3(0.9, 1.1, 0.95))
		forearm.add_child(_build(fp, "forearm_mesh"))
		var hand := Node3D.new()
		hand.name = "hand" + suffix
		hand.position = Vector3(side * 0.03, -0.36, -0.02)
		forearm.add_child(hand)

		var leg := Node3D.new()
		leg.name = "leg" + suffix
		leg.position = Vector3(side * 0.13, 0.64, 0)
		body.add_child(leg)
		var lp: Array = []
		# Pantalon raye : deux troncs de cone alternes.
		_cone(lp, 0.088, 0.108, 0.27, Vector3(0, -0.135, 0),
				PANTS, Vector3.ZERO, 8)
		_cone(lp, 0.072, 0.088, 0.25, Vector3(0, -0.395, 0),
				CREAM if v == 1 else PANTS.darkened(0.25),
				Vector3.ZERO, 8)
		# Revers de botte couleur d'equipe, botte pointe vers -Z.
		_cone(lp, 0.095, 0.082, 0.09, Vector3(0, -0.50, 0),
				team_light, Vector3.ZERO, 8)
		_box(lp, Vector3(0.135, 0.11, 0.28), Vector3(0, -0.585, -0.05),
				LEATHER)
		_box(lp, Vector3(0.145, 0.035, 0.30), Vector3(0, -0.625, -0.05),
				LEATHER_DARK)
		leg.add_child(_build(lp, "leg_mesh"))

	animate(root, "idle", 0.0)
	return root


## Pose le personnage dans un etat a l'instant t (secondes).
## Voir l'en-tete du fichier pour les etats et le role de speed.
## Sans effet si le noeud ne vient pas de make_pirate.
static func animate(node: Node3D, state: String, t: float,
		speed := 1.0) -> void:
	var body := node.get_node_or_null("body") as Node3D
	if body == null:
		return
	var head := body.get_node_or_null("head") as Node3D
	var arm_l := body.get_node_or_null("arm_l") as Node3D
	var arm_r := body.get_node_or_null("arm_r") as Node3D
	var fore_l := arm_l.get_node_or_null("forearm_l") as Node3D
	var fore_r := arm_r.get_node_or_null("forearm_r") as Node3D
	var leg_l := body.get_node_or_null("leg_l") as Node3D
	var leg_r := body.get_node_or_null("leg_r") as Node3D
	var sp := clampf(speed, 0.0, 2.0)

	# Pose de base : debout, bras pendants legerement ecartes.
	# rotation.x positive leve le bras ou la jambe vers l'avant -Z.
	var b_pos := Vector3.ZERO
	var b_rot := Vector3.ZERO
	var h_rot := Vector3.ZERO
	var al := Vector3(0, 0, -0.08)
	var ar := Vector3(0, 0, 0.08)
	var fl := Vector3(0.16, 0, -0.04)
	var fr := Vector3(0.16, 0, 0.04)
	var ll := Vector3.ZERO
	var lr := Vector3.ZERO

	match state:
		"walk", "carry":
			var amp := clampf(sp, 0.35, 1.5)
			var phase := t * 4.8 * maxf(sp, 0.35)
			var s := sin(phase)
			ll.x = 0.58 * amp * s
			lr.x = -0.58 * amp * s
			b_pos.y = 0.04 * amp * absf(sin(phase))
			b_rot.x = -0.09 * amp
			b_rot.z = 0.045 * s
			h_rot.z = -0.04 * s
			if state == "walk":
				al.x = -0.55 * amp * s
				ar.x = 0.55 * amp * s
				fl.x = 0.35 + 0.25 * amp * maxf(-s, 0.0)
				fr.x = 0.35 + 0.25 * amp * maxf(s, 0.0)
			else:
				# Bras leves au-dessus de la tete, drapeau tenu a
				# deux mains, leger balancement au rythme des pas.
				al = Vector3(2.82, 0, -0.16)
				ar = Vector3(2.82, 0, 0.16)
				fl = Vector3(0.22 + 0.06 * s, 0, 0.30)
				fr = Vector3(0.22 - 0.06 * s, 0, -0.30)
				b_rot.x = 0.04
		"swim":
			var phase := t * 3.6 * maxf(sp, 0.4)
			# Corps horizontal, tete vers -Z, face vers le fond,
			# tete relevee pour respirer. Crawl : bras en rotation
			# complete autour de l'epaule, en opposition.
			b_rot.x = -PI / 2.0 + 0.07 * sin(phase * 2.0)
			b_pos.y = 0.10 + 0.03 * sin(phase * 2.0)
			b_rot.z = 0.10 * sin(phase)
			h_rot.x = 0.55
			al = Vector3(phase, 0, -0.18)
			ar = Vector3(phase + PI, 0, 0.18)
			fl = Vector3(0.45 + 0.35 * sin(phase), 0, 0)
			fr = Vector3(0.45 + 0.35 * sin(phase + PI), 0, 0)
			ll.x = 0.38 * sin(phase * 2.0)
			lr.x = -0.38 * sin(phase * 2.0)
		"aim", "shoot":
			var kick := 0.0
			if state == "shoot":
				kick = exp(-maxf(t, 0.0) * 9.0)
			# Accroupi leger, jambe gauche devant, bras droit tendu
			# vers -Z, bras gauche en appui sous l'arme.
			b_pos.y = -0.045 + 0.008 * sin(t * 1.7)
			b_rot.y = 0.14
			b_rot.x = 0.07 * kick
			b_pos.z = 0.035 * kick
			h_rot.y = -0.14
			h_rot.x = 0.06
			ar = Vector3(1.48 + 0.38 * kick, -0.14, 0.06)
			fr = Vector3(0.05, 0, 0)
			al = Vector3(1.22, 0.35, -0.25)
			fl = Vector3(0.55, 0, 0.45)
			ll.x = 0.28
			lr.x = -0.34
			ll.z = -0.06
			lr.z = 0.06
		"dead":
			# Chute sur le dos autour du pivot au sol, acceleration
			# puis petit rebond amorti. t depuis la mort.
			var p := clampf(t / 0.55, 0.0, 1.0)
			var fall := p * p
			var bounce := 0.0
			if t > 0.55:
				bounce = 0.035 * exp(-(t - 0.55) * 7.0) \
						* sin((t - 0.55) * 16.0)
			b_rot.x = (PI / 2.0 - 0.05) * fall + bounce
			al = Vector3(0.5 * fall, 0, -1.15 * fall)
			ar = Vector3(-0.25 * fall, 0, 1.30 * fall)
			fl = Vector3(0.5 * fall, 0, -0.3 * fall)
			fr = Vector3(0.15 * fall, 0, 0.4 * fall)
			ll.x = 0.14 * fall
			lr.x = -0.06 * fall
			ll.z = -0.10 * fall
			lr.z = 0.14 * fall
			h_rot.z = 0.38 * fall
			h_rot.x = -0.15 * fall
		_: # "idle" et tout etat inconnu : respiration, regard qui vit.
			var br := sin(t * 1.6)
			b_pos.y = 0.012 * br
			al.x = 0.05 * br
			ar.x = 0.05 * sin(t * 1.6 + 0.4)
			al.z = -0.08 - 0.02 * br
			ar.z = 0.08 + 0.02 * br
			h_rot.y = 0.10 * sin(t * 0.45)
			h_rot.x = 0.03 * sin(t * 0.9)

	body.position = b_pos
	body.rotation = b_rot
	head.rotation = h_rot
	arm_l.rotation = al
	arm_r.rotation = ar
	fore_l.rotation = fl
	fore_r.rotation = fr
	leg_l.rotation = ll
	leg_r.rotation = lr


# --- Chapeaux, geometrie dans le repere de la tete (pivot au cou,
# centre du crane vers y = 0,16, sommet vers y = 0,35). ---

static func _hat_tricorne(parts: Array, team: Color) -> void:
	# Bord triangulaire : cylindre a 3 segments, pointe devant
	# (-Z), bords lateraux releves contre la calotte. Liseret dore
	# dessous, calotte conique, cocarde d'equipe.
	_cone(parts, 0.345, 0.355, 0.022, Vector3(0, 0.315, 0), GOLD,
			Vector3(0, PI / 6.0 + PI, 0), 3)
	_cone(parts, 0.335, 0.345, 0.04, Vector3(0, 0.34, 0), INK,
			Vector3(0, PI / 6.0 + PI, 0), 3)
	for side in [-1.0, 1.0]:
		_box(parts, Vector3(0.30, 0.035, 0.34),
				Vector3(side * 0.235, 0.385, 0.03), INK,
				Vector3(0, side * 0.35, side * 0.62))
	_cone(parts, 0.145, 0.19, 0.17, Vector3(0, 0.43, 0), INK,
			Vector3.ZERO, 10)
	_cone(parts, 0.185, 0.195, 0.05, Vector3(0, 0.375, 0), GOLD,
			Vector3.ZERO, 10)
	_sphere(parts, 0.045, Vector3(0, 0.44, -0.165), team,
			Vector3.ZERO, Vector3(1, 1, 0.45))


static func _hat_bandana(parts: Array, team: Color,
		team_dark: Color) -> void:
	# Calotte sphere ecrasee, bandeau fonce, noeud et pans sur le
	# cote droit du personnage, vers l'arriere.
	_sphere(parts, 0.20, Vector3(0, 0.235, 0), team,
			Vector3.ZERO, Vector3(1.03, 0.74, 1.03))
	_cone(parts, 0.198, 0.205, 0.075, Vector3(0, 0.20, 0), team_dark,
			Vector3.ZERO, 10)
	_sphere(parts, 0.058, Vector3(0.185, 0.21, 0.09), team_dark)
	_box(parts, Vector3(0.075, 0.22, 0.028),
			Vector3(0.22, 0.07, 0.13), team, Vector3(0.25, 0, -0.28))
	_box(parts, Vector3(0.065, 0.17, 0.028),
			Vector3(0.16, 0.05, 0.17), team_dark, Vector3(0.4, 0, -0.05))


static func _hat_conique(parts: Array, team: Color,
		team_dark: Color) -> void:
	# Grand cone penche, bord plat, bandeau dore, pompon au sommet.
	_cone(parts, 0.26, 0.275, 0.035, Vector3(0, 0.315, 0), team_dark,
			Vector3.ZERO, 10)
	_cone(parts, 0.02, 0.22, 0.37, Vector3(-0.011, 0.50, 0),
			team_dark, Vector3(0, 0, 0.06), 10)
	_cone(parts, 0.20, 0.215, 0.065, Vector3(0, 0.36, 0), GOLD,
			Vector3.ZERO, 10)
	_sphere(parts, 0.052, Vector3(-0.025, 0.70, 0), team)


# --- Primitives accumulees puis fusionnees par groupe. ---
# Chaque piece : mesh, transform explicite, couleur de sommets.
# Les normales sont recalculees par face a la fusion : facettes
# franches, aucun lissage parasite sur les cones.

static func _part(parts: Array, mesh: Mesh, pos: Vector3,
		col: Color, rot: Vector3, scl: Vector3) -> void:
	var basis := Basis.from_euler(rot).scaled(scl)
	parts.append({
		"mesh": mesh,
		"transform": Transform3D(basis, pos),
		"color": col,
	})


static func _cone(parts: Array, r_top: float, r_bot: float,
		h: float, pos: Vector3, col: Color, rot := Vector3.ZERO,
		seg := 10) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	_part(parts, cm, pos, col, rot, Vector3.ONE)


static func _sphere(parts: Array, r: float, pos: Vector3,
		col: Color, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	_part(parts, sm, pos, col, rot, scl)


static func _box(parts: Array, size: Vector3, pos: Vector3,
		col: Color, rot := Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_part(parts, bm, pos, col, rot, Vector3.ONE)


static func _torus(parts: Array, r_inner: float, r_outer: float,
		pos: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = r_inner
	tm.outer_radius = r_outer
	tm.rings = 14
	tm.ring_segments = 6
	_part(parts, tm, pos, col, rot, Vector3.ONE)


static func _build(parts: Array, node_name: String) -> Node3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for p in parts:
		var arrays: Array = (p.mesh as Mesh).get_mesh_arrays()
		var src: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var xf: Transform3D = p.transform
		var col: Color = p.color
		var count := idx.size() if idx.size() > 0 else src.size()
		var i := 0
		while i + 2 < count:
			var a := xf * src[idx[i] if idx.size() > 0 else i]
			var b := xf * src[idx[i + 1] if idx.size() > 0 else i + 1]
			var c := xf * src[idx[i + 2] if idx.size() > 0 else i + 2]
			var n := (b - a).cross(c - a)
			if n.length_squared() > 1e-12:
				n = n.normalized()
				verts.append_array([a, b, c])
				normals.append_array([n, n, n])
				colors.append_array([col, col, col])
			i += 3
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.85
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _mat
	return mi
