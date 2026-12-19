# Mer vivante et secrets d'îles

Update « Butin et renommée », bloc mer vivante. La mer dit où aller :
les mouettes tournent au-dessus des grandes îles, celles qui valent
le détour, les bancs de poissons frôlent les rivages clairs, des
poissons sautent près des coques, deux tortues croisent en pleine
eau. Cinq recoins d'îles cachent un mini-butin secondaire à
rapporter au fort.

## Ce que voit le joueur

- **Mouettes** : 5 volées, une par grande île hors forts, cercles
  inclinés au-dessus du sommet, battement d'ailes en shader. Indice
  de butin lisible depuis le pont, sans marqueur GUI.
- **Bancs de poissons** : 4 bancs sous l'eau claire près des
  rivages, silhouettes turquoise en cercle lent, ondulation en
  shader.
- **Sauts près des coques** : arcs paraboliques près des navires,
  joueur favorisé une fois sur deux, splash du fichier d'origine.
- **Tortues** : 2 routes lentes en pleine eau, carapace à fleur
  d'eau, nageoires qui battent. Une seule en qualité basse.
- **Secrets** : crâne doré 150 or (île nord), gemme violette 120
  (île sud), bouteille scellée 80 (nord-ouest), calice d'argent 100
  (sud-est), perle noire 180 (île lointaine sud-est). Recoin marqué
  par rochers, planches cassées et ossements croisés, glint doré
  pulsant, ping discret sous 16 m. Ramassage touche F ou bouton
  ACTION, un seul à la fois, chip HUD pendant le transport,
  livraison automatique dans un rayon de 40 m du fort violet,
  perte sur place si le porteur meurt, réapparition au recoin
  150 s après livraison.
- **Audio de zone** : cris de mouettes synthétisés près des volées
  (plus rares et plus doux la nuit), splash des sauts, ping des
  secrets, pièces au ramassage et à la livraison. Aucun fichier
  ajouté, bus SFX, ducking sous l'eau.

## Architecture

Module séparé, hooks minimaux :

- `godot_project/scripts/ctf/mer_vivante.gd` : logique, trajectoires,
  interaction, audio, qualité, `stats()`.
- `godot_project/scripts/ctf/assets_mer.gd` : modèles pipeline,
  géométrie fusionnée couleurs de sommet, conventions d'axes de
  `assets_lib.gd` (bec, museau et tête vers -Z, envergure sur X,
  base des secrets à y = 0). AABB vérifiées par le smoke.
- `godot_project/shaders/mer_vivante.gdshader` : battement d'ailes
  selon |x|, ondulation des poissons selon z, phase par groupe.

Hooks dans le reste du jeu, 14 lignes au total :

- `main.gd` : variable `mer`, création et `setup(self)` après
  `fps.setup`, `mer.set_quality(quality_name)` dans
  `_apply_quality_runtime`, `mer.reset_match()` dans `_restart`,
  et `bush_points` alimenté par `_island_veg` pour dégager les
  recoins des buissons.
- `fps.gd` : `interact()` demande d'abord `mer.try_pickup()` en
  mode monde ou nage, le prompt contextuel affiche
  `mer.prompt_text()` quand rien d'autre n'est à portée.

Intégration butin et renommée, branchée : main connecte le signal
`secret_delivered(kind, value, total_gold)` vers
`butin_add_gold(0, valeur, 10 + valeur/20)`, même voie que les
coffres. `mer.gold_secrets` reste un sous-total de secrets.
Mains pleines de coffre, le ramassage est refusé. Aucun couplage
inverse, le module ne connaît ni les coffres ni les titres.

## Budgets mesurés

Instances visibles par qualité, secrets inchangés car gameplay :

| Qualité | Mouettes | Bancs | Sauts | Tortues |
| --- | --- | --- | --- | --- |
| basse | 5 | 24 | 4 | 1 |
| normale | 15 | 64 | 8 | 2 |
| haute | 25 | 96 | 12 | 2 |

- Draw calls ajoutés : 30 noeuds de rendu au total (3 MultiMesh
  mouettes, 2 MultiMesh poissons, 10 pièces tortues, 15 pièces
  secrets et glints), indépendants du nombre d'instances.
- Triangles visibles en normale : environ 7 900, mesurés par
  `mer.stats()` dans le smoke.
- Aucune ombre portée, aucune lumière ajoutée. MeshInstance de la
  scène : 780 au total en normale, seuil perf_smoke à 850.
- CPU : au plus 133 transforms recalculés par frame en haute,
  trajectoires analytiques, pas de physique.

## Tests et captures

- `godot --headless --path godot_project -s tests/mer_vivante_smoke.gd`
  AABB, budgets par qualité, trajectoires, ramassage, refus mains
  pleines, livraison, réapparition, perte à la mort, reset.
- `xvfb-run godot --path godot_project --resolution 1280x720 -s tests/capture_mer.gd`
  mouettes, banc et saut, tortue, crâne doré, gemme.
  Sortie par défaut `~/workspace/pirates-fps/captures/mer-vivante/`,
  surchargeable par `MER_CAP_DIR`.

## Limites assumées

- Les mouettes signalent les grandes îles, pas un coffre précis :
  si le bloc butin place ses coffres ailleurs, brancher les volées
  sur ses îles reste un changement d'une fonction (`_big_islands`).
- Pas de raie : la tortue propre suffit, la raie aurait demandé un
  second modèle pour le même rôle.
- Le transport du secret ne bloque ni sprint ni armes, contrairement
  au coffre principal : c'est un bonus, pas l'objectif.
- Les bots ignorent les secrets, comme les bananes des forts.
