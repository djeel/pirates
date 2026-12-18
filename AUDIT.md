# Audit du dépôt pirates

Date : 2026-12-17. Branche auditée : main. HEAD au départ de l'audit : 83404a5.
Méthode : inventaire via l'API GitHub (get_file_contents sur la racine,
godot_project, godot_project/exports et node_modules), recoupé avec l'audit
précédent du dépôt complet. Les tailles des exports ci-dessous viennent de
l'API. Le reste de l'inventaire reprend l'audit précédent, non revérifié
fichier par fichier dans cette passe.

## Inventaire

### Racine

- .gitignore (51 octets avant cette passe)
- README.md et README.fr.md (refresh du 2026-12-17)
- godot_project/ : le projet Godot, voir plus bas
- index.html, package.json, tsconfig.json, vite.config.ts : outillage du
  prototype web
- src/ : prototype Three.js (config, core, entities, physics, world,
  main.ts, style.css)
- node_modules/ : 19 entrées à la racine du dossier, centaines de fichiers
  au total, committés dans le dépôt

### godot_project/

- README.md ancien, project.godot, export_presets.cfg,
  default_bus_layout.tres, icon.svg, ui_theme.tres
- assets/ : audio d'origine de Jules, 4 pistes de musique et les sons
  d'ambiance, joueur et interface
- scenes/ : CTF (scène actuelle) plus les anciennes scènes HUD, Main,
  MainMenu, OptionsUI, PauseMenu, Player, Raft, Water, WaterSplash
- scripts/ : ctf (main.gd, logic.gd, le jeu actuel), audio managers,
  core (NetworkManager, SettingsManager), fx (WaterSplash),
  player (Player.gd, environ 50 Ko, et les armes), ui (menus, ItemWheel),
  world (TerrainGenerator environ 40 Ko, DayNightCycle, Raft, AmmoBox,
  Banana)
- shaders/ : water et sail (actuels), bush, sky, terrain, toon (anciens)
- tests/ : run_tests.gd, tests headless des règles CTF
- translations/ : csv plus en, es, fr
- exports/ avant nettoyage : 5 fichiers, environ 233 Mo au total
  (pirates_linux.pck 28,8 Mo, pirates_linux.sh 125 octets,
  pirates_linux.x86_64 71,0 Mo, pirates_windows.exe 104,4 Mo,
  pirates_windows.pck 28,8 Mo). Tailles relevées via l'API GitHub.

Le dossier de travail local ne contient qu'un sous-ensemble : pas les
anciennes scènes, scripts, shaders ni traductions. Toute modification se
fait donc par ajouts ciblés, sans écraser ce qui n'est pas présent en local.

## Ce qui est vivant

- Le jeu CTF : godot_project/scripts/ctf/main.gd (775 lignes, monde
  construit en code), logic.gd (règles pures), scenes/CTF.tscn,
  tests/run_tests.gd.
- L'audio réel de Jules dans assets/music et assets/sounds, intégré au jeu.
- Les shaders actuels : water.gdshader et sail.gdshader.
- project.godot (Godot 4.3, GL Compatibility), export_presets.cfg,
  default_bus_layout.tres, README EN et FR à la racine.
- Exports Web et Linux régénérables depuis le projet, ils n'ont pas à
  vivre dans le dépôt.

## Legacy utile en référence, conservé tel quel

Travail original de Jules, plus utilisé par la scène CTF actuelle mais
consultable et réutilisable pour les passes suivantes. Rien n'est supprimé
ici sans justification écrite et accord explicite.

- Anciennes scènes Godot : HUD, Main, MainMenu, OptionsUI, PauseMenu,
  Player, Raft, Water, WaterSplash.
- scripts/core/NetworkManager : référence pour le multijoueur à venir.
- scripts/world/TerrainGenerator et DayNightCycle : génération de terrain
  et cycle jour nuit de l'ancien prototype.
- Menus ui et ItemWheel, SettingsManager, audio managers.
- translations/ (en, es, fr) : base d'internationalisation existante.
- Shaders sky, terrain, toon, bush : références visuelles.
- ui_theme.tres et le README ancien de godot_project.

## Ce qui est mort

- Prototype Three.js : src/ et les fichiers racine web (index.html,
  package.json, tsconfig.json, vite.config.ts). Remplacé par le jeu Godot.
  Conservé pour l'instant comme archive documentée ici, suppression à
  décider par Jules, pas dans cette passe.
- node_modules/ : dépendances du prototype web, régénérables par
  npm install, ne doivent pas être versionnées.
- godot_project/exports/ : binaires d'export, régénérables, environ
  233 Mo pour rien dans l'historique de travail courant.

## Nettoyage effectué dans cette passe

- Suppression des 5 fichiers de godot_project/exports/ via delete_file,
  un commit par fichier :
  - 5c06d66 pirates_linux.sh
  - c9f729f pirates_windows.exe
  - dee13fe pirates_linux.pck
  - 447da6e pirates_linux.x86_64
  - 1993ba3 pirates_windows.pck
  Note honnête : le premier appel a renvoyé une erreur BadObjectState
  côté outil alors que le commit 5c06d66 existait bien sur GitHub,
  vérifié ensuite par list_commits.
- Test de suppression dans node_modules : node_modules/.package-lock.json
  supprimé (commit cf0e3a9). delete_file fonctionne donc fichier par
  fichier, mais l'outil ne supprime pas un dossier et chaque fichier
  coûte un commit et une approbation. Pour des centaines de fichiers,
  la suppression en masse via cet outil n'est pas réaliste.
- .gitignore racine mis à jour : node_modules/, dist/, exports/,
  godot_project/.godot/, godot_project/exports/, *.pck, *.exe, *.x86_64.

## Reste à faire, côté Jules ou passe ultérieure

Supprimer node_modules du suivi git en une fois, depuis un clone local :

    git rm -r --cached node_modules
    git commit -m "passe 1: sortie de node_modules du suivi git"
    git push

Même traitement possible pour le prototype Three.js si Jules décide de
l'archiver hors du dépôt :

    git rm -r --cached src index.html package.json tsconfig.json vite.config.ts

Attention : .gitignore empêche les futurs ajouts, il ne retire pas les
fichiers déjà suivis. D'où les commandes ci-dessus.

Les binaires supprimés restent dans l'historique git : le dépôt ne
maigrira vraiment qu'avec une réécriture d'historique (git filter-repo),
à décider séparément car elle change tous les sha.
