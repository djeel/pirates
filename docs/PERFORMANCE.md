# Performance, mesures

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
