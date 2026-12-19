# Performance, mesures

## Correction fusion viewmodel, 2026-12-19 soir

La fusion statique des items en main depuis la caméra sortait les
pièces de leurs noeuds d'item : 17 meshes anonymes toujours
visibles, tous les items superposés en main. Fusion désormais par
item, sous le noeud de visibilité de chaque item, seuil 2 pièces
par matériau pour compenser. Mesuré par `perf_smoke.gd` en
normale : 843 MeshInstance, 551 322 triangles, 553 casters, sous
les seuils 850, 600 000 et 650. Un seul item visible à la fois,
prouvé par `tests/viewmodel_items_tests.gd` dans tous les états
(armes 1 2 3, roue Tab, X, B, station, mort, coffre porté).

## Passe optimisation mesurée, 2026-12-19

Base : main commité d8f9d87 (merge orientation), avant intégration
des stations et items refaits. Godot 4.4.1, GL Compatibility, Jolt,
partie bots contre bots. `perf_report.gd` rapporte maintenant aussi
les MeshInstance, triangles et casters d'ombre par catégorie.
`perf_smoke.gd` verrouille les seuils, `perf_capture.gd` refait les
mêmes cadrages avant/après pour la non-régression visuelle.

Constat avant passe : 600 MeshInstance, contre 278 la veille. Deux
postes expliquent l'essentiel. Les échelles de navire, 44 petites
pièces par navire soit 264 MeshInstance, cylindres aux 64 segments
par défaut de Godot. Et les items de viewmodel, 72 pièces et
110 102 triangles aux mêmes segments par défaut, presque toutes
invisibles à un instant donné.

Changements, dans `main.gd` seulement, après `fps.setup` :
plafond de segments sur les primitives de navire (cylindre 10,
sphère 12x8) et de viewmodel (20, 16x8), fusion par matériau des
pièces statiques sous les racines anonymes de navire (les racines
nommées stations/items et les noeuds à script sont exclus, mesh
fusionné partagé entre les 6 navires), ombres coupées pour
l'écume plate et les pièces émissives (lanternes, fenêtres,
pointes de bouées). La végétation et les rochers des îles sont
déjà fusionnés par île et cullés par distance de détail : les
instancier serait un recul, rien à gagner là.

Statique headless, 60 frames après chauffe :

| Qualité | MeshInstance avant > après | Triangles avant > après | Casters avant > après |
| --- | ---: | ---: | ---: |
| basse | 600 > 342 | 530 055 > 274 935 | 582 > 308 |
| normale | 600 > 342 | 571 271 > 316 151 | 582 > 308 |
| haute | 600 > 342 | 628 871 > 373 751 | 593 > 319 |

Surfaces 594 > 336, meshes uniques 523 > 260, noeuds 1 150 > 892.
Par catégorie en normale : navires et bots 481 > 223 MeshInstance
et 340 286 > 180 878 triangles, items viewmodel 110 102 > 14 390
triangles à 72 pièces inchangées, îles 101 597 triangles inchangés
(déjà fusionnés), forts et navigation inchangés en triangles.

Rendu Xvfb 640x360, 30 frames après 60 de chauffe, mêmes
conditions avant/après. Rendu logiciel sans GPU : les draw calls
et primitives sont des compteurs moteur valables partout, les
millisecondes ne disent rien du FPS sur une vraie machine et la
machine était partagée avec d'autres travaux pendant la mesure.

| Qualité | Draw calls avant > après | Primitives avant > après | ms/frame logiciel avant > après |
| --- | ---: | ---: | ---: |
| basse | 132 > 109 | 114 124 > 100 357 | 336 > 391 |
| normale | 691 > 383 | 507 248 > 316 855 | 1 680 > 700 |

En basse, sans ombres et avec culling de frustum, une partie des
échelles était déjà hors champ : le gain y est plus petit, et le
temps logiciel y est noyé dans le bruit de charge. En normale, le
poste dominant reste les ombres directionnelles en 4 splits :
chaque caster visible est redessiné dans les splits, d'où le poids
des 274 casters supprimés. Temps de frame headless (logique CPU
seule) non discriminant sous charge partagée : avant 11,9 et
20,1 ms, après 15,5 et 19,7 ms, en alternance mêmes conditions.

Captures de non-régression relues, mêmes cadrages avant/après
(pont et fort, échelle du grand mat, arche et île, cabestan et
viewmodel pistolet) : aucun changement visible, facettes des
barreaux et du canon du pistolet inchangées à l'écran.

Ce qui reste coûteux, par ordre : les ombres 4 splits en normale
et haute, l'océan (73 728 triangles en normale, 131 072 en haute,
cellule de 6,4 m pour une houle la plus courte de 9,5 m, réduire
la subdivision changerait la houle visible), la végétation des
îles (101 597 triangles, cullée au-delà de 430 m en normale), les
voiles en shader par navire (30 planes, non fusionnables, le
shader déforme en espace local). Limites : aucune mesure GPU ou
navigateur, viewmodel invisible en partie bots donc son gain est
compté en triangles statiques et en ombres, pas en draw calls
mesurés, et les stations/items en cours d'intégration ajouteront
des pièces que `perf_smoke.gd` surveillera.

Relancer :

```bash
godot --headless --path godot_project -s tests/perf_report.gd -- normale 60
xvfb-run godot --path godot_project --resolution 640x360 -s tests/perf_report.gd -- normale 30
godot --headless --path godot_project -s tests/perf_smoke.gd
PERF_CAP_DIR=/tmp/perf-cap xvfb-run godot --path godot_project --resolution 960x540 -s tests/perf_capture.gd
```

## Passe bots et web, 2026-12-18 au soir

Godot 4.4.1, GL Compatibility, Jolt. Mesures statiques headless
avec `godot_project/tests/perf_report.gd`, 30 frames après chauffe,
partie bots contre bots. En headless, draw calls, primitives et
objets valent zéro : seuls noeuds, meshes, surfaces, triangles,
particules maximales et mémoire statique sont rapportés. Aucun FPS
GPU ou navigateur n'est revendiqué ici.

| Qualité | Noeuds | MeshInstance | Visibles | Surfaces | Triangles statiques | Mémoire statique |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| basse | 643 | 278 | 234 | 272 | 334 563 | 123,8 Mo |
| normale | 643 | 278 | 234 | 272 | 375 779 | 124,8 Mo |
| haute | 643 | 278 | 234 | 272 | 433 379 | 127,8 Mo |

Avant cette passe, mêmes compteurs statiques : 1 082 noeuds,
712 MeshInstance, 706 surfaces, 528 571 triangles en basse et
608 827 en normale, 135,0 et 138,3 Mo de mémoire statique. Les
MeshInstance par navire passent de 74 à 26 par fusion des
échelles et de la barre en meshes partagés. Les 18 corps de bots
passent de 9 pièces chacun à un mesh à couleurs de sommets
partagé par équipe.

Presets : basse océan 128, particules 0,45, sillage reconstruit
toutes les 0,20 s, détail 260 m, plancher dynamique 0,45, sans
ombres, glow ni MSAA. Normale océan 192, particules 0,75,
sillage 0,11 s, détail 430 m, plancher 0,55, MSAA 2x. Haute
océan 256, particules 1, sillage 0,07 s, détail sans limite,
plancher 0,70, MSAA 4x. La végétation des îles ne projette
d'ombre qu'en haute.

Export web local hors commit : index.pck de 1 522 224 à
1 329 200 octets, gzip de 1 443 056 à 1 291 891 octets.
index.wasm inchangé, 43 699 190 octets, 9 458 627 gzip. Le pack
exclut musique, tests et archives legacy inutilisées au runtime.

Relancer :

```bash
godot --headless --path godot_project -s tests/perf_report.gd -- basse 30
godot --headless --path godot_project -s tests/perf_report.gd -- normale 30
godot --headless --path godot_project -s tests/perf_report.gd -- haute 30
```

## Mesures passe 10

Date : 2026-12-17. Godot 4.3, GL Compatibility.
Outil : `godot_project/tests/perf_report.gd`, partie bots contre bots,
30 frames mesurees apres 60 frames de chauffe, en 640x360 sous Xvfb.

Attention : Xvfb rend en logiciel, sans GPU. Les millisecondes par
frame ci-dessous ne disent rien du FPS sur une vraie machine, elles
servent a comparer les niveaux de qualite entre eux. Les draw calls,
primitives et triangles, eux, sont des compteurs du moteur et restent
valables partout.

## Resultats mesures

| Qualite | Draw calls / frame | Primitives / frame | Objets / frame | ms / frame (logiciel) |
| --- | ---: | ---: | ---: | ---: |
| basse | 216 | 169 778 | 396 | 129,5 |
| normale | 705 | 748 736 | 885 | 737,9 |
| haute | 760 | 1 335 393 | 940 | 787,8 |

La qualite haute a ete mesuree avant le retrait de l'ocean des splits
d'ombre, son chiffre de primitives est donc surestime par rapport aux
deux autres.

Statique, toutes qualites : 318 noeuds, 178 MeshInstance, 172 surfaces,
24 emetteurs de particules, 1 524 particules au maximum, environ
44 Mo de memoire statique. Triangles statiques : 224 285 en basse
(ocean subdivise 160), 304 541 en normale et haute (ocean 256, dont
131 072 pour le seul plan d'eau).

## Ce que la passe 10 a change

- Fusion des pieces statiques de chaque navire par materiau, canons
  fusionnes par bord avec recul conserve : 56 MeshInstance par navire
  avant, 20 apres. Total scene : 396 avant, 178 apres.
- Draw calls en qualite basse : 375 avant fusion, 216 apres, mesures
  dans les memes conditions de partie.
- Ocean sorti des 4 splits d'ombre : primitives par frame en qualite
  normale de 1 277 004 a 748 736, soit 41 % de moins.
- Minimap redessinee a 12 Hz au lieu de chaque frame.
- Trois niveaux de qualite dans les reglages, appliques a chaud :
  basse coupe ombres, glow et MSAA et subdivise l'ocean a 160 ;
  normale est le reglage par defaut ; haute pousse ombres, glow,
  brouillard et MSAA 4x.

Le poste dominant en normale et haute reste les ombres directionnelles
en 4 splits : chaque objet visible est redessine dans les splits. Sur
un GPU reel c'est le comportement normal de Godot, sur une machine
faible la qualite basse supprime ce poste entier.

## Exports mesures

- Web : 63 Mo au total, dont index.wasm 35,4 Mo et index.pck 29,8 Mo.
  Le pck contient les 4 pistes de musique et les sons d'origine.
- Linux : 92 Mo au total, binaire 66,1 Mo et pirates.pck 29,8 Mo.
  Binaire lance et verifie sous Xvfb, sortie propre apres 30 frames.

## Relancer les mesures

```bash
godot --headless --path godot_project -s tests/perf_report.gd -- normale 30
xvfb-run godot --path godot_project --resolution 640x360 -s tests/perf_report.gd -- basse 30
```

En headless, seuls les compteurs statiques sont valables, les draw
calls y valent zero.
