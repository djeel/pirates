# Update Butin et renommée, intégration finale

Quatre blocs fusionnés séquentiellement dans main au-dessus de
`8819bd9` : butin `b3b795a`, renommée `102ae04`, mer vivante
`c61964f`, équilibrage `0a9090e`. Détail par bloc :
`docs/BUTIN.md`, `docs/MER-VIVANTE.md`, `docs/EQUILIBRAGE.md`.
Ce fichier dit ce que l'intégration a décidé aux coutures, les
chiffres mesurés après fusion, et ce qui a été coupé.

## La boucle, en une manche

Manche de 8 minutes, premier équipage à 3 captures ou vainqueur
aux points au temps écoulé. Points : capture 150, or livré 1 par
pièce. Cinq coffres actifs brillent sur les îles neutres, les
rochers et l'épave ; la carte en main (roue Tab, clic droit)
marque d'une croix rouge le coffre prenable le plus proche, le
maudit en priorité. Coffre porté mains pleines, posé en cargaison
de pont, livré au fort. Cinq secrets d'îles en bonus, mouettes
au-dessus des grandes îles comme indice. Renommée : capture +60,
coffre +25 et 1 par 20 pièces, secret +10 et 1 par 20 pièces.
Titres : Mousse 0, Flibustier 40, Capitaine 100, Légende 200.
Meilleur titre et or total livré persistent en local
(`user://pirates_renommee.cfg`), jamais écrits en simulation.

## Décisions d'intégration

- **Source unique de l'or et de la renommée : `renommee.gd`.**
  Le bloc butin livrait avec son propre compteur et sa propre
  échelle de titres ; les deux sont retirés. La livraison
  physique appelle `main.butin_deliver_chest(team, "coffre_<id>")`,
  comptabilité seule, une fois par coffre ; message, pièces et
  gerbe restent au bloc butin selon la source (joueur, bot,
  équipage). `butin.or_equipe` et `butin.renommee` sont un miroir
  lecture seule synchronisé, pour les tests et suffixes.
- **Secrets par la même voie.** `mer.secret_delivered` est
  connecté dans main vers `butin_add_gold(0, valeur, 10 +
  valeur/20)`. `mer.gold_secrets` reste un sous-total de secrets,
  pas un second compteur d'équipe. Mains pleines de coffre, le
  secret refuse le ramassage ; le secret en poche n'empêche pas
  de prendre un coffre.
- **La croix pointe les vrais coffres.** Chaque coffre physique
  s'enregistre via `butin_register_chest` à l'apparition, puis
  position et état sont resynchronisés à chaque update. Actif
  pour la croix seulement quand prenable (sol, flotte, coulé
  récupérable) : porté, en cargaison ou livré, la croix vise un
  autre coffre. Le maudit est marqué, donc prioritaire : c'est le
  gros pari, la carte le signale comme son murmure le signale.
  Les trois coffres de rumeur du bloc renommée sont retirés,
  au démarrage comme au restart.
- **Une seule échelle de titres.** Mousse, Flibustier, Capitaine,
  Légende partout, y compris `butin.title_for`. L'échelle
  Moussaillon, Marin confirmé, Corsaire, Terreur des mers du bloc
  butin est abandonnée.
- **Or affiché une fois.** La bannière de score ne porte plus de
  suffixe OR ; la ligne de contexte dit or et renommée, la carte
  dit le reste, rien de permanent. Pause et fin relisent la même
  source.
- **`loot_points` rempli depuis les coffres actifs.** Avant
  chaque `Logic.assign_roles`, main remplit `loot_points` depuis
  `butin.loot_points()` : coffres prenables, point d'approche en
  eau libre pour ceux à terre, `taken` si réservé, visé par un
  équipage, ou maudit (les bots navires refusent le maudit). Le
  rôle `butin` de l'équilibrage est converti par le bloc butin en
  vrai chasseur : prise à portée de chaloupe, retour, livraison,
  abandon si le CTF reprend la main. Un seul chasseur par équipe,
  cooldown d'équipe respecté des deux côtés ; le rôle en trop
  redevient attaquant.
- **Minuteur cohérent en simulation.** Le contrôle des 480 s
  tourne aussi en bots contre bots ; `sim_bots.gd` lit le
  vainqueur aux points, égalité comprise, et imprime or et
  points par manche. La persistance n'est jamais écrite en
  simulation.
- **Chasse bot raréfiée, mesurée.** Première simulation intégrée,
  3 manches : or bot de 516 à 1 394 par équipe, le butin écrasait
  les captures aux points. Cadence corrigée : première chasse
  après 45 à 60 s, 150 à 210 s de repos après une livraison bot,
  probabilité d'assignation 0,15 par seconde de contrôle, rayon
  150 m. Objectif tenu ci-dessous : 1 à 3 coffres bot par équipe
  et par manche, le joueur fait la différence.

## Chiffres mesurés après intégration

Simulation bots contre bots, difficulté normale, graines du bloc
équilibrage, minuteur 480 s, 6 manches :

| Manche | Score | Or V/R | Points V/R | Fin | Durée |
|---|---|---|---|---|---|
| 1 | 1:3 | 224/112 | 374/562 | captures | 341 s |
| 2 | 3:0 | 138/121 | 588/121 | captures | 280 s |
| 3 | 3:1 | 125/94 | 575/244 | captures | 452 s |
| 4 | 3:1 | 131/95 | 581/245 | captures | 302 s |
| 5 | 2:3 | 223/184 | 523/634 | captures | 458 s |
| 6 | 2:1 | 193/399 | 493/549 | temps | 480 s |

6 manches décidées sur 6, 3 victoires partout, durée moyenne
385 s, médiane 452 s, de 280 à 480 s. La manche 6 est le cas
voulu par le design : au temps écoulé, l'or rouge renverse une
capture d'écart. Vitesse moyenne des bots 10,4 m/s, 3 % des
échantillons sous 2 m/s, rôle butin 1 % des échantillons.

Gate headless complète, Godot 4.4.1 : run_tests, orientation
(50 checks), cycle et rochers, renommée (44), butin (52), mer
vivante, intégration butin (25, nouveau), perf, ui, boucle,
navire, audio et collisions. Perf : 838 MeshInstance pour un
seuil de 850, 551 322 triangles, 553 casters. La marge perf est
mince, 12 instances : tout ajout visuel futur doit fusionner.

Captures finales relues, 1280x720, état réel intégré :
`captures/butin-renommee/` hors dépôt, script
`tests/capture_integration.gd` dans le dépôt. Coffre porté mains
pleines sur le pont, carte croix sur le vrai coffre_2 à 157 m
pour 105 or après une livraison réelle de 127 or, mouettes sur
île à butin en qualité haute, fin au temps 560:510 avec titre
Flibustier. La relecture a trouvé un vrai bug, corrigé : finir
la manche carte levée laissait la carte derrière l'écran de fin.

## Références

Sea of Thieves pour la boucle trésor : reflet visible de loin,
portage mains pleines, cargaison de pont, livraison au fort,
carte en main à la croix, renommée et titres. Le CTF d'origine
reste le cœur : drapeau, armes, menus, HUD épuré, roue Tab,
direction low-poly. Rien de permanent à l'écran : or et
renommée vivent en bannière contextuelle, sur la carte, en pause
et en fin de manche. Le minuteur ne paraît que sur la carte et
en dernière minute.

## Coupes et limites assumées

- Pas de creusage : le coffre se prend au sol, la croix guide,
  la pelle attendra une update qui la justifie.
- Prise bot abstraite, chaloupe implicite à portée de côte ;
  pas de matelot qui débarque visuellement. L'équipage adverse
  ne vole pas un coffre posé sur le pont du joueur.
- Les bots ignorent les secrets, comme les bananes des forts.
  Le secret ne bloque ni sprint ni armes, c'est un bonus en
  poche, seul le coffre prend les mains.
- Pas de raie, la tortue suffit. Mouettes sur les grandes îles,
  pas sur un coffre précis : l'indice dit l'île, la croix dit
  le coffre.
- Tactile : prise et livraison par les boutons existants,
  lâcher le coffre n'a pas de bouton dédié.
- Échantillon de simulation de 6 manches en normal : les durées
  et l'or sont indicatifs, pas des probabilités. Le joueur
  humain, qui débarque à pied et sert ses canons à la main,
  n'est pas simulé ; la durée réelle dépendra de son rythme.
- Multijoueur toujours non rebranché, prototype relais Rust
  prouvé mais non hébergé, décision d'hébergement en attente.
