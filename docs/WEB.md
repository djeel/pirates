# Pirates dans le navigateur, passe web du 2026-12-18

Le jeu tourne dans le navigateur, desktop et mobile, depuis le même
code Godot 4.4.1 en GL Compatibility, Jolt Physics activé.
Export sans threads : aucun
en-tête COOP/COEP requis, hébergement statique simple accepté,
GitHub Pages compris.

## Ce qui a changé

- Contrôles tactiles première personne : joystick virtuel à gauche
  pour marcher et naviguer, boutons ACTION, TIRER, SAUT et ARME,
  bouton pause, regard en glissant sur l'écran. Activés
  automatiquement sur pointeur grossier (mobile, tablette), ou au
  premier contact tactile, ou avec `?touch=1` dans l'URL pour
  tester. Pas de roue d'objets, visée, accroupissement ni canon
  humain au tactile pour l'instant.
- Qualité adaptative : qualité basse par défaut sur mobile sauf
  réglage déjà choisi par le joueur, échelle 3D de départ à 0,85
  dans ce cas, et résolution dynamique en partie par fenêtres de
  1,25 s. Sous 28 FPS l'échelle baisse de deux paliers, sous 45
  d'un palier, paliers 1, 0,85, 0,70, 0,55 et 0,45 selon le
  plancher du preset. Elle remonte seulement après deux fenêtres
  au-dessus de 58 FPS. Le HUD reste net. Les presets pilotent
  aussi subdivision de l'océan (128, 192, 256), particules
  (0,45, 0,75, 1), intervalle de reconstruction du sillage,
  distance de détail de la végétation et des bots, ombres, glow,
  brouillard et MSAA.
- Musique en streaming : les 4 pistes originales sont servies en
  fichiers séparés dans `music/`, téléchargées en arrière-plan une
  par une pendant le jeu. Aucune recompression, ce sont les fichiers
  du repo tels quels. Le pack initial ne contient plus la musique.
- Écran de chargement propre : coquille HTML personnalisée
  (`godot_project/web/shell.html`), titre, barre de progression en
  pourcentage, message d'erreur en français.
- Aspect d'écran étendu (`stretch/aspect=expand`) : le jeu remplit
  les écrans larges et les mobiles en paysage sans bandes noires.

## Mesures, avant et après

Test réel dans Chrome headless (chrome-headless-shell 159), rendu
WebGL2 logiciel SwiftShader, CPU partagé contraint. Les FPS
ci-dessous ne disent rien d'un vrai GPU, ils comparent avant et
après dans les mêmes conditions. Les temps de démarrage incluent la
compilation des shaders en logiciel, très lente ici.

| Mesure | Avant | Après |
| --- | ---: | ---: |
| Pack du jeu (index.pck) | 29,8 Mo | 1,26 Mo |
| Téléchargement initial, gzip | 37,0 Mo | 9,2 Mo |
| Démarrage moteur, desktop 960x540 | 35,1 s | 13,5 s |
| Démarrage moteur, mobile 844x390 | non mesuré | 8,4 s |
| FPS menu, logiciel | 0,3 | 1,0 |
| FPS partie, logiciel | non mesuré | 0,5 à 0,8 |

Le téléchargement initial après, 9,2 Mo gzip, se compose du moteur
WebAssembly (8,0 Mo gzip), du pack (1,2 Mo) et du JavaScript.
La première piste de musique (6,4 Mo) arrive ensuite en arrière-plan,
vérifié dans le test : 15,4 Mo transférés au total après son arrivée,
sans bloquer le démarrage.

Sur un vrai appareil, le démarrage sera dominé par le réseau :
environ 9 Mo à télécharger, puis compilation des shaders sur GPU.
Le FPS réel reste à mesurer sur un téléphone et un desktop avec GPU,
ce test logiciel ne peut pas le dire.

## Hébergement, lien jouable

Le dossier `docs/` contient le site complet prêt à publier :
`index.html`, moteur, pack et `music/`. Deux options gratuites :

1. GitHub Pages depuis ce repo : Settings > Pages > Deploy from a
   branch > branche `main`, dossier `/docs`. Lien obtenu :
   `https://djeel.github.io/pirates/`. Inconvénient : les binaires
   d'export (63 Mo avec la musique) vivent dans l'historique du repo,
   ce que la passe 1 avait justement nettoyé. Une branche `gh-pages`
   dédiée garde `main` propre, même lien.
2. Cloudflare Pages ou itch.io : téléverser le contenu de `docs/`
   tel quel. Aucun en-tête spécial à configurer, l'export est sans
   threads.

Dans les deux cas, servir `index.wasm` en `application/wasm` et
activer gzip ou brotli sur le serveur : le moteur passe de 35,4 Mo
à 8,0 Mo gzip. GitHub Pages et Cloudflare le font automatiquement.

## Limites honnêtes

- FPS réel sur GPU non mesuré, ni mobile ni desktop. La qualité
  basse par défaut sur mobile et la résolution dynamique sont là
  pour absorber les appareils faibles, à confirmer sur un vrai
  téléphone.
- La musique démarre après le téléchargement de la première piste,
  quelques secondes après le menu sur une connexion lente. Sur le
  web, les navigateurs exigent en plus un geste de l'utilisateur
  avant de jouer du son, le premier clic ou toucher débloque l'audio.
- Solo contre bots, pas de multijoueur réseau. C'est la passe
  suivante possible, les règles sont déjà séparées du rendu.

## Refonte première personne, 2026-12-18 au soir

Godot 4.4.1, Jolt Physics activé, export web sans threads inchangé,
aucun en-tête COOP/COEP requis. Mesures de l'export : index.wasm
42 Mo, 9,46 Mo gzip ; index.pck 1,5 Mo, 1,39 Mo gzip. Le moteur
grossit avec Jolt, le téléchargement initial reste sous 11 Mo gzip.
Contrôles tactiles première personne : joystick marcher, boutons
ACTION, TIRER, SAUT, ARME, glisser pour regarder.

## Passe bots et performance, 2026-12-18 au soir

Mesures locales hors commit, export web régénéré dans `/tmp` avec
le preset du repo, jamais dans `docs/` sur cette branche. Le site
publié ne change donc qu'après intégration et régénération de
l'export.

| Mesure | Avant | Après |
| --- | ---: | ---: |
| index.pck | 1 522 224 o | 1 329 200 o |
| index.pck gzip | 1 443 056 o | 1 291 891 o |
| index.wasm gzip | 9 458 627 o | 9 458 627 o |
| Téléchargement initial estimé gzip | environ 11,0 Mo | environ 10,9 Mo |
| MeshInstance scène | 712 | 278 |
| MeshInstance par navire | 74 | 26 |
| Noeuds scène | 1 082 | 643 |
| Surfaces | 706 | 272 |
| Triangles statiques, basse | 528 571 | 334 563 |
| Triangles statiques, normale | 608 827 | 375 779 |
| Mémoire statique headless, basse | 135,0 Mo | 123,8 Mo |
| Mémoire statique headless, normale | 138,3 Mo | 124,8 Mo |

Le pack exclut maintenant musique, tests, anciennes scènes,
scripts legacy inutilisés, shaders bush et toon, traductions non
branchées et thème legacy. Les archives restent dans le repo.
Échelles, barres de navire et corps des 18 bots sont des meshes
fusionnés partagés. Le sillage réutilise son ArrayMesh et se
reconstruit selon le preset au lieu de chaque frame. Le ciel se
met à jour à 10 Hz, les colliders passent par une grille spatiale,
et les arcs de visée obsolètes de l'ancienne caméra externe ont
été retirés.

Limite honnête : aucun FPS navigateur ni GPU réel n'a été mesuré
dans cette passe. Les compteurs statiques et tailles d'export
sont mesurés, les draw calls headless valent zéro et ne prouvent
rien. Le gain GPU réel reste à confirmer sur téléphone et desktop.
