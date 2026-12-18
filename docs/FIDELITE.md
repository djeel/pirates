# Fidélité à la première version

Retour de Jules le 18 décembre 2026 au soir, après la refonte
première personne : impression d'avoir perdu le projet original,
armes, menus, tout trop refait. Cette passe restaure l'identité
de la toute première version dans la refonte, sans perdre les
améliorations. Audit fait en lisant le code d'origine présent
dans l'arbre : Player.gd, WeaponStats.gd, Weapon.gd, Pistol.gd,
Sniper.gd, ItemWheel.gd, HUD.gd, MainMenu.gd, PauseMenu.gd,
OptionsUI.gd, SettingsManager.gd, Banana.gd, AmmoBox.gd,
ScopeOverlay.gd et les traductions.

## Tableau de fidélité

| Élément d'origine | État avant la passe | Après la passe |
|---|---|---|
| Pistolet, 50 dégâts, 1 coup, rechargement 1,07 s | Transformé : 34 dégâts, rechargement 2,6 s, viewmodel refait | Restauré : stats WeaponStats telles quelles, script Pistol.gd branché, rechargement auto après tir avec son décalé de 0,4 s, animation arme levée à -30 degrés |
| Eye of Reach, 70 dégâts, 1 coup, rechargement 1,42 s, lunette | Perdu | Restauré en touche 2 : script Sniper.gd, clic droit viser, FOV 40, vignette ScopeOverlay d'origine |
| Tir à la hanche imprécis, visée précise | Perdu | Restauré, dispersion 0,05 à la hanche |
| Pas de tir en sprint au sol, arme baissée en sprint | Perdu | Restauré |
| Changement d'arme 0,3 s, rechargement auto si vide | Perdu | Restauré, SWAP_TIME d'origine |
| Sabre | Ajout refonte | Conservé en touche 3, il n'existait pas dans l'original |
| Roue d'objets Tab, 6 objets, or et cyan | Perdu | Restaurée : script ItemWheel.gd tel quel, noms français ajoutés sous les icônes car les emoji ne rendent pas partout |
| Longue-vue, FOV 20, vignette | Perdu | Restaurée, tube laiton d'origine à échelle 0,6 car envahissant en main |
| Boussole, aiguille rouge nord | Perdu | Restaurée, aiguille reste au nord |
| Lanterne, flamme et vraie lumière, portée 15 puis 25 levée | Perdu | Restaurée, clic pour allumer |
| Carte parchemin levée devant le visage | Perdu | Restaurée, adaptée : elle marque nos îles et forts CTF au lieu du terrain 2000 m rendu en SubViewport |
| Seau, balancement | Perdu | Restauré, éclaboussure si on est dans l'eau |
| Banane, 5 au départ, +40 PV, animation bouche | Transformé : soin illimité +35 | Restaurée : compteur, +40 PV, touche B ou roue |
| Bananes et caisses de munitions dans le monde | Perdu | Restaurées : scripts Banana.gd et AmmoBox.gd tels quels, sur chaque pont et dans chaque fort, prompts PICK UP BANANA et REPLENISH AMMO d'origine |
| Vitesses 5, 9, 2,5 accroupi, nage 5, saut 8, gravité x2,2 | Transformé : 4,6 et 7,4 | Restaurées telles quelles, accroupi Ctrl ajouté |
| FOV 75 réglable, sprint +10, sensibilité 0,002 | Transformé : 74 fixe | Restaurés via SettingsManager d'origine, autoload rebranché |
| HUD : santé et munitions haut gauche, heure et coordonnées haut droite, crosshair carré | Transformé : épuré méconnaissable | Restauré, fondu de la barre de santé comme HUD.gd, score et minimap CTF conservés réduits |
| Menu sidebar 400 px, PIRATES cyan, JOUER OPTIONS QUITTER | Transformé : panneau centré violet | Restauré, structure et textes des traductions d'origine |
| Panneaux HÉBERGER EXPÉDITION et REJOINDRE ÉQUIPAGE, seed et IP | Perdu | Restaurés, adaptés solo : héberger lance l'expédition, rejoindre dit honnêtement que le multijoueur n'est pas rebranché |
| Options GAMEPLAY CONTRÔLES AUDIO, FOV, sensibilité, volumes | Transformé : qualité et volumes seuls | Restaurées, qualité graphique de la refonte gardée dans GAMEPLAY |
| Pause sidebar, PAUSE, REPRENDRE OPTIONS DÉCONNEXION QUITTER | Transformé | Restaurée, sous-titre d'origine |
| Sons shoot, reload, walk, underwater, open, switch | Gardés | Gardés, shoot branché sur le pistolet et le sniper |
| Radeau RigidBody pilotable | Transformé en navires habités | Gardé transformé : barre, voiles, ancre, canons, c'est l'amélioration demandée |
| Terrain procédural 2000 m, jour et nuit | Transformé en îles CTF et cycle 480 s | Gardé transformé, heure affichée au HUD comme l'original |
| Multijoueur ENet, hôte et rejoindre par IP | Perdu | Non restauré ce soir, dit dans le menu, chantier séparé |
| Blunderbuss, stats dans WeaponStats | Perdu | Stats conservées dans le fichier, pas de slot dans l'original non plus |

## Améliorations conservées

Première personne de A à Z, navire habité, terrain des îles
corrigé et marchable, CTF à pied, équipages bots, Godot 4.4.1
et Jolt, navigation Recast native, tactile mobile, qualité
adaptative, musique originale en streaming sur le web.

Passe bots et performance du 18 décembre 2026 au soir : le joueur
ne consomme plus un poste de bot dans les rôles de navires, les
deux matelots de chaque pont prennent des postes de canon,
réparation, vigie ou patrouille sans traverser mâts, canons ni
barre, et les trois gardes de chaque fort patrouillent sur un
navmesh Recast en grille avec trous pour murs, tours, donjon,
bâtiments, mât du drapeau et cargaison. Le couloir de porte est
inclus. Acquisition, ligne de vue à travers murs et terrain, et
précision dépendent de la difficulté. Le mât de drapeau rouge est
maintenant symétrique du violet, côté centre de la carte, comme le
reste du fort. Échelles, barres et corps des bots sont fusionnés
en meshes partagés pour le web.

## Contrôles

ZQSD ou flèches marcher, souris regarder, Maj courir, Ctrl
s'accroupir, Espace sauter, F ou E interagir, 1 pistolet,
2 Eye of Reach, 3 sabre, molette pistolet et Eye of Reach, clic
attaquer ou utiliser l'objet en main, clic droit viser, R
recharger, Tab roue d'objets maintenu, B banane, X ranger
l'objet, Echap ou P pause. À la barre, Q et D gouvernent, Z et S
règlent les voiles. Au canon, clic tirer et G se propulser en
canon humain. À l'échelle du mât, Z et S grimper ou descendre,
F lâcher, Espace sauter. À la nage, Maj nager plus vite, Ctrl
plonger, Espace remonter à la surface, F près d'une échelle de
coque monter à bord.

Tactile : joystick marcher et naviguer, ACTION interagir, TIRER
attaquer ou tirer au canon, SAUT sauter, ARME cycler pistolet,
Eye of Reach et sabre, glisser regarder, bouton II pause. Pas de
roue d'objets, visée, accroupissement ni canon humain au tactile
pour l'instant.
