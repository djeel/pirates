# Multijoueur Pirates, évaluation du 2026-12-19

Statut : évaluation et prototype de transport uniquement. Rien n'est
branché dans le jeu publié, ni `fps.gd` ni `main.gd` n'ont été touchés
dans cette passe. Le prototype vit dans `server/`, sur la branche
`multi-eval`.

## Résumé de la recommandation

Oui, un backend Rust est une bonne pièce du puzzle, mais pas pour la
raison qu'on imagine : le transport est la partie facile et presque
gratuite, prouvée par le prototype ci-dessous. Le vrai travail est
l'autorité de partie, la synchronisation et la latence ressentie.

Recommandation en deux temps :

1. **V1 jouable : serveur Godot headless autoritaire en WebSocket**,
   un processus par partie, avec un petit service Rust autour pour les
   rooms, les codes d'invitation, les jetons de reconnexion et le
   pool de processus. La simulation, les bots et les règles existent
   déjà en GDScript et tournent déjà en headless dans les tests. On ne
   réécrit pas le jeu pour le mettre en réseau.
2. **Migration Rust autoritaire seulement si les chiffres le
   demandent** : plus de 15 parties simultanées régulières sur le VPS,
   CPU serveur saturé, ou matchmaking public avec anti-triche strict.
   Le protocole et le client écrits en V1 restent valables, seule la
   simulation change de langage.

Alternative assumée : si l'objectif est d'abord de construire un vrai
backend Rust durable, porter la simulation en Rust dès le départ est
l'architecture finale la plus propre, mais elle coûte environ deux à
trois fois le temps de la V1 Godot et crée un risque de divergence de
gameplay entre GDScript et Rust. Chiffres en section 4.

Ce qu'il ne faut pas faire : un relais Rust seul avec des clients qui
s'envoient leurs positions en se faisant confiance. C'est rapide à
écrire, le prototype le montre, mais triche triviale, drapeau et tirs
contestables, et la partie meurt si l'hôte ferme son onglet. Acceptable
entre amis en prototype privé, pas comme multijoueur public.

## 1. Point de départ vérifié dans le dépôt

Faits relevés sur `main` au commit `d8f9d87`, le 2026-12-19 :

| Élément | État actuel |
| --- | --- |
| Client | Godot 4.4, export web sans threads, GitHub Pages, aucun en-tête COOP/COEP |
| Partie | Solo contre bots, 6 navires en 3 contre 3, un seul navire humain |
| Équipages | 18 bots à pied, 2 par navire et 3 par fort, IA dans `fps.gd` |
| Règles | Drapeaux, score, rôles bots dans `logic.gd`, fonctions pures testées |
| Simulation | `main.gd` 4161 lignes, `fps.gd` 2601 lignes, simulation et rendu mélangés dans `_process(dt)` à dt variable |
| Headless | Le mode `player_is_bot` fait déjà tourner une partie bots contre bots sans joueur, à dt fixe 1/30, dans `tests/sim_bots.gd` |
| Ancien réseau | `NetworkManager.gd` d'origine en ENet UDP port 1234, exclu de l'export web, non branché |
| Menu | Cartes Héberger et Rejoindre présentes, champ adresse IP décoratif, message honnête « pas encore rebranché » |
| Monde | Bases à -190 et 190, monde de 520, navire à environ 22 m/s maximum, boulet à 52 m/s, vie 2,6 s, bordée de 3 boulets, rechargement 2,4 s joueur et environ 3,7 s bots |
| Mémoire | Mémoire statique headless mesurée entre 123,8 et 135 Mo pour le client, voir `docs/WEB.md` |

Deux conséquences directes. D'abord, le champ IP du menu ne servira
probablement pas tel quel : en web, on rejoint un serveur `wss://`
connu avec un code de room, pas une IP de capitaine. Ensuite, le mode
simulation headless existant est un atout réel pour l'option Godot
serveur, à condition de séparer le tick de simulation du rendu.

## 2. Contrainte navigateur, non négociable

- Un export web Godot ne peut pas utiliser ENet : pas de sockets UDP
  ni TCP bruts dans un navigateur. La documentation Godot 4.4 le dit
  plainement, seuls HTTP, WebSocket en client et WebRTC sont
  supportés. Il n'existe donc pas de « ENet sur WebSocket » : on
  remplace le transport ENet par `WebSocketMultiplayerPeer`, l'API
  haut niveau Godot (RPC, synchronisation) reste la même au-dessus.
- Un navigateur ne peut pas écouter de connexions entrantes. Un bouton
  Héberger en web veut dire « créer une room », jamais « devenir le
  serveur réseau ». Il faut donc toujours une machine quelque part :
  serveur dédié, relais, ou signalisation WebRTC.
- La page du jeu est servie en HTTPS, la connexion doit donc être en
  `wss://` avec un certificat valide. Un `ws://` public sera bloqué
  comme contenu mixte. Concrètement : un nom de domaine ou
  sous-domaine, un reverse proxy type Caddy avec Let's Encrypt
  automatique, et le service derrière en local.
- WebSocket passe sur TCP : livraison fiable et ordonnée, mais un
  paquet perdu bloque tout ce qui suit jusqu'à retransmission
  (head-of-line blocking). Les RPC « unreliable » de Godot sur
  WebSocket restent ordonnés par TCP. Pour un jeu naval lent, c'est
  acceptable. Pour les tirs première personne, il faut de la
  compensation de latence côté serveur, section 5.
- WebRTC data channels offrent l'unreliable non ordonné, donc une
  meilleure latence sous perte de paquets, au prix de la
  signalisation, de STUN, de TURN pour les NAT stricts et d'une
  autorité hébergée chez un joueur.

## 3. Ce qu'il faut synchroniser, et combien ça pèse

Modèle retenu pour le chiffrage, valable pour toutes les options :
tick de simulation serveur 30 Hz (déjà le dt de `sim_bots.gd`),
snapshot d'état 20 Hz, équipages à 10 Hz, événements fiables séparés,
entrées client 30 Hz. Les humains remplacent des bots sur les 6
navires existants, jusqu'à 3 contre 3, les bots complètent. Un
humain qui se déconnecte laisse son navire à un bot après un délai de
grâce de 30 à 60 s, avec jeton de reconnexion.

| Entité | Autorité | Rythme | Contenu | Côté client |
| --- | --- | --- | --- | --- |
| Navires, 6 | Serveur | Snapshot 20 Hz, environ 32 octets par navire | Position, vitesse, cap, coque, voiles, rechargements, ancre, eau, naufrage | Interpolation 100 à 150 ms, prédiction pour le sien |
| Joueurs à pied, 6 max | Serveur | Snapshot 20 Hz, environ 24 octets | Position, yaw, pitch, mode pont ou nage, arme, vie, navire de référence | Prédiction locale, interpolation pour les autres |
| Stations | Serveur | Événements fiables | Barre, voiles, ancre, canon, réparation, seau : qui occupe quoi | Demande d'interaction, le serveur arbitre les conflits |
| Boulets | Serveur | Événement de tir fiable, pas de snapshot | Origine, vitesse, équipe, tick de départ, 3 boulets par bordée | Balistique visuelle locale, impact confirmé par événement serveur |
| Tirs pistolet et Eye of Reach | Serveur | Événement fiable | Origine, direction, tick client | Traceur immédiat, touche décidée par le serveur avec retour arrière borné |
| Équipages bots, 18 | Serveur | Snapshot 10 Hz, environ 12 octets par bot | Position locale ou monde, cap, vie, état | Interpolation, tirs en événements |
| Drapeaux, 2, et score | Serveur | Événements fiables plus état dans le snapshot | Porteur, position si tombé, score, vainqueur | Affichage, jamais de décision locale |
| Vent, phase du jour | Serveur | Graine et tick de départ, correction rare | Le client dérive le reste | Aucun flux continu |
| Ramassages, bananes et munitions | Serveur | Événements fiables | Pris, réapparu | Affichage |

Bande passante estimée, snapshot binaire compact :

- Navires, joueurs, drapeaux, en-tête : environ 372 octets à 20 Hz,
  soit 7,4 Ko/s par client.
- Équipages : environ 216 octets à 10 Hz, soit 2,2 Ko/s.
- Événements, tirs, impacts, présence : environ 0,5 Ko/s en moyenne.
- Surcoût WebSocket, TLS et TCP sur de petits messages : environ
  1,4 Ko/s.
- **Total descendant : environ 11 à 12 Ko/s par client, environ
  250 Mo par heure de partie complète à 6 clients côté serveur.**
  En JSON texte, compter 3 à 5 fois plus, environ 50 Ko/s par client :
  encore tenable, mais du CPU de parsing GDScript pour rien. Le
  prototype parle JSON pour être lisible, la production doit passer
  en binaire versionné.
- Montant par client : entrées 30 Hz d'environ 40 octets, environ
  1,2 Ko/s. Négligeable.

À titre de comparaison, 100 heures de partie complète représentent
environ 25 Go de trafic sortant serveur. C'est ce chiffre qui rend
l'hébergement presque gratuit en section 6.

Latence ressentie, budget honnête :

- Réseau France vers un serveur en France ou en Allemagne : RTT
  typique estimé 10 à 40 ms en fibre, 40 à 90 ms en mobile. À mesurer
  sur le serveur choisi, pas une promesse.
- Quantification tick et snapshot : en moyenne environ 50 ms ajoutées
  avant qu'une action distante soit visible, masquées pour son propre
  navire et son personnage par la prédiction locale.
- Tampon d'interpolation des entités distantes : 100 à 150 ms. Un
  navire distant à 22 m/s est donc dessiné environ 3 à 4 m derrière
  sa position vraie, de façon fluide et constante. Acceptable en
  naval, c'est le standard du genre.
- Boulets : l'événement de tir porte le tick serveur, le client
  simule la balistique en rattrapant le temps écoulé, pas d'attente
  du tampon d'interpolation. À 52 m/s, 100 ms valent 5,2 m, ce
  rattrapage est obligatoire.
- Tirs première personne : compensation par retour arrière du monde
  côté serveur, bornée à 150 à 200 ms. Au-delà, le tir est jugé au
  présent. C'est le point le plus sensible au ressenti.

## 4. Options comparées

Estimations en jours de développement concentré, tests inclus, hors
création de comptes d'hébergement. Ce ne sont pas des jours
calendaires : les playtests à plusieurs et l'intégration restent
séquentiels même avec du travail en parallèle.

### Option A, serveur Godot headless autoritaire, WebSocket

Le jeu lui-même, exporté en Linux dedicated server, lancé en
`--headless`, écoute en `WebSocketMultiplayerPeer`. Les clients web
s'y connectent en `wss://` via le reverse proxy. Un processus par
partie, pool de processus préchauffés géré par un petit service Rust
ou, au tout début, par systemd et des ports fixes.

- Autorité : serveur complet. Entrées seulement côté client, bots,
  boulets, drapeaux et score côté serveur.
- Réutilisation : maximale. Règles, IA bots, collisions et constantes
  restent en un seul endroit. Le mode `player_is_bot` prouve déjà
  qu'une partie tourne sans joueur humain.
- Travail réel : séparer le tick fixe 30 Hz du rendu dans un
  `_process` qui mélange aujourd'hui simulation, caméra, HUD, audio
  et timers ; entrées distantes par navire ; snapshot et
  interpolation ; prédiction locale ; stations arbitrées ; export
  dedicated server qui retire les visuels ; déploiement.
- Coût machine : mémoire par processus inconnue tant que l'export
  dedicated n'est pas mesuré. Budget de planification prudent : 150 à
  250 Mo par partie, en partant des 124 à 135 Mo mesurés pour le
  client headless. Sur un VPS 2 vCPU et 4 Go, hypothèse de travail de
  5 à 15 parties simultanées, CPU probablement limitant avant la RAM.
  C'est l'inconnue numéro un, à mesurer avant de s'engager, section 9
  étape 1.
- Faiblesses : un processus par partie à orchestrer, démarrage de
  processus à masquer par un pool, TCP et son head-of-line blocking,
  CPU GDScript. Aucun de ces points ne bloque à l'échelle d'un jeu
  entre amis ou d'une petite communauté.
- Estimation : 21 à 40 jours jusqu'à une bêta jouable à 2 à 6
  humains plus bots, durcissement public en plus, section 9.

### Option B1, relais Rust et hôte autoritaire

Le relais de `server/` en production : rooms, présence, relayage. Un
client hôte fait tourner la simulation solo actuelle, reçoit les
entrées des autres via le relais, diffuse les snapshots via le relais.
Avantage sur WebRTC : l'hôte n'envoie qu'une copie du snapshot au
relais, environ 12 Ko/s montant, au lieu d'une copie par pair.

- Autorité : le client hôte. Il peut tricher, son onglet en arrière
  plan ralentit ou gèle la simulation, sa fermeture termine la
  partie, il a l'avantage de latence zéro sur ses propres tirs.
- Coût machine : mesuré, environ 3,3 Mo de RAM pour le relais, une
  machine minuscule suffit pour des centaines de rooms.
- Estimation : relais de production 2 à 4 jours en plus du prototype,
  synchronisation hôte et clients 10 à 20 jours. Total 12 à 24 jours,
  le moins cher, avec un plafond de qualité bas et assumé.
- Verdict : bon mode « partie privée entre amis » si on le présente
  comme tel, mauvais fondement public. Une partie du travail client,
  snapshot et interpolation, est réutilisable ensuite.

### Option B2, backend Rust autoritaire complet

Axum pour le HTTP de lobby et de santé, tokio-tungstenite pour le
WebSocket de partie, protocole binaire versionné, simulation portée
en Rust à tick fixe : navires, collisions sur grille, vent, boulets,
drapeaux, équipages bots avec ligne de vue et chemins, joueurs à
pied, stations, armes. Le client Godot ne garde que rendu, prédiction
et interpolation.

- Autorité : serveur complet, la meilleure anti-triche possible ici,
  un seul binaire pour toutes les rooms.
- Coût machine estimé, à bencher après portage : état de room sous
  le mégaoctet, budget 1 à 5 Mo par room avec buffers et logs, tick
  30 Hz très léger pour 6 navires, 18 bots et une grille de
  colliders. Objectif raisonnable : des dizaines de rooms sur
  2 vCPU, le trafic sortant devient la limite avant le CPU.
- Travail réel : c'est un portage du cœur du jeu, pas un backend
  CRUD. Le plus dur n'est pas les navires, c'est l'IA d'équipage,
  les stations première personne et la parité de ressenti avec le
  GDScript. Il faut des tests de parité contre les scénarios
  `sim_bots.gd` et une source unique de constantes partagée entre les
  deux langages, sinon les deux simulations divergent en silence.
- Estimation : protocole et squelette 5 à 8 jours, navires,
  collisions, boulets, drapeaux 10 à 18 jours, équipages bots 10 à
  20 jours, joueur première personne et stations 8 à 15 jours,
  client prédiction et interpolation 8 à 15 jours, parité, charge et
  déploiement 5 à 10 jours. Total 46 à 86 jours pour la fidélité
  complète, 25 à 40 jours pour un périmètre réduit sans équipages
  fins. C'est l'architecture finale la plus propre et la plus lente
  à atteindre.

### Option C, WebRTC pair à pair avec hôte

`WebRTCMultiplayerPeer` côté navigateur, signalisation par un petit
service WebSocket Rust, STUN public gratuit, TURN en secours pour les
NAT stricts. Topologie en étoile : l'hôte est le serveur de partie,
les autres s'y connectent, mode client et serveur du peer WebRTC
Godot avec relayage par l'hôte. Le maillage complet à 6 joueurs
ferait 15 connexions, sans intérêt ici.

- Latence : la meilleure sous perte de paquets, canaux unreliable non
  ordonnés pour l'état, fiable pour les événements. Direct entre
  joueurs quand le NAT le permet.
- Coût machine : signalisation minuscule. TURN seulement pour les
  paires qui ne passent pas en direct. Chez Cloudflare Realtime,
  0,05 dollar par Go après 1000 Go gratuits par mois : même si tout
  le trafic d'une partie passait par TURN, environ 250 Mo par heure
  de partie, les 1000 Go gratuits couvrent environ 4000 heures de
  partie par mois.
- Faiblesses : même autorité hôte que B1, onglet fermé égale partie
  terminée, échecs ICE à diagnostiquer chez les joueurs, changement
  de réseau mobile en pleine partie, et plugin GDExtension requis
  pour d'éventuels clients natifs, WebRTC n'étant intégré qu'au web.
  L'hôte envoie un snapshot par pair, environ 60 Ko/s montant à
  5 pairs, risqué sur une connexion montante faible.
- Estimation : signalisation 3 à 6 jours, intégration WebRTC et
  configuration ICE 5 à 10 jours, synchronisation hôte 10 à 20
  jours, tests NAT et reconnexion 5 à 10 jours. Total 23 à 46 jours
  pour un résultat moins fiable que A en public.

### Tableau de synthèse

| Critère | A Godot headless | B1 Relais Rust, hôte | B2 Rust autoritaire | C WebRTC hôte |
| --- | --- | --- | --- | --- |
| Autorité | Serveur | Client hôte | Serveur | Client hôte |
| Anti-triche | Bonne | Nulle sur l'hôte | La meilleure | Nulle sur l'hôte |
| Hôte ferme l'onglet | Sans effet | Partie terminée | Sans effet | Partie terminée |
| Latence sous perte | TCP, blocages courts | TCP via relais | TCP, blocages courts | La meilleure, unreliable |
| RAM par partie | 150 à 250 Mo estimés, à mesurer | Relais 3,3 Mo mesurés au total | 1 à 5 Mo estimés | Signalisation négligeable |
| Parties sur 2 vCPU, 4 Go | 5 à 15 hypothèse | Des centaines de rooms | Des dizaines estimées | Des centaines de rooms |
| Réécriture du jeu | Aucune, refactor du tick | Aucune | Portage complet de la simulation | Aucune |
| Estimation bêta jouable | 21 à 40 jours | 12 à 24 jours | 25 à 86 jours selon périmètre | 23 à 46 jours |
| Risque principal | CPU et RAM par processus | Plafond de qualité | Divergence GDScript et Rust | NAT, support joueurs |

## 5. Autorité et anti-triche minimal

Le transport ne protège de rien. Le prototype borne les positions au
monde, un client peut quand même se téléporter dans la carte, tirer
sans rechargement et déclarer des touches. La protection vient de
l'autorité, pas du langage du relais.

Minimum viable en autorité serveur, options A et B2 :

- Le client envoie des entrées, jamais des positions, des vies, des
  dégâts ou des captures. Le serveur simule et décide.
- Validation des entrées : séquence monotone, fréquence bornée,
  valeurs dans les plages physiques, accélération et vitesse de
  rotation plafonnées par la simulation elle-même.
- Rechargements, munitions, occupation des stations et rayon de
  drapeau vérifiés côté serveur. Un tir pendant le rechargement
  n'existe pas.
- Tirs première personne jugés par le serveur avec retour arrière
  borné à 150 à 200 ms, direction normalisée, portée et ligne de vue
  recalculées. Pas de touche déclarée par le client.
- Session : code de room plus jeton signé à la connexion, jeton de
  reconnexion à durée courte, version de protocole et de build
  vérifiées, rejet propre si incompatibles.
- Abus réseau : TLS, taille de message plafonnée, débit par client
  plafonné, délai de join, plafond de connexions par IP, logs de
  partie avec graine et entrées pour rejouer un litige. Le prototype
  implémente déjà taille, débit, délai et plafonds.
- Ce qu'on ne fera pas : anti-triche client, détection d'aimbot
  statistique, comptes et classement. Hors périmètre tant que le jeu
  n'a pas de public qui le justifie. Un aimbot reste possible en
  autorité serveur, il ne peut ni traverser les murs ni tirer plus
  vite que les règles.

En autorité hôte, B1 et C, rien de tout cela ne tient contre l'hôte.
À réserver aux parties privées entre gens de confiance, en le disant
dans l'interface.

## 6. Hébergement et coûts indicatifs

Prix relevés le 2026-12-19 dans des sources secondaires datées de
novembre et décembre 2026, à revérifier sur la page du fournisseur
avant tout achat. Aucun hébergement n'est supposé disponible, la
décision appartient à Jules, section 10.

| Option | Machine | Prix indicatif | Adapté à |
| --- | --- | --- | --- |
| OVHcloud VPS-1, France | 2 vCPU, 4 Go, 40 Go NVMe, 500 Mbit/s, trafic illimité | 4,49 euros HT par mois sans engagement, soit 5,39 euros TTC ; 3,81 euros HT avec 12 mois d'engagement, soit 4,57 euros TTC | A, B2, relais et signalisation. Latence la plus basse pour des joueurs en France |
| Hetzner Cloud entrée de gamme, Allemagne | 2 vCPU, 4 Go, 40 Go NVMe, 20 To de trafic | Relevés contradictoires entre 3,79 et 5,99 euros par mois selon date, IPv4 et TVA ; budget prudent 5 à 7 euros TTC | A et B2, latence un peu plus haute depuis la France, environ 10 à 25 ms de RTT en plus estimées |
| Fly.io, machine partagée | 256 Mo de RAM, région Paris possible | 2,19 dollars par mois en région la moins chère, sortie Europe 0,02 dollar par Go | Relais Rust et signalisation, pas un serveur Godot qui demande 512 Mo à 1 Go, soit environ 3,69 à 6,70 dollars |
| Cloudflare Workers et Durable Objects | Objet par room, hibernation WebSocket | Gratuit jusqu'à 100 000 requêtes et 13 000 Go-secondes par jour ; ensuite plan payant dès 5 dollars par mois | Relais ou signalisation réécrits pour Workers, pas le binaire Rust tel quel, pas de simulation à tick fixe confortable |
| Machine personnelle toujours allumée | Inconnue | 0 euro hors électricité | Seulement si Jules confirme qu'une telle machine existe, est joignable en `wss://` et peut rester allumée. Non retenu faute de confirmation |
| GitHub Pages | Statique uniquement | 0 euro | Le client, comme aujourd'hui. Aucun processus serveur possible |

Scénarios de coût, avec environ 250 Mo de trafic sortant par heure de
partie complète à 6 clients :

- **OVH ou Hetzner, options A et B2** : le trafic est inclus ou très
  large, le coût est le prix fixe du VPS, environ 5 à 7 euros TTC par
  mois, que le serveur fasse 10 ou 1000 heures de partie. C'est
  l'option la plus simple à budgéter.
- **Fly.io, relais seul** : environ 2 à 4 dollars par mois de machine
  plus la sortie, 25 Go pour 100 heures de partie valent environ
  0,50 dollar. Le relais n'est pas le poste de coût.
- **Durable Objects, relais réécrit** : un tick de partie garde
  l'objet éveillé, durée facturée à 128 Mo, soit environ 461
  Go-secondes par heure de partie. Le gratuit couvre environ 28
  heures de partie par jour. Au-delà des quotas du plan payant,
  environ 0,9 centime par heure de partie entre durée et requêtes,
  plus les 5 dollars de base. Intéressant, mais réécriture pour
  Workers et un seul fil d'exécution par room.
- **TURN WebRTC** : 1000 Go gratuits par mois chez Cloudflare
  Realtime, puis 0,05 dollar par Go. Même en relayant tout, environ
  4000 heures de partie gratuites par mois, puis environ 1,3
  centime par heure de partie.
- **Domaine et TLS** : 0 euro si un sous-domaine d'un domaine déjà
  détenu est utilisé, certificat Let's Encrypt gratuit via Caddy.
  Sinon environ 10 à 15 euros par an de domaine.

Conclusion coût : à l'échelle visée, l'hébergement coûte le prix d'un
café par mois dans toutes les options. Le vrai coût est le temps de
développement et le support. Choisir l'architecture pour économiser
3 euros par mois serait une erreur.

## 7. Prototype réalisé, ce qu'il prouve et ne prouve pas

Dans `server/`, relais WebSocket Rust, tokio et tokio-tungstenite,
environ 460 lignes de code et 150 lignes de tests. Rooms par code, présence, slots,
position relayée et bornée, chat, ping applicatif, limites de taille,
de débit, de rooms et de connexions. Aucun branchement dans le jeu.

Mesures du 2026-12-19, boucle locale, build release, machine partagée
à 1,5 CPU. Les comptes de messages sont exacts, les temps varient
avec la charge :

- `cargo test --release` : 2 tests passent. Deux clients Rust :
  présence et slots 0 et 1, 100 positions relayées et vérifiées en
  ordre, chat, ping, position hors monde bornée, départ notifié,
  isolation des rooms, `join` obligatoire.
- Deux clients Node indépendants, implémentation WebSocket proche de
  celle d'un navigateur, 3 runs : 200 sur 200 positions relayées à
  chaque run, chat et départ corrects, RTT ping sur 50 mesures entre
  0,07 ms minimum et 0,27 ms de moyenne au run à chaud, maximum
  jusqu'à environ 68 ms sous charge CPU de la machine.
- Binaire release 891 Ko, mémoire résidente du serveur en marche
  environ 3,3 Mo.

Prouvé : le transport, les rooms et la présence tiennent en quelques
centaines de lignes et coûtent presque rien. Non prouvé : la
synchronisation du jeu, l'autorité, le ressenti à 50 ou 100 ms de
RTT, le comportement sous perte de paquets, et tout ce qui touche au
client Godot, qui n'a pas été modifié. Le prototype parle JSON sans
TLS ni authentification, il ne doit pas être exposé tel quel.

## 8. Recommandation argumentée

Commencer par l'option A, serveur Godot headless autoritaire, avec le
Rust en service d'appoint : rooms, codes, jetons, pool de processus,
métriques. Raisons, par ordre de poids :

1. **Fidélité** : le jeu qui plaît à Jules est déjà écrit, bots
   compris. Le porter en Rust avant même de savoir si le
   multijoueur amuse quelqu'un, c'est risquer deux jeux divergents
   pour un bénéfice d'échelle hypothétique.
2. **Temps** : 21 à 40 jours contre 25 à 86. La différence, c'est des
   playtests, de l'équilibrage et du ressenti, là où se joue la
   qualité perçue.
3. **Échelle réelle** : 6 navires, 18 bots, environ 12 Ko/s par
   client. Même un processus Godot gourmand tient des parties
   simultanées en nombre suffisant pour un lancement entre amis et
   une petite communauté, sur un VPS à environ 5 euros.
4. **Rust là où il est fort** : un service réseau durable, typé,
   économe, qui survivra à une éventuelle migration de la simulation.
   Le prototype de cette passe en est la première brique, à durcir.
5. **Réversibilité** : protocole versionné, client prédiction et
   interpolation, rooms et jetons restent valables si la simulation
   passe en Rust plus tard. L'inverse, porter d'abord puis découvrir
   que le ressenti ne suit pas, ne se rattrape pas.

Déclencheurs de migration vers B2, à décider sur mesures et pas sur
impressions : plus de 15 parties simultanées régulières, CPU du VPS
au-delà de 70 pour cent en pointe de jeu, mémoire par processus
Godot au-delà de 300 Mo, tick de partie au-delà de 10 ms, ou ouverture
d'un matchmaking public classé. En dessous, B2 est du luxe.

Si Jules préfère malgré tout le Rust autoritaire dès maintenant, par
goût du backend ou vision long terme, c'est défendable : prendre
alors le périmètre réduit de 25 à 40 jours, équipages simplifiés,
constantes partagées générées depuis une source unique, et tests de
parité contre `sim_bots.gd` dès la première semaine. Ne pas prendre
B1 ou C comme fondation publique.

## 9. Plan par étapes, option A

1. **Mesure et spike, 2 à 4 jours, porte de décision.** Export Linux
   dedicated server, lancement headless d'une partie bots, mesure de
   mémoire, CPU par tick, temps de démarrage, puis 5 et 10 processus
   en parallèle. Spike WebSocket : deux clients, entrées et snapshot
   minimal, sur une branche, rien dans le jeu publié. Si la mémoire
   dépasse 300 Mo par partie ou le tick 10 ms, réévaluer B2 avant
   d'aller plus loin.
2. **Cœur netcode client, 5 à 10 jours.** Abstraction des entrées,
   snapshot binaire versionné, interpolation des distants,
   prédiction et réconciliation du navire et du personnage local,
   affichage du ping et des joueurs.
3. **Autorité serveur, 8 à 15 jours.** Tick fixe 30 Hz séparé du
   rendu, humains remplaçant les bots, stations arbitrées, boulets
   et tirs jugés serveur avec retour arrière borné, drapeaux et
   score serveur, reconnexion avec reprise par bot.
4. **Rooms et déploiement, 3 à 6 jours.** Service Rust de lobby à
   partir du prototype : codes de room, jetons, pool de processus
   Godot préchauffés, reverse proxy `wss://`, logs, redémarrage
   propre, menu du jeu branché sur code de room au lieu du champ IP.
5. **Playtests et réglage, 3 à 5 jours.** Parties réelles à 2, 4 et
   6 humains, latence simulée à 50, 100 et 200 ms avec perte de
   paquets, réglage interpolation, prédiction et compensation de
   tir. Le solo contre bots reste intact et testé à chaque étape.
6. **Durcissement public, 3 à 6 jours, seulement si ouverture
   publique.** Plafonds par IP, surveillance, alertes, sauvegarde
   des logs, page de statut, procédure de mise à jour sans couper
   les parties en cours.

Total : 21 à 40 jours jusqu'à la bêta des étapes 1 à 5, 24 à 46 avec
durcissement public. Le solo publié ne change qu'à l'étape 4, quand
le menu se branche, et seulement après playtest.

## 10. Décisions attendues de Jules

1. **Hébergement** : OVH VPS-1 en France à environ 5,39 euros TTC par
   mois sans engagement, recommandé ; Hetzner en Allemagne dans le
   même budget ; Fly.io si relais seul ; machine personnelle si elle
   existe et peut rester allumée ; ou rien pour l'instant, travail en
   local seulement.
2. **Périmètre** : parties privées par code entre amis, recommandé en
   V1, ou matchmaking public dès le départ, qui ajoute durcissement
   et support.
3. **Joueurs humains** : 2 humains plus bots pour commencer, ou
   3 contre 3 humains remplaçant les bots dès la V1, spectateurs ou
   non.
4. **Architecture** : A puis B2 si les chiffres le demandent,
   recommandé ; B2 direct plus long ; B1 ou C réservés au privé
   entre amis.
5. **Nom public** : sous-domaine pour le `wss://` et nom affiché des
   rooms, ou domaine dédié.
6. **Budget plafond mensuel** : à confirmer, l'évaluation tient dans
   environ 5 à 7 euros TTC par mois hors domaine.

## Sources

Relevées le 2026-12-19. Les prix sont indicatifs et datés, à
revérifier chez le fournisseur avant achat.

- Godot 4.4, export web et limites réseau :
  https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_web.html#audio
- Godot, WebSocketMultiplayerPeer :
  https://docs.godotengine.org/en/stable/classes/class_websocketmultiplayerpeer.html
- Godot, WebRTCMultiplayerPeer :
  https://docs.godotengine.org/en/stable/classes/class_webrtcmultiplayerpeer.html
- Godot, tutoriel WebRTC, signalisation, STUN et TURN :
  https://docs.godotengine.org/en/4.0/tutorials/networking/webrtc.html
- Godot, multijoueur haut niveau, transports ENet, WebSocket, WebRTC :
  https://docs.godotengine.org/en/4.6/tutorials/networking/high_level_multiplayer.html
- OVHcloud VPS-1, prix relevés en novembre et décembre 2026 :
  https://omega-cloud.fr/blog/quel-vps-linux-choisir-en-2026-comparatif
  et https://cloudcompare.zone/en/providers/ovhcloud
- Hetzner entrée de gamme, relevés contradictoires fin 2026 :
  https://serverspotter.com/tool/hetzner-cloud
  et https://www.cloudpicked.com/hetzner-cloud-review-en.html
- Fly.io, prix des petites machines et sortie Europe :
  https://aistackguides.com/blog/fly-io-pricing-2026
  et https://fastero.com/blog/fly-io-free-tier
- Cloudflare Durable Objects, tarification officielle :
  https://developers.cloudflare.com/durable-objects/platform/pricing
- Cloudflare Realtime TURN, tarification officielle :
  https://developers.cloudflare.com/realtime/turn/faq
