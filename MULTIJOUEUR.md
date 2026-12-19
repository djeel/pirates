# Multijoueur Pirates, évaluation du 2026-12-19

Statut : évaluation et prototypes de transport uniquement. Rien n'est
branché dans le jeu publié, ni `fps.gd` ni `main.gd` n'ont été touchés.
Le prototype vit dans `server/`. Mise à jour du 2026-12-19 au soir,
section 11 : réponse à la question « serveur nécessaire ou autre
voie », évaluation des voies sans serveur dédié payant, protocole
hôte autoritaire et démo deux onglets livrés et testés, recommandation
tranchée de ne pas acheter de VPS et d'utiliser le LXC et le tunnel
Cloudflare déjà en place chez Jules, déploiement en attente de son
feu vert.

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

## 11. Sans serveur dédié payant, réponse du 2026-12-19 au soir

Question de Jules : un serveur est-il nécessaire, ou existe-t-il une
autre voie ? Réponse courte : **oui, il faut toujours une machine
quelque part, mais non, il ne faut pas acheter de serveur dédié pour
commencer.** Jules a déjà la machine et le tunnel qu'il faut. La
recommandation tranchée de cette passe, qui remplace les décisions 1
et 6 de la section 10 :

1. **Ne pas acheter de VPS maintenant.** Le relais Rust existant,
   étendu en protocole hôte autoritaire dans cette passe, tourne sur
   le LXC de développement Gangui déjà en place, exposé par le tunnel
   Cloudflare `gangui-tunnel` déjà en place, sous un sous-domaine du
   type `pirates-relay.gangui.eu`. Coût ajouté : 0 euro d'hébergement,
   électricité marginale si la machine tourne déjà, chiffres en 11.4.
2. **V1 entre amis, hôte joueur autoritaire via ce relais.** Le
   premier joueur d'une room simule la partie dans son onglet, les
   invités envoient leurs entrées, l'hôte diffuse les snapshots. Le
   protocole est livré et testé dans `server/`, démo deux onglets
   comprise, section 11.7. Reste le branchement dans le client Godot,
   c'est le vrai chantier, pas l'hébergement.
3. **Cible qualité, toujours sans payer : Godot headless autoritaire
   sur le même LXC**, même tunnel, si la mesure de CPU et de RAM par
   partie tient et si la disponibilité de la machine suffit. Le relais
   devient alors le service de rooms et de codes de la section 8.
   L'architecture recommandée ne change pas, seul l'hébergeur change :
   la machine de Jules au lieu d'un VPS.
4. **WebRTC pair à pair écarté en V1.** Il ne supprime pas le serveur,
   il le déplace : signalisation obligatoire, TURN obligatoire pour
   une part réelle des joueurs, identifiants TURN à émettre par un
   service qui détient le secret. Détail en 11.2. À réévaluer
   seulement si « la partie doit marcher même machine de Jules
   éteinte » devient le critère numéro un.
5. **Bascule payante seulement sur déclencheur mesuré** : machine
   éteinte ou instable aux heures de jeu, ouverture publique,
   contention avec Gangui, ou besoin de disponibilité promise. Le
   jour venu, le VPS OVH France à environ 5,39 euros TTC par mois de
   la section 6 reste le choix simple, et le code ne change pas :
   même binaire, même protocole, autre adresse.

Ce qui n'a pas été fait dans cette passe, volontairement : aucun
déploiement sur le LXC, aucun sous-domaine créé, aucun compte ouvert,
aucun achat. Le déploiement attend le feu vert de Jules, plan exact
en 11.8.

### 11.1 Où en est le multijoueur, état exact

- Jeu publié : solo contre bots. Les cartes Héberger et Rejoindre du
  menu sont présentes, le champ adresse est décoratif, rien n'est
  branché dans `fps.gd` ni `main.gd`.
- Prototype `server/` : relais WebSocket Rust, rooms par code,
  présence, chat, ping, limites anti-abus, mesuré à environ 3,3 Mo de
  RAM. Cette passe ajoute le protocole hôte : élection d'hôte,
  `input` invité vers hôte seul, `snapshot` hôte seul vers invités,
  `signal` ciblé pour une éventuelle signalisation WebRTC, promotion
  du plus petit slot restant si l'hôte part.
- Démo deux onglets hors jeu : `server/tools/host_demo.html`, un
  onglet hôte simule deux navires, l'autre envoie ses entrées,
  fermeture de l'onglet hôte comprise. Elle prouve le protocole, pas
  le netcode Godot.
- Manque pour jouer à deux dans le vrai jeu : le client Godot hôte et
  invité, snapshot et interpolation des navires, joueurs à pied,
  stations et drapeaux, prédiction locale, menu branché sur code de
  room, et le déploiement du relais. Estimation inchangée de la
  section 4 pour l'option B1 : 12 à 24 jours concentrés, dont presque
  tout côté client. L'hébergement, lui, se règle en quelques heures
  une fois autorisé.

### 11.2 Voie hôte joueur WebRTC, signalisation minimale

Principe : les navigateurs se connectent en direct, l'hôte simule,
canaux data unreliable non ordonnés, meilleure latence sous perte de
paquets. C'est la voie « sans serveur » en apparence. En réalité,
trois services restent nécessaires :

- **Signalisation** : avant tout direct, les pairs échangent offres
  SDP et candidats ICE via un canal tiers. Godot ne crée ni offres ni
  descriptions tout seul, il faut écrire cet échange. Options
  gratuites : notre relais, qui sait maintenant router un `signal`
  ciblé dans une room ; un Durable Object Cloudflare, largement dans
  les quotas gratuits pour de la signalisation seule ; ou le broker
  cloud PeerJS, gratuit mais dont la documentation dit d'héberger le
  sien en production, sans garantie de service. Le zéro serveur
  absolu existe, copier-coller les SDP à la main, et il est
  inutilisable en pratique avec le trickle ICE.
- **STUN** : gratuit et illimité chez Cloudflare, `stun.cloudflare.com`,
  suffit quand les NAT des deux côtés sont coopératifs.
- **TURN** : quand le direct échoue, NAT symétrique, CGNAT mobile,
  pare-feu strict, il faut un relais média. Les estimations publiées
  convergent vers 15 à 25 pour cent de connexions qui exigent TURN,
  davantage en mobile derrière CGNAT. Sans TURN, ces joueurs ne
  rejoignent tout simplement pas, et l'échec ressemble à un bug du
  jeu. Cloudflare Realtime inclut 1000 Go d'egress gratuit par mois,
  partagés entre SFU et TURN, puis 0,05 dollar par Go : même en
  relayant tout le trafic d'une partie à 6, environ 250 Mo par heure,
  le gratuit couvre de l'ordre de 4000 heures de partie par mois. Le
  coût n'est donc pas le problème. Le problème est que les
  identifiants TURN sont émis avec un secret qui ne doit jamais vivre
  dans le client : il faut un petit service qui les signe, donc une
  machine ou un Worker quand même.

Autres limites propres à cette voie :

- L'hôte envoie un snapshot par invité : environ 60 Ko/s montant à
  5 invités, contre environ 12 Ko/s via le relais qui duplique. Sur
  un montant ADSL faible, l'hôte devient le goulot.
- Les adresses IP des joueurs sont visibles entre pairs, candidats
  host et srflx. Via le relais, les joueurs ne voient que Cloudflare.
- Même autorité hôte que B1 : triche de l'hôte possible, onglet en
  arrière-plan qui ralentit ou gèle la simulation, fermeture égale
  fin de partie sauf promotion avec état repris du dernier snapshot.
- Diagnostic ICE chez chaque joueur, changements de réseau mobile en
  pleine partie, plugin GDExtension pour d'éventuels clients natifs.

Verdict : WebRTC est la voie la plus complexe des quatre, pour un
gain de latence réel mais secondaire à l'échelle navale, et il ne
supprime aucun des services qu'il prétend éviter. Son seul avantage
décisif serait l'indépendance vis-à-vis de la machine de Jules, avec
signalisation sur Durable Object et émission d'identifiants TURN par
un Worker, le tout dans les quotas gratuits. Si ce critère prime un
jour, c'est la voie à rouvrir, et le message `signal` livré ici en
est la première brique.

### 11.3 Voie relais gratuit ou quasi gratuit chez un tiers

Le relais Rust tient en 3,3 Mo de RAM, donc presque tous les tiers
gratuits l'accueillent. Leurs limites, vérifiées le 2026-12-19 :

| Hébergeur | Gratuit réel | Limite qui mord | Verdict |
| --- | --- | --- | --- |
| Cloudflare Durable Objects, réécriture Workers | 100 000 requêtes par jour, 13 000 Go-secondes par jour, messages WebSocket entrants comptés 20 pour 1 | Relayer une partie à 6 coûte environ 170 messages entrants par seconde, soit environ 30 600 requêtes par heure : le gratuit couvre environ 3 heures de partie pleine par jour. À 2 joueurs, environ 11 heures par jour | Excellent pour signalisation et rooms, juste pour relayer le jeu en continu. Réécriture JS ou TS à prévoir, le binaire Rust ne tourne pas tel quel |
| Render, service web gratuit | 750 heures d'instance par mois, 512 Mo de RAM, WebSocket accepté | Endormissement après 15 minutes sans trafic, réveil environ 1 minute, 5 Go de bande passante sortante par mois sur le plan Hobby, soit environ 20 heures de partie pleine, système de fichiers éphémère | Dépannage ou test public ponctuel, pas une adresse qu'on donne à des amis |
| Oracle Cloud Always Free | Machine ARM 2 OCPU et 12 Go depuis la réduction de juin 2026, 200 Go de stockage, 10 To sortants par mois | Carte bancaire à l'inscription, capacité ARM souvent indisponible dans la région choisie, reprise possible des instances jugées inactives sur 7 jours sous 20 pour cent de CPU, réseau et mémoire, ce qui décrit exactement un relais de jeu entre deux parties, aucun SLA | Plan B gratuit sérieux si la machine de Jules ne convient pas, à condition d'assumer la fragilité et de sauvegarder ailleurs. Export Godot headless ARM à vérifier avant de compter dessus pour l'option A |
| PeerJS Cloud | Broker de signalisation gratuit | Signalisation seulement, pas de relais de jeu, pas de TURN, documentation qui renvoie vers l'auto-hébergement en production | Test WebRTC rapide, rien de durable |

Aucun de ces tiers ne bat la machine déjà en place chez Jules sur le
critère qui compte ici : latence en France, contrôle, zéro compte
nouveau, zéro réécriture. Ils servent de repli documenté, pas de
choix principal.

### 11.4 Voie machine de Jules, LXC Gangui et tunnel existant

Faits fournis par Jules : un LXC de développement héberge déjà le
site Gangui en Next.js sur le port 3000 et l'API Spring sur le port
8080, et le tunnel Cloudflare `gangui-tunnel` expose déjà `gangui.eu`
et `www` vers le site et `api` vers l'API. Ajouter le relais revient
à une règle d'ingress de plus dans le tunnel existant, par exemple
`pirates-relay.gangui.eu` vers `http://127.0.0.1:9001`, le relais
écoutant uniquement en local. Aucun port entrant à ouvrir, aucune IP
publique à défendre : `cloudflared` établit des connexions sortantes
vers Cloudflare, ce qui traverse NAT et CGNAT côté serveur comme
côté joueurs, qui se connectent en `wss://` sur le port 443. C'est
exactement le problème que WebRTC peine à résoudre, réglé ici par
construction. Tunnel inclus sur tous les plans Cloudflare, plan
gratuit compris, sans quota de bande passante publié pour les tunnels
nommés, WebSocket pris en charge.

Coût réel, électricité au tarif réglementé de décembre 2026, environ
0,2001 euro par kWh TTC en option Base :

- Machine déjà allumée pour Gangui : le relais ajoute une charge
  négligeable, de l'ordre de 0 à 5 W en moyenne, soit 0 à environ
  0,73 euro par mois. En pratique, indétectable sur la facture.
- Machine gardée allumée uniquement pour Pirates, en continu :
  15 W donnent environ 2,19 euros par mois, 30 W environ 4,38 euros,
  65 W environ 9,49 euros, 100 W environ 14,61 euros. Au-delà d'une
  trentaine de watts en continu, le VPS OVH à 5,39 euros TTC devient
  moins cher que l'électricité seule, avant même de parler de
  disponibilité. Tout dépend donc d'une question simple : la machine
  tourne-t-elle déjà en permanence pour Gangui ?

Bande passante montante du domicile : environ 0,5 Mbit/s sortant par
partie pleine à 6 clients via le relais, environ 5 Mbit/s pour
10 parties simultanées. Négligeable en fibre, à surveiller en ADSL
ou en 4G fixe, et soumis aux conditions du fournisseur d'accès.

Disponibilité, le vrai prix de cette voie :

- Machine éteinte, redémarrage, coupure de courant ou d'accès
  internet : pas de nouvelles parties, parties en cours coupées. Le
  site et l'API Gangui partagent déjà ce destin, donc le niveau de
  service réel est connu de Jules mieux que de quiconque.
- Acceptable et même sain pour des parties entre amis sur invitation.
  Inacceptable comme promesse publique, classement ou matchmaking.
- La latence passe par le bord Cloudflare puis le tunnel : un saut de
  plus qu'un VPS en France, à mesurer une fois déployé, budget
  attendu de quelques millisecondes à quelques dizaines. Le ping
  applicatif du prototype servira à le vérifier, pas à le deviner.

Sécurité et isolation, points non négociables avant exposition :

- Le relais écoute sur `127.0.0.1` uniquement, déjà le défaut du
  binaire. Seul `cloudflared` lui parle. Aucune écoute publique
  directe, sinon le tunnel ne protège plus rien.
- Ne pas faire tourner le relais avec les mêmes droits que le site et
  l'API Gangui. Idéal : un LXC séparé, petit, sans aucun secret. À
  défaut : utilisateur système dédié, service systemd durci,
  limites mémoire et CPU, aucun accès aux fichiers de Gangui. Un
  relais public compromis ne doit pas devenir un pivot vers l'API.
- Cloudflare termine TLS à son bord et voit le trafic en clair avant
  le tunnel chiffré vers l'origine. Données de partie non sensibles,
  acceptable, à savoir.
- Les joueurs ne voient pas l'IP du domicile, seulement Cloudflare.
  Le serveur, lui, voit les IP des joueurs via les en-têtes
  Cloudflare : à traiter comme des données personnelles, logs courts
  et rotation, pas de conservation inutile.
- Durcissements à faire avant ouverture du sous-domaine, listés en
  11.8 : codes de room longs générés et non choisis, limite de débit
  par IP réelle derrière le tunnel, contrôle d'origine, délai
  d'inactivité, jeton d'hôte. Les plafonds déjà présents, taille de
  message, débit par client, rooms et connexions maximales, protègent
  la machine, pas contre l'énumération de codes courts.

Persistance : aucune nécessaire pour une partie, rooms et état vivent
en RAM, un redémarrage perd les parties en cours et rien d'autre.
Score, renommée et butin persistants exigeraient une base, SQLite sur
le LXC avec sauvegarde, et surtout une autorité serveur : en autorité
hôte, un hôte peut forger sa renommée, donc pas de persistance
classée tant que l'hôte est un joueur. C'est une raison de plus de
viser Godot headless sur le même LXC comme cible.

### 11.5 Comparaison des voies sans serveur dédié payant

| Critère | Relais sur LXC de Jules, hôte joueur | Godot headless sur LXC de Jules | WebRTC hôte, signalisation gratuite | Relais tiers gratuit |
| --- | --- | --- | --- | --- |
| Coût mensuel | 0 euro, électricité marginale | 0 euro, électricité selon charge | 0 euro dans les quotas TURN et signalisation | 0 euro dans les quotas |
| Machine nécessaire | Celle de Jules, allumée aux heures de jeu | Celle de Jules, allumée, CPU et RAM par partie à mesurer | Signalisation et émission TURN, pas la machine de Jules | Celle du tiers, limites du plan gratuit |
| NAT et CGNAT | Réglés par le tunnel sortant et `wss://` 443 | Réglés pareil | 15 à 25 pour cent de connexions exigent TURN, échecs à diagnostiquer | Réglés, connexion sortante des clients |
| Autorité | Hôte joueur, triche hôte possible | Serveur, la bonne | Hôte joueur | Hôte joueur, ou serveur si simulation portée chez le tiers |
| Hôte ferme l'onglet | Promotion possible, état repris du dernier snapshot, sinon fin | Sans effet | Fin de partie sauf migration complexe | Promotion possible comme la première colonne |
| IP des joueurs | Cachées entre pairs | Cachées entre pairs | Visibles entre pairs | Cachées entre pairs |
| Disponibilité | Celle du domicile | Celle du domicile | Celle des tiers gratuits | Celle du plan gratuit, endormissement ou quotas |
| Travail restant | Client Godot hôte et invité | Client plus tick serveur séparé, le plus gros mais le plus propre | Le plus complexe, ICE, TURN, reconnexion | Réécriture ou migration selon le tiers |
| Verdict | **V1 retenue** | **Cible retenue** | Écarté en V1 | Repli documenté |

### 11.6 Ce que le prototype livré prouve, et ses limites

Prouvé par les tests Rust et Node de cette passe, en boucle locale :

- Élection d'hôte au premier arrivé, invités informés de l'hôte dès
  le `welcome`, une seule autorité par room : un snapshot d'invité est
  refusé avec l'erreur `not_host`, un input de l'hôte avec
  `input_from_host`.
- Boucle complète simulée : 60 entrées d'invité, l'hôte simule le
  navire invité pas à pas, 60 snapshots reçus en ordre par l'invité,
  position finale exacte. C'est la forme exacte du futur branchement
  Godot, avec un navire jouet à la place des six navires du jeu.
- Signal ciblé dans la room, erreur explicite si le destinataire est
  absent, base suffisante pour une signalisation WebRTC ultérieure.
- Promotion : départ de l'hôte, l'invité restant devient hôte, un
  nouveau venu le voit comme hôte et reçoit ses snapshots.
- Démo deux onglets jouable au clavier, hors boucle principale du
  jeu, solo intact par construction : aucun fichier Godot touché.

Limites assumées : contenu `data` opaque et non validé par le relais,
c'est à l'hôte de valider les entrées ; JSON texte, 3 à 5 fois plus
gros que le snapshot binaire visé ; pas de TLS dans le binaire, le
tunnel et Cloudflare le fournissent ; pas d'authentification, le code
de room est le seul secret ; promotion sans transfert d'état par le
relais ; onglet hôte en arrière-plan égale simulation ralentie. Rien
de tout cela ne bloque des parties privées entre amis, tout cela
bloque une ouverture publique, comme déjà dit en section 5.

### 11.7 Plan exact, décisions attendues de Jules

Aucune étape ci-dessous n'a été exécutée. Ordre proposé :

1. **Décision Jules, hébergement** : autoriser ou non le déploiement
   du relais sur le LXC Gangui existant, ou un LXC séparé, et la
   création du sous-domaine, nom à confirmer, proposition
   `pirates-relay.gangui.eu`. Confirmer aussi si la machine tourne
   déjà en permanence, et ses ressources libres, CPU et RAM, pour
   savoir si la cible Godot headless y tient.
2. **Durcissement avant exposition**, une passe courte : codes de
   room générés côté client, minimum 8 caractères déjà imposé par le
   relais depuis cette passe, limite de débit par IP
   réelle lue dans l'en-tête Cloudflare et crue uniquement depuis
   l'écoute locale, contrôle d'origine limité au domaine du jeu,
   fermeture des connexions inactives, logs minimaux avec rotation.
3. **Déploiement**, quelques heures : binaire release, utilisateur
   dédié, service systemd avec limites de ressources et redémarrage
   automatique, écoute `127.0.0.1:9001`, règle d'ingress ajoutée au
   tunnel `gangui-tunnel` existant, vérification `wss://` depuis
   l'extérieur, démo deux onglets contre l'adresse publique, mesure
   du ping réel, procédure de retrait en une règle d'ingress.
4. **Branchement client Godot**, le chantier principal : transport
   WebSocket, rôles hôte et invité, snapshot et interpolation,
   entrées distantes, menu sur code de room, solo inchangé et testé
   à chaque étape. Périmètre de départ conseillé : 2 humains plus
   bots, parties privées par code.
5. **Mesure puis cible** : parties réelles entre amis, latence et
   stabilité du LXC relevées, puis décision Godot headless sur le
   même LXC si les chiffres tiennent, ou bascule VPS et Oracle en
   repli si la disponibilité du domicile ne suffit pas.

Décisions qui restent à Jules, en résumé : feu vert déploiement et
nom du sous-domaine, LXC partagé ou séparé, machine allumée en
permanence ou seulement aux heures de jeu, et périmètre V1, 2 humains
plus bots recommandé ou 3 contre 3 d'emblée. Sans ces réponses, le
travail utile continue côté client en local, et rien n'est exposé.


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

Sources ajoutées le 2026-12-19 au soir pour la section 11, prix et
limites revérifiés ce jour-là, aucun achat ni compte créé :

- Cloudflare Tunnel, connexion sortante, aucun port entrant, inclus
  sur tous les plans : https://developers.cloudflare.com/tunnel
- Cloudflare Durable Objects, tarification officielle, plan gratuit
  100 000 requêtes et 13 000 Go-secondes par jour, messages WebSocket
  entrants comptés 20 pour 1 :
  https://developers.cloudflare.com/durable-objects/platform/pricing
- Cloudflare Realtime TURN et SFU, 1000 Go gratuits par mois partagés,
  puis 0,05 dollar par Go, relevés datés des 18 et 19 décembre 2026 :
  https://startupperks.co/programs/cloudflare-realtime-free-plan
  et https://freetier.wiki/services/cloudflare-realtime/
- Part des connexions WebRTC exigeant TURN, 15 à 25 pour cent en
  général, davantage en mobile CGNAT, synthèses datées de 2026 :
  https://www.develora.it/learn/webrtc-datachannel-ice/?lang=en
  et https://sover-docs.pages.dev/annex-webrtc-p2p-direct-connection-rates-mobile-home-nat/
- Godot, tutoriel WebRTC, signalisation obligatoire, classes
  disponibles en HTML5 et plugin requis en natif :
  https://docs.godotengine.org/en/4.0/tutorials/networking/webrtc.html
- PeerJS, broker cloud gratuit, auto-hébergement recommandé en
  production : https://peerjs.com/server/getting-started
- Render, plan gratuit, endormissement après 15 minutes, réveil
  environ 1 minute, 750 heures par mois :
  https://render.com/articles/do-render-apps-sleep-or-have-cold-starts
- Oracle Cloud Always Free, réduction ARM à 2 OCPU et 12 Go en juin
  2026, reprise des instances inactives, synthèses datées de
  décembre 2026 : https://leanopstech.com/blog/oracle-cloud-always-free-limits/
  et https://gameserverbench.com/guides/oracle-cloud-free-minecraft-server/
- Prix du kWh en France en décembre 2026, tarif réglementé Base
  0,2001 euro TTC : https://www.lesfurets.com/energie/electricite/tarif-electricite
