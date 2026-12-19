# Équilibrage des manches et des bots

Update « Butin et renommée », bloc équilibrage, branche
`swarm-equilibrage` depuis `8819bd9`. Objectif : des manches CTF
décidées en 5 à 8 minutes en simulation bots contre bots, sans
rendre le jeu trivial pour le joueur. Armes d'origine inchangées :
pistolet, Eye of Reach, sabre, canons et leurs dégâts n'ont pas
bougé. Aucun visuel touché, donc pas de capture à relire.

## Méthode

Simulation existante `godot_project/tests/sim_bots.gd`, vrai jeu en
headless, dt fixe 1/30, graines fixes par manche, adresses des bots
et phase du vent randomisées par manche. Instrumentée pour ce bloc :
prises de drapeau, pertes, retours, temps porté, temps de double
prise, attente du porteur à sa base, vitesse moyenne, part des
échantillons sous 2 m/s, manches décidées et durée médiane.
Avant : 6 manches plafonnées à 420 s par difficulté, code de
`8819bd9`, Godot 4.4.1. Après : 6 manches plafonnées à 600 s par
difficulté, plus 12 manches en normal pour la validation.

## Chiffres avant

| Difficulté | Décidées | Captures totales | Navires coulés | Vitesse moy. | Sous 2 m/s |
|---|---|---|---|---|---|
| facile | 0/6 | 4 | 54 | 4,6 | 47 % |
| normal | 0/6 | 2 | 87 | 4,5 | 52 % |
| difficile | 0/6 | 4 | 121 | 4,1 | 60 % |

En normal, 29 prises de drapeau pour 2 captures seulement : 25
pertes de drapeau, porteur coulé avant de marquer presque à chaque
fois. Aucune manche n'avait de vainqueur à 420 s, dans les trois
difficultés.

## Diagnostic, trois causes mesurées

1. **Navigation écrasée.** L'évitement d'îles ajoutait une répulsion
   de `(r + 30 - dist) * 3,4`, jusqu'à 102 m de vecteur parasite,
   dans toutes les directions, y compris depuis le fort qui contient
   la cible. Les bots orbitaient les îles : 52 % des échantillons
   sous 2 m/s en normal, vitesse moyenne 4,5 m/s pour une vitesse de
   croisière théorique proche de 20. Les collisions multipliaient
   aussi la vitesse par 0,55 à chaque frame de contact, soit une
   erre anéantie en une seconde contre une île.
2. **Double prise sans issue.** Après le premier correctif de
   navigation seul, les deux porteurs campaient à leur base en
   réparation permanente, régénérés plus vite qu'un intercepteur
   seul ne pouvait les couler : 5 167 s d'attente de porteur à la
   base sur 6 manches, 1 seule manche décidée sur 6.
3. **Bordées jamais présentées.** Les canons tirent par le travers,
   mais les bots visaient la position de leur cible : poursuite par
   la poupe ou charge de face, presque jamais de fenêtre de tir
   propre contre le porteur. Et la difficulté s'appliquait aux deux
   équipes, alliés du joueur compris : facile ne donnait aucun
   avantage net.

## Correctifs

- Évitement d'îles directionnel et borné : seulement les îles
  devant ou très proches, poussée plafonnée à 42, aucune répulsion
  de l'île qui contient la cible. Arrivée en roue libre à moins de
  7 m du point cible, patrouille du défenseur par waypoint au lieu
  d'un point sinusoïdal, réparation à l'arrêt dans l'anneau.
  Amortissement de collision par seconde et non par frame.
  Manoeuvre des bots plus franche : barre, gaz en virage, accélération.
- Double prise : l'escorte devient second intercepteur des deux
  côtés, le porteur en attente tient une patrouille avancée devant
  son fort au lieu de camper, et aucun porteur ne se répare à la
  base. Drapeau à la mer : retour automatique après 35 s sans
  reprise (`FLAG_RETURN_TIME`). Voleur en approche finale sans
  porteur allié : second intercepteur aussi.
- Station de bordée : à portée, intercepteur, escorte, défenseur et
  couverture visent un poste parallèle à la cible, décalé sur le
  bord où ils se trouvent déjà. Les deux intercepteurs se répartissent
  les deux bords.
- Raid coordonné : équipe au complet et drapeaux à la maison, un bot
  en rôle `abordage` épingle le défenseur ennemi près de son fort en
  station de bordée pendant que l'attaquant court le drapeau et que
  le défenseur tient le fort.
- Vitesse des bots 22 > 23,5 de base, bonus porteur 1,10 > 1,12. Le
  navire du joueur reste à 24 pleine voile : en normal, un bot moyen
  reste plus lent que le joueur, un porteur bot le rattrape à peine.
- Respawn bot 4 > 8 s, joueur inchangé à 4 s : un défenseur coulé
  crée enfin une fenêtre d'abordage.
- Difficulté seulement pour les rouges, alliés toujours en normal,
  y compris gardes de fort et matelots. Facile adouci (vitesse 0,86,
  dispersion 1,7, réaction 0,6), difficile resserré (1,08, 0,6, 1,45,
  agressivité 1,3 donc aucun défenseur passif).

## Chiffres après

| Difficulté | Décidées | Durée moy. | Médiane | Victoires V/R | Captures | Coulés | Vitesse moy. | Sous 2 m/s |
|---|---|---|---|---|---|---|---|---|
| facile | 6/6 | 321 s | 338 s | 4/2 | 22 | 85 | 10,5 | 3 % |
| normal | 6/6 | 375 s | 352 s | 4/2 | 27 | 133 | 10,4 | 4 % |
| difficile | 5/6 | 397 s | 362 s | 2/3, 1 nul à 600 s | 25 | 173 | 10,6 | 4 % |

Validation normal sur 12 manches, mêmes graines prolongées :
11 décidées sur 12, durée moyenne 383 s, médiane 352 s, durées de
227 à 600 s, victoires violets 8, rouges 4, captures 30 contre 20,
284 navires coulés, vitesse moyenne 10,4, 4 % sous 2 m/s. La seule
manche non décidée finit à 1:2 au plafond de 600 s.

Le gradient de difficulté est lisible : les violets gagnent en
facile et en normal, les rouges prennent l'avantage en difficile,
et les manches durent plus longtemps quand l'adversaire est plus
fort. En normal, les durées vont de 274 à 530 s, centrées sur
5 à 7 minutes. Le temps d'attente du porteur à sa base tombe de
5 167 s (navigation seule) à 44 s sur 6 manches en normal.

## Hook butin

Objectif secondaire prêt pour le système de butin, sans couplage :
`main.gd` expose `loot_points`, un tableau d'entrées
`{pos: Vector2, value: float, taken: bool}` que le système de butin
remplit. `Logic.assign_roles` reçoit ce tableau en paramètre
optionnel. Un butin de valeur 50 ou plus, à moins de 170 m d'un bot
libre, drapeaux à la maison et équipe au complet, détourne ce bot
en rôle `butin` : il navigue vers le point, les deux autres tiennent
défense et attaque. Jamais pendant une prise, une double prise ou
une interception. Si `loot_points` est vide, comportement inchangé.
La collecte elle-même, la valeur et la renommée restent au système
de butin. Branché à l'intégration : `loot_points` est rempli
depuis les coffres actifs avant chaque assignation, le rôle
`butin` devient un vrai chasseur du bloc butin, un seul par
équipe. Voir docs/BUTIN-ET-RENOMMEE.md.

## Limites

- Simulation bots contre bots uniquement : le joueur humain, qui
  débarque à pied dans le fort et sert ses canons à la main, n'est
  pas simulé. La durée réelle avec Jules dépendra de son rythme.
- Échantillons de 6 manches par difficulté, 12 en normal : les
  écarts de victoires restent indicatifs, pas des probabilités.
- En difficile, une manche sur 6 a atteint le plafond de 600 s à
  2:2. C'est le prix d'un adversaire qui intercepte bien, assumé.
- Le rôle `retour` reste rare en échantillon : le retour automatique
  à 35 s et la reprise par l'attaquant règlent la plupart des
  drapeaux tombés avant qu'un retour dédié soit nécessaire.
- Les gardes de fort suivent la difficulté par équipe, mais leur
  nombre, leur vie et leurs dégâts n'ont pas été retouchés : le
  blocage venait des navires, pas des gardes.
