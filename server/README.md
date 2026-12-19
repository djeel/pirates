# pirates-relay, prototype

Relais WebSocket minimal en Rust (tokio, tokio-tungstenite, serde_json),
écrit pour l'évaluation multijoueur du 2026-12-19. Il prouve le
transport et un protocole de présence, rien de plus. Il n'est branché
dans aucun client du jeu, le jeu publié ne change pas.

Évaluation complète et recommandation : `docs/MULTIJOUEUR.md` à la
racine du dépôt.

## Ce qu'il fait

- Rooms par code (2 à 16 caractères, normalisé en majuscules),
  12 clients maximum par room, slot libre le plus bas attribué.
- `join` obligatoire en premier message, délai 10 s, sinon erreur
  explicite et fermeture propre.
- Présence : `welcome` avec la liste des pairs, `peer_joined`,
  `peer_left`.
- `position` relayée aux autres clients de la room, coordonnées
  bornées au monde actuel (x et z entre -600 et 600, y entre -10 et 80).
- `chat` relayé, 240 caractères maximum, caractères de contrôle retirés.
- `ping` applicatif, `pong` avec écho du champ `t` client et
  `server_ms`, pour mesurer le RTT côté client.
- Limites anti-abus : message 16 Kio maximum, 300 messages par seconde
  et par client, 256 rooms, 1024 connexions, TCP_NODELAY activé.

## Ce qu'il ne fait pas

- Aucune simulation, aucune autorité de partie : un client peut mentir
  sur sa position dans les bornes de la carte. C'est le sujet central
  de l'évaluation, pas un défaut du transport.
- Pas de TLS : en production, `wss://` via un reverse proxy (Caddy par
  exemple) ou terminaison TLS dans le service. Ne pas exposer ce
  binaire tel quel sur Internet.
- Pas d'authentification, pas de persistance, pas de matchmaking,
  protocole JSON texte (lisible et débogable, 3 à 5 fois plus gros
  qu'un snapshot binaire, voir l'évaluation).

## Lancer et tester

```sh
cargo test --release -- --nocapture
PORT=9001 cargo run --release
node tools/test_clients.mjs
```

Variables : `BIND` (défaut `127.0.0.1`), `PORT` (défaut `9001`),
côté script de test `RELAY_URL` et `POSITIONS`.

## Résultats mesurés le 2026-12-19

Machine de développement partagée (1,5 CPU), boucle locale, build
release. Les temps varient fortement selon la charge de la machine,
les comptes de messages sont exacts.

- `cargo test --release` : 2 tests passent. Deux clients Rust :
  présence, slots 0 et 1, 100 positions relayées et vérifiées en
  ordre, chat, ping, position hors monde bornée à 600, départ
  notifié. Isolation des rooms et `join` obligatoire vérifiés.
- Deux clients Node indépendants (implémentation WebSocket proche de
  celle d'un navigateur), 3 runs : 200/200 positions relayées à
  chaque run, chat et départ OK, RTT ping sur 50 mesures entre
  0,07 ms minimum et 0,27 ms de moyenne sur le run à chaud, jusqu'à
  environ 68 ms de maximum sur les runs sous charge CPU.
- Binaire release : 891 Ko. Mémoire résidente du serveur en marche :
  environ 3,3 Mo.

Ce que ça prouve : le transport WebSocket, les rooms et la présence
tiennent en quelques centaines de lignes de Rust et coûtent presque
rien à héberger. Ce que ça ne prouve pas : la synchronisation du
jeu, l'autorité, la latence ressentie et l'anti-triche. Ces sujets
sont chiffrés dans l'évaluation.
