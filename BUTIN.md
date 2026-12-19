# Butin et renommée

Update décidée par le lead designer, bloc gameplay butin. Boucle
secondaire du CTF, référence Sea of Thieves : le trésor se voit de
loin, se porte à deux mains, se perd en mer et se livre au fort.
Le CTF reste la condition de victoire (3 captures) ; l'or et la
renommée sont la progression de la manche, pas un second score qui
écrase le premier.

## Décisions

- 5 coffres actifs en permanence sur la carte. Apparition sur les
  îles neutres (près du sommet, pente mesurée), parfois sur un
  rocher marin ou sur l'épave ajoutée au sud-est de l'île centrale.
  Respawn 32 à 55 s après livraison ou perte, loin du joueur.
- Reflet (glint) façon Sea of Thieves : éclat billboard à taille
  angulaire quasi constante, pulsation périodique, couleur de la
  gemme du coffre. Visible de loin, discret de près, jamais à
  travers le terrain (depth test actif).
- Un seul coffre porté, mains pleines : pas de sprint, pas d'arme,
  pas de station, pas de prise de drapeau, nage et grimpe
  ralenties. Vue des mains et du coffre en bas d'écran. F prend,
  X ou V lâche.
- Lâché sur le pont, le coffre devient cargaison : il voyage avec
  le navire et se livre au mouillage près du fort, comme la
  capture du drapeau à bord. C'est le cœur de la boucle : débarquer,
  prendre, rembarquer, poser, gouverner, livrer.
- Lâché en mer, il flotte 45 s en dérivant avec le vent, puis coule
  lentement (0,38 m/s), récupérable à la nage jusqu'à 3,5 m de
  profondeur, perdu à 7 m. Mort du porteur : le coffre tombe sur
  place, comme le drapeau.
- Valeurs lisibles dans le prompt : commun 80 à 140 or, rare 220 à
  320, maudit 450. Renommée de livraison, comptée dans
  renommee.gd : 25 + or / 20. Titres, une seule échelle dans tout
  le jeu : Mousse, Flibustier, Capitaine, Légende.
- Coffre maudit rare (8 %, jamais dans les 4 premiers, un seul
  actif) : ralentit plus fort et murmure toutes les 5 à 8 s,
  audible aux alentours, donc il signale son porteur. Les bots
  navires le refusent : pari réservé au joueur.
- Livraison : or et renommée par équipe via le hook
  `butin_deliver_chest`, source unique renommee.gd, bannière
  contextuelle sobre (ligne de contexte or et renommée, aucun
  suffixe sur le score), son de pièces synthétisé, gerbe dorée au
  fort. Pause, carte et écran de fin relisent les mêmes totaux.
  Rien de permanent à l'écran, conformément au GUI épuré.
- Bots navires : au plus un chasseur de butin par équipe, seulement
  si le CTF est calme (drapeau propre à la maison, pas d'escorte en
  cours), rôle attaquant ou défenseur, coque saine, coffre à moins
  de 150 m et pas sous le nez du joueur. Cadence raréfiée après
  mesure en simulation intégrée, voir docs/BUTIN-ET-RENOMMEE.md. Prise à portée de
  chaloupe près de la côte, retour au fort, abandon immédiat si le
  CTF reprend la main (rôle porteur, intercepteur, retour,
  réparation) ou si la coque passe sous 40 %. Coque sous 28 % ou
  naufrage : le coffre passe par-dessus bord et flotte.
- Équipages : un garde de fort rapporte un coffre tombé près de
  son fort (défense active), les gardes priorisent un porteur de
  coffre ennemi, un porteur d'équipage ne tire pas et marche plus
  lentement. Mort du garde : le coffre tombe.

## Asset

Coffre low-poly construit uniquement via `scripts/ctf/assets_lib.gd`
(`CtfAssets`), conventions de `docs/PIPELINE-ASSETS.md` : pièces
explicites `chest_parts()` dans `butin.gd`, pivot au sol centre,
avant +Z (serrure face au porteur), haut +Y. Corps à planches,
couvercle à deux pentes à bases explicites, cerclages alignés,
anse de serrure plan XY, poignées latérales plan YZ par transform
explicite, gemme émissive. AABB mesurée par les tests : environ
1,04 x 0,74 x 0,76 m. Fusion par matériau via `merge_node`, un
draw call par matériau et par coffre, plus le glint.

L'épave (coque brisée, membrures, mât penché, voile déchirée, pont
partiel) est construite dans le même module, avec un collider
franchissable et un obstacle de coque.

## Hooks d'intégration

Module : `godot_project/scripts/ctf/butin.gd`, autonome. Il lit
`main` (îles, bases, navires, logique, sons, messages) et `fps`
(joueur, équipages) sans les modifier en retour, hors clés
`butin_cible` et `butin_coffre` posées sur les dictionnaires
navire et équipage.

Dans `main.gd` :

- preload `Butin`, variable `butin`, création dans `_ready` après
  `_optimize_static_scene()` puis `butin.setup(self, fps)`.
- `_process` : `butin.update(dt)` avant `fps.update(dt)`, donc
  aussi en simulation bots contre bots.
- `_bot_target` : `butin.bot_target_override(ship)` en tête.
- Vitesse bot : `bot_speed *= butin.ship_speed_factor(ship)`.
- `_restart` : `butin.reset()`.
- `_objective_text` : `butin.objective_override()` prioritaire.
- Bannière de score : suffixe `butin.banner_suffix()`.
- Pause : `butin.pause_suffix()`. Fin de manche :
  `butin.end_suffix()`.
- Tutoriel : étape « Butin » ajoutée avant « Réparer et gagner ».

Dans `fps.gd`, tous les hooks passent par `_butin_carrying()` :

- `equip` et `attack` bloqués mains pleines, visée clic droit
  bloquée, viewmodel arme masqué, point de visée masqué.
- Touches : X lâche le coffre (sinon range l'objet, comme avant),
  V lâche aussi.
- `interact` : `butin.try_interact()` avant échelle, station et
  pickups. L'échelle de coque reste possible coffre en main.
- `_move_player` : `speed = min(speed, butin.speed_cap(mode))`,
  grimpe multipliée par `butin.climb_factor()`.
- `_update_flag` : pas de prise de drapeau coffre en main.
- `damage_player` et `damage_crew` : chute du coffre à la mort.
- Équipages : `_fort_goal` délègue à `butin.crew_goal(c)`,
  vitesse multipliée par `butin.crew_speed_factor(c)`, pas de tir
  si `butin_coffre`, priorité de cible sur le porteur de coffre,
  défense du fort déclenchée par un porteur de coffre.
- HUD : prompt `butin.prompt_text()` prioritaire hors station et
  grimpe, rappel discret « coffre porté » près de l'arme, FOV de
  sprint et arme baissée seulement sans coffre.

## Tests et captures

- `tests/butin_tests.gd` : asset mesuré, spots, glint, cycle
  prendre porter lâcher livrer, cargaison de pont, flottaison,
  récupération, naufrage, maudit, conflit drapeau, bot navire
  chasseur, garde porteur, respawn, reset.
  `godot --headless --path godot_project -s tests/butin_tests.gd`
- `tests/capture_coffre.gd` : coffre isolé fond neutre, 3 variantes
  x 4 angles plus vue portée.
- `tests/capture_butin.gd` : coffre sur île, glint de loin, coffre
  porté, livraison au fort, maudit sur épave.

## Limites connues

- La prise par un bot navire est abstraite (chaloupe implicite à
  portée de côte) : pas de matelot qui débarque visuellement.
- Un coffre posé sur le pont ennemi se livre à l'équipe du navire
  au mouillage ; l'équipage adverse ne vient pas le voler sur le
  pont du joueur.
- Le glint ne traverse pas le terrain : un coffre derrière une
  crête se découvre en contournant, comme dans la référence.
- Or et renommée de manche vivent le temps de la partie ; le
  meilleur titre et l'or total livré persistent en local via
  renommee.gd. Pas de boutique.
- Tactile : F et X passent par les boutons existants (interagir) ;
  lâcher au tactile n'a pas de bouton dédié dans ce bloc.
