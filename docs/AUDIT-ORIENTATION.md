# Audit d'orientation, monde et navire (main.gd)

Date : 2026-12-19. Base : main 06701ee. Branche : orient-monde.
Perimetre : `godot_project/scripts/ctf/main.gd` uniquement.
`fps.gd` (barre, echelles, equipage, viewmodels) est hors perimetre,
audite par un autre bloc.

## Methode

1. Lecture systematique de tous les builders de geometrie et de tous
   les appels avec rotation, lacet ou Basis dans main.gd.
2. Sonde Godot headless (script temporaire, non commite) : pour chaque
   builder, produit scalaire normale par direction radiale sur tous
   les sommets du mesh genere, avant et apres correction.
3. Captures existantes regenerees avant et apres
   (`capture_playtest`, `capture_ambiance`, xvfb, 1280x720), relues
   en PNG et comparees pixel a pixel.
4. Tests existants relances (voir plus bas).

Point de convention important, mesure a la sonde : dans ce code, deux
conventions coexistent. `_btri` calcule la normale par produit
vectoriel direct `(b-a) x (c-a)`. `SurfaceTool.generate_normals()`
produit la normale opposee a ce produit pour le meme ordre de
sommets (convention face avant horaire de Godot). Un ordre de sommets
correct pour l'un est donc inverse pour l'autre. La moitie des
defauts ci-dessous vient de la.

## Defauts trouves et corriges

### 1. Normales rentrantes sur tous les tubes fusionnes
Lieu : `_add_tube`. Touche troncs de palmiers et d'arbres, pilotis et
contreventements de quai, mat du drapeau, poteaux de lanterne, futs
et roues des canons decoratifs, corde des fanions, mat de bouee.
Cause : ordre des sommets du quad, normale explicite vers l'axe du
tube. Eclairage inverse : face au soleil sombre, face opposee claire.
Les materiaux concernes sont en `cull_disabled`, donc rien ne
disparaissait, tout etait juste eclaire a l'envers.
Preuve sonde : tube vertical, dot moyen normale/radial -0.137 avant,
+0.137 apres (le dot est dilue par la composante axiale, le signe est
le signal).
Correction : ordre du quad inverse dans `_add_tube`. Ajout de
bouchons optionnels `cap_a` / `cap_b` : roues de canon decoratif
fermees des deux cotes (avant : anneaux ouverts, on voyait l'interieur),
culasse fermee et bouche ouverte pour le fut decoratif.

### 2. Pont du navire eclaire par en dessous
Lieu : `_deck_mesh` via `_add_grid`.
Cause : meme ordre de grille que la coque, mais parametrisation
opposee. `generate_normals` donnait des normales vers le bas.
Preuve sonde : 288/288 sommets en normale descendante avant, 288/288
montante apres. Visible sur `ambiance_matin` : pont brun sombre avant,
pont eclaire apres.
Correction : parametre `flip` sur `_add_grid`, active pour le pont.

### 3. Lisse de pavois asymetrique
Lieu : `_rail_mesh`.
Cause : points toujours listes exterieur puis interieur. A babord le
x croit, a tribord il decroit : une lisse normale en haut, l'autre
en bas.
Preuve sonde : 42 sommets montants, 42 descendants avant ; 84/84
montants apres.
Correction : points toujours en x croissant, plus `flip`.

### 4. Tableau arriere, normale rentrante
Lieu : eventail du transom dans `_hull_mesh`.
Cause : ordre centre, j, j+1. Normale vers la proue au lieu de
l'arriere. Le reste de la coque etait sain (624/720 sommets
sortants, les 18 rentrants etaient le tableau).
Preuve sonde : 720/720 sortants apres.
Correction : ordre centre, j+1, j.

### 5. Canons de bordee montes a l'envers
Lieu : `_build_ship_mesh`, fut des canons de bord.
Cause : rotation z de `side * PI/2`. Le haut du cylindre (bouche,
petit rayon 0.15) pointait vers l'interieur des deux cotes, la
culasse (0.23) vers l'exterieur. Verifie par Basis : cote +1, haut
vers (-1,0,0) ; cote -1, haut vers (+1,0,0).
Correction : rotation z de `-side * PI/2`. Recul, positions et
collisions inchanges.

### 6. Merlons du donjon en rayons
Lieu : `_add_tower`, toit plat crenele.
Cause : lacet `-a` mettait le grand axe du merlon (1.05) en radial
et l'epaisseur (0.5) en tangentiel : dents de roue autour du donjon.
Les fenetres du meme donjon utilisaient deja le bon lacet `PI/2 - a`.
Correction : lacet `PI * 0.5 - a`, grand axe tangentiel.

### 7. Portes des batiments nord tournees vers le mur
Lieu : `_build_bases`, trois batiments annexes cote v positif.
Cause : `_add_building` met porte et fenetres sur la face +z locale,
et les appels ne tournaient pas les batiments du nord. Depuis la
cour, on voyait des murs aveugles, portes contre l'enceinte.
Correction : lacet augmente de PI pour ces trois batiments.
Empreinte identique (boite symetrique), collisions inchangees,
faitage du toit toujours le long du grand axe.

### 8. Planches du pont en travers, grain en travers
Lieu : UV de `_deck_mesh`.
Cause : u en travers, v le long. Le shader bois met le grain sur u
et les rangees de planches sur v : planches transversales.
Correction : u le long du navire, v en travers, echelles UV ajustees
(0.45 et 1.8) pour garder une densite de planches comparable.
Meme famille, quai : les planches transversales du quai avaient le
grain sur leur petit axe. Taille et lacet inverses, empreinte
identique, grain le long du grand axe.

### 9. Fanion du navire en travers, drapeau porte fige vers l'est
Lieu : `_make_flag` (le drapeau s'etend en +x local), fanion du
grand mat, suivi du drapeau capturable dans `_process`.
Cause : aucun lacet. Le fanion flottait a tribord au lieu de la
poupe. Le drapeau porte restait oriente vers l'est quel que soit le
cap du navire porteur ou le regard du joueur.
Correction : fanion lacet -PI/2 (vers la poupe). Drapeau porte :
lacet `-heading - PI/2` pour un navire, `fps.yaw - PI/2` pour le
joueur, remise a zero a la maison et au sol. Positions inchangees.

### 10. Poles des spheres fusionnees, normales fausses
Lieu : `_add_sphere` (rochers, buissons, canopees, noix de coco,
boulets, arche).
Cause : aux poles, un des deux triangles du quad est degenere,
produit vectoriel nul, normale de repli vers le haut, y compris au
pole bas. 30 sommets rentrants sur une sphere de test.
Correction : un seul triangle aux deux poles. Sonde apres :
360/360 sommets sortants. Triangles en moins, aucun draw call en plus.

### 11. Disque d'ecume des bouees ouvert
Lieu : `_build_navigation`.
Cause : cylindre `caps=false` : anneau vertical seul, on voyait
l'eau a travers depuis le dessus.
Correction : bouchons actifs, disque plein. Les cerclages de
tonneaux gardent `caps=false`, c'est correct pour une bande.

### 12. _beam degenere en antiparallele (robustesse)
Lieu : `_beam`, quaternion arc depuis Vector3.UP.
Cause : direction exactement vers le bas ou longueur nulle :
quaternion degenere. Aucun appel actuel ne le declenche (beaupre
seul appel, diagonal). Garde ajoutee : demi-tour en x si
antiparallele, repli UP si longueur nulle.

## Verifie sain, sans changement

- Coque hors tableau arriere : normales sortantes, UV u le long,
  v en travers, bandes d'equipe par COLOR.r correctes.
- Greement et haubans (`_rigging_mesh`) : sonde sur un cordage
  diagonal isole, 24/24 normales sortantes. Correct parce que
  `generate_normals` inverse le produit vectoriel, a l'inverse de
  `_add_tube` avant correction. Ne pas "harmoniser" les deux.
- Mats, vergues, hune : cylindres verticaux, cone des mats pointe
  en haut (0.13 haut, 0.27 bas), vergues horizontales en x par
  rotation z PI/2, rayons egaux donc sens indifferent. Voiles
  PlaneMesh FACE_Z sous la vergue, gonflement shader vers la proue
  (-z), retrecissement en haut par UV.y, embleme droit sur capture.
- Beaupre via `_beam`, figure de proue et bec dore : pointe du cone
  vers la proue et en haut, rotation x -1.15 correcte.
- Chateau arriere : fenetres arriere en z, laterales en x, lanternes
  de poupe sur tiges verticales.
- Tonneaux : renflement au milieu, cerclages a la bonne hauteur et
  au bon rayon, bouchons haut et bas. Caisses : lacet libre, grain
  horizontal sur les faces laterales. Boulets : spheres.
- Canons decoratifs : affut lacet `atan2(-d.z, d.x)` correct, grand
  axe sur la direction de tir, roues dans le plan tir/vertical,
  fut monte de la culasse vers la bouche (r1 0.30, r2 0.19).
- Murs et creneaux de fort : lacet par `atan2(-dir.z, dir.x)`,
  grand axe sur le mur, merlons alignes. Tours d'angle : toit
  conique pointe en haut, fenetres emissives sur la face exterieure
  du bon cote pour les deux equipes. Donjon : fenetres radiales au
  bon lacet, porte cote centre pour les deux equipes.
- Toits prismatiques : faitage le long du grand axe, normales des
  deux pans et des pignons sortantes (sonde 18/18). Pas de face
  basse, pose sur le batiment, invisible.
- Phare : segments coniques retrecis vers le haut, galerie, lampe,
  toit conique pointe en haut. Mat du drapeau vertical, boule doree
  au sommet. Fanions entre tours : triangles pendants vers le bas,
  corde en tubes (normales corrigees par le point 1).
- Palmiers : tronc courbe en segments, palmes en V normales vers le
  haut, noix sous la couronne. Arbres, buissons, touffes d'herbe
  (normale forcee UP, correct pour l'eclairage), rochers et arche
  en spheres a jitter, normales sortantes apres le point 10.
- Terrain des iles : normales explicites vers le haut, 3600/3600 a
  la sonde, shader en cull_disabled.
- Boites et cylindres fusionnes (`_add_box`, `_add_cyl`) : normales
  sortantes a la sonde, y compris sous lacet. Le winding face avant
  est rentrant au sens Godot, mais tous les materiaux fusionnes du
  monde sont en cull_disabled (shaders terrain, pierre, bois, et
  materiaux veg, dark, white, gold, team) : aucun effet visible,
  eclairage correct par les normales explicites. A garder en tete
  si un materiau passe un jour en cull_back.
- `Basis.from_euler` : seuls des lacets Y sont utilises dans les
  builders, l'ordre d'Euler est sans effet. Aucun TorusMesh ni
  PrismMesh moteur dans main.gd. Aucun look_at sur la geometrie
  (camera de menu seulement, cible non verticale).
- Transform du navire : lacet -heading coherent avec la proue en -z
  local et fwd (sin, -cos), tangage et roulis signes corrects par
  rapport a la pente de houle, gite opposee a la poussee laterale
  du vent, recul des canons vers l'interieur, origines des boulets
  alignees sur les sabords. Sillage : quad normale en haut, shader
  cull_disabled sans normales.
- Drapeaux de fort a la maison : extension vers l'est, coherent
  avec le vent initial vers l'est, les deux equipes. Non touche.
- Echelles, barre, equipage, bots humanoïdes : aucun dans main.gd,
  tout est dans fps.gd, hors perimetre de ce bloc.

## Verification

- Sonde normales avant/apres : voir chiffres par defaut ci-dessus.
  Tube, pont, lisses, coque, sphere, cylindre, boite, prisme,
  terrain, greement.
- Captures : `capture_playtest` (9 vues) et `capture_ambiance`
  (3 vues) regenerees avant (main) et apres, memes cadrages.
  Differences pixel : ambiance_matin 31 % de pixels changes (pont et
  lisses eclaires), playtest_soir 24 %, playtest_mat 12 %,
  playtest_pont 10 %, menus et pause quasi inchanges (0 %). Relues :
  pont a planches longitudinales et eclaire, lisses des deux cotes
  eclairees, voiles et embleme droits, fort et phare inchanges de
  silhouette.
- Draw calls inchanges : MeshInstance total 600, iles 2 chacune,
  forts 11 chacun, navire 75, avant et apres.
- Tests, Godot 4.4.1 headless : run_tests OK, boucle_smoke OK,
  navire_smoke OK, audio_collisions_smoke OK, ui_smoke OK,
  sim_bots 1 manche 120 s termine sans erreur de script.
  Note : dans un worktree frais, lancer une fois
  `godot --headless --import` sinon les mp3 non importes font
  echouer audio_collisions_smoke et ui_smoke, sans rapport avec
  ce changement.

## Limites

- Pas de verification en jeu reel ni sur telephone, captures xvfb
  seulement. Le drapeau porte par le joueur suit fps.yaw, non
  verifie en capture (aucun cadrage existant ne le montre).
- Les portes nord des forts : choix de lisibilite depuis la cour,
  a confirmer au playtest si Jules preferait l'inverse.
- Le winding face avant rentrant des builders fusionnes reste
  neutralise par cull_disabled partout. Si un materiau du monde
  passe en cull_back, il faudra inverser `_btri` globalement et
  re-verifier les normales.
