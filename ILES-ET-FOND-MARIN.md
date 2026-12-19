# Îles tropicales et fond marin

Retour de Jules le 2026-12-19 : pas de fond marin, pas de
profondeur, transition coupée au début des îles, îles réduites à
des collines, noise insuffisant. Il veut de vraies îles tropicales
type Cuba et Nassau. Cette passe refait la génération des îles et
ajoute le fond marin, sans toucher à la boucle CTF, aux positions
des bases ni aux cercles gameplay des îles.

## Références consultées

- Masque de chute radial sur bruit fractal, biome par hauteur et
  pente, crêtes en `1 - |bruit|` : [Build a Procedural Island in
  One Hour](https://www.mysimulator.uk/content/tutorials/procedural-island-tutorial.html)
  et [Islands and Coastlines](https://malura.de/en/blog/islands-and-coastlines),
  qui décrivent aussi la soustraction du masque et le bruit de côte.
- Bruit de côte qui creuse baies et péninsules, octaves,
  lacunarité et persistance : [fabio-t/terrain-generator](https://github.com/fabio-t/terrain-generator)
  et [Perlin noise terrain](https://okgames.site/ai/perlin-noise-terrain/).
- `FastNoiseLite` Godot, types fractals FBM et ridged, octaves et
  gain : [documentation Godot FastNoiseLite](https://docs.godotengine.org/en/4.0/classes/class_fastnoiselite.html).
- Direction tropicale : Shores of Plenty de Sea of Thieves, cays de
  sable blanc et palmiers inspirés des Caraïbes de l'âge d'or,
  [Locations, Sea of Thieves Wiki](https://seaofthieves.wiki.gg/wiki/Locations#The_Sea_of_Thieves_Map)
  et [The Shores of Plenty, Joachim Coppens](https://www.joachimcoppens.com/work/sea-of-thieves-shores-plenty).
  Nassau et New Providence : hauts-fonds calcaires pâles, barres de
  sable et têtes de corail du Great Bahama Bank, port abrité par
  une longue île basse, [Places and Sea Lanes, Free Nassau](https://piratedeck.org/wiki/places).
- Eau profonde et sous-marin : absorption par canal type
  Beer-Lambert, rouge absorbé d'abord, brouillard qui se resserre
  avec la profondeur, caustiques sur le fond peu profond :
  [Underwater API, Phaser](https://phaser.io/packs/underwater-3d/api),
  [Water, URP Rendering in Practice](https://gametech.byte888.com/urp/en/c19.html)
  et [Water shaders, SCRAP Wiki](https://scrapworks.website/docs/shader-water.html).

## Génération

Une seule hauteur analytique fait foi partout, dans
`godot_project/scripts/ctf/main.gd` :

- `_island_height(cfg, p)` pour une île, définie partout : terre,
  plage, tablier sous-marin, fondu vers le fond global à 2,3 r.
- `seabed_height(p)` pour le fond marin global : plaine de sable
  à dunes, entre -11 et -16 m environ, jamais plate.
- `ground_height_world(p)` pour le monde : maximum des deux.

Le mesh de terrain, la végétation, les colliders, le sol du joueur
(`fps.gd`), les coffres (`butin.gd`), les secrets, les boulets, les
cartes et les émetteurs de rivage lisent ces fonctions. Plus de
plancher fictif à -3 m, plus de coupe à 1,38 r : l'ancien mesh
s'arrêtait net sous l'eau, c'était la transition coupée vue par
Jules.

Forme d'une île :

- Bruit fractal multi-octaves `FastNoiseLite` FBM, 5 octaves pour
  le relief, 4 pour le détail, crêtes en `(1 - |bruit|)^3`.
- Masque radial déformé par un bruit de côte basse fréquence,
  élongation par archétype, profil en dôme aplati au sommet,
  plage douce côté abordage.
- Baies et criques creusées en gaussiennes angulaires, secteur de
  falaise à profil raide dos au centre de la carte, crête et pics
  gaussiens type mogotes de Cuba sur l'île nord.
- Lagon intérieur sur l'île sud : cuvette à -1,15 m, bourrelet,
  passe ouverte vers la plage, récif annulaire bas.
- Tablier sous-marin en pente douce : -0,5 m à 0,1 r du rivage,
  -2 m vers 1,3 r, -9 m vers 2 r, puis fond global. Récifs et
  hauts-fonds hors cercle gameplay toujours sous -1,4 m, quille
  des navires à -0,5 m.
- Terre émergée contenue dans le cercle gameplay `(pos, r)` :
  rayon terrain 0,94 r, déformation de côte au plus 0,05. Les
  coques bloquées à r + 5 ne traversent jamais la plage.

Archétypes, un par île : `cretes` au nord, `lagon` au sud, `baie`
au sud-ouest, `falaise` au nord-est, `caye` longue et basse type
Nassau à l'ouest et à l'est, `crique` au centre, `jungle` et
`rocheuse` aux coins, `fort` pour les deux bases, plateau exact
historique conservé dans l'enceinte.

## Vie sur les îles

- Biomes par hauteur, pente et sécheresse : plage, palmeraie,
  jungle, zone sèche, roche. Le shader de terrain teinte selon
  les mêmes seuils, sécheresse peinte dans `COLOR.a`.
- Chemin de la plage d'abordage au point d'intérêt, lacets doux,
  relief aplani à transition large, terre battue peinte dans
  `COLOR.r`, pente mesurée sous 0,95 partout par le test dédié.
- Points d'intérêt fusionnés dans le builder de l'île : vigie sur
  pilotis, ruine de pierre, campement avec tente et feu. Colliders
  cohérents avec les structures. Le butin pose ses coffres d'île
  au point d'intérêt, au bout du chemin, nom du lieu sur la carte.
- Cartes : minimap et carte en main dessinent le contour de côte
  réel échantillonné à hauteur 0, passe du lagon comprise, plus
  des cercles. Émetteurs de rivage sur le point du contour le plus
  proche de la caméra. Écume du shader d'eau sur le rayon de côte
  réel maximal.

## Fond marin et plongée

- Un mesh de fond global, une grille 72 x 72, un MeshInstance,
  aucun caster d'ombre. Il passe sous les tabliers, qui le
  rejoignent en hauteur : aucune marche au bord des îles.
- Coraux branchus, éponges, algues et rochers low-poly fusionnés
  par île sur le tablier, entre -0,7 et -6,5 m.
- Shader de terrain partagé îles et fond : sable qui passe du
  turquoise pâle du lagon au bleu-vert sombre avec la profondeur,
  rides de sable, caustiques simples animées sur le sable peu
  profond, fondues avec la profondeur et absentes de la roche.
- Eau plus transparente sur le tablier pour laisser voir sable,
  lagon et coraux, surface claire et lisible vue par en dessous.
- Brouillard sous-marin sur le même `Environment` que le cycle :
  couleur turquoise qui s'assombrit avec la profondeur de caméra,
  distance de brouillard resserrée de 68 à 42 m, valeurs de
  surface restaurées exactement à la sortie de l'eau.
- Plongée franche à -6,8 m au lieu de -3,4 m, bornée par le fond
  réel partout, souffle inchangé. Un coffre coulé repose sur le
  sable du tablier peu profond au lieu de disparaître à -7 m.
- Falaise infranchissable à pied : montée bornée par mètre
  horizontal, marche franche de terrasse ou de quai reconnue à
  son plat derrière, rochers franchissables exemptés, glissement
  le long de la paroi. Le chemin et la plage restent la voie.

## Performance

Garde-fou `perf_smoke.gd` respecté sans relever les seuils, fusion
statique partout : un mesh de terrain et un builder végétation,
coraux et point d'intérêt par île, un mesh de fond global.
Compensations : touffes d'herbe moins nombreuses et lames plus
larges, palmes en 3 segments au lieu de 4, feu de camp en couleur
vive dans le builder au lieu d'un matériau émissif par île.
Mesures dans le rapport de la branche, seuils 850 MeshInstance,
600 000 triangles, 650 casters.

## Tests et captures

- `godot_project/tests/iles_fond_tests.gd` : archétypes, terre
  contenue dans le cercle, côtes irrégulières, continuité des
  profils, raccord au fond, sommets de mesh égaux à la hauteur
  analytique, lagon, falaise, baie, chemins, points d'intérêt au
  sol, biomes, colliders, navmesh de fort, spots de butin, sol
  joueur cohérent, plongée et remontée, brouillard sous-marin et
  restauration, falaise non remontée à pied.
- `godot_project/tests/capture_iles.gd` : aériennes par
  archétype, fort, archipel entier, sol plage, chemin et vigie,
  sous-marin coraux, lagon et fond, transition plage. Sortie dans
  `~/workspace/pirates-fps/captures/iles/`.

## Limites

- L'écume de rive du shader d'eau reste un cercle par île, rayon
  de côte réel maximal : dans une baie profonde, la bande d'écume
  ne suit pas le fond de la baie au mètre près.
- Les tabliers d'îles voisines se croisent sous l'eau en seuil de
  sable naturel ; le sol analytique prend le maximum, le croisement
  des meshes se voit comme une crête de sable, pas comme une coupe.
- Pas d'érosion hydraulique ni de rivières : le relief vient du
  bruit fractal, des crêtes et des pics, pas d'une simulation.
- Caustiques procédurales simples, pas de réfraction ni de rayons
  de lumière volumétriques, pour tenir le web et le garde-fou.
