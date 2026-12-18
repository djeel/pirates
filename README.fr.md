<div align="center">

# pirates

**Première personne, sur le pont. Vole leur drapeau. Ramène-le chez toi.**

Un capture the flag pirate en pleine mer, construit avec Godot 4. Un seul code, bureau et navigateur.

![Godot](https://img.shields.io/badge/Godot-4.4-000000?style=flat-square&logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-7C3AED?style=flat-square)
![Web](https://img.shields.io/badge/Export-Web-7C3AED?style=flat-square)
![Linux](https://img.shields.io/badge/Export-Linux-7C3AED?style=flat-square)

[Pourquoi pirates](#pourquoi-pirates) · [Ce que ça fait](#ce-que-ça-fait) · [Jouer](#jouer) · [Comment ça marche](#comment-ça-marche) · [Limites connues](#limites-connues)

[English](README.md) · **Français**

</div>

---

## Pourquoi pirates

Sea of Thieves, sans les écrans de chargement ni l'abonnement. Deux équipages, deux forts insulaires, un drapeau chacun. Tu arrives à la voile, tu prends le leur, tu le ramènes chez toi pendant que les boulets de canon donnent leur avis. Des bots complètent les deux équipages, la partie commence dès que toi.

## Ce que ça fait

- **Monde ouvert** > océan de Gerstner avec shader d'eau custom, écume de rive et de sillage, neuf îles, bouées de chenal, deux bases fortifiées, cycle jour complet avec nuages qui dérivent.
- **Capture the flag** > vol, transport, drapeau perdu à la mer quand tu coules, retour de ton drapeau au contact, point seulement si le tien est à la maison. Premier équipage à 3 captures.
- **Première personne de A à Z** > tu vis sur le pont, tu marches pendant la navigation, tu prends la barre, tu hisses et bordes les voiles, tu jettes l'ancre, tu sers les canons à la main, tu abordes, tu nages, tu voles le drapeau à pied.
- **Une navigation qui se sent** > vent qui récompense ton allure, gîte et tangage transmis à ta vue, rubans de sillage, embruns d'étrave, tonneaux physiques Jolt qui roulent sur le pont.
- **Combat** > canons manuels visés à la souris, boulets balistiques, pistolet et Eye of Reach à un coup d'origine, sabre, roue d'objets avec longue-vue, boussole, lanterne, carte, seau et banane, dégâts localisés coque, barre et voiles, fumée, feu, réparations sur le pont, naufrage et respawn.
- **Équipages bots** > rôles coordonnés, attaquants, défenseur, escortes du porteur, intercepteurs, retours en réparation. Trois difficultés, équilibrées sur des parties simulées entre bots.
- **Menus et HUD** > menu principal, pause, réglages, tutoriel en quatre étapes, objectif en direct, marqueurs de drapeaux hors écran avec distance, minimap avec vent, caps et état des drapeaux, écran de fin avec tes stats de partie.
- **Réglages persistants** > difficulté, trois niveaux de qualité graphique, volumes musique et effets, sauvegardés entre les sessions.
- **Son** > la bande-son et les ambiances d'origine du repo, quatre pistes en rotation, boucles de vagues et de vent, vrais échantillons de canon et de rechargement, spatialisés.

## Jouer

Ouvre le projet dans Godot 4.4 et appuie sur play, ou exporte-le :

```bash
godot --path godot_project
godot --headless --path godot_project --export-release "Web" exports/web/index.html
godot --headless --path godot_project --export-release "Linux" exports/linux/pirates.x86_64
```

Contrôles : ZQSD marcher, souris regarder, Maj courir, Espace sauter, F interagir (barre, treuil des voiles, cabestan d'ancre, canons, trappe de réparation, échelles), G au canon pour le canon humain, Ctrl plonger en nageant, 1 pistolet, 2 Eye of Reach, 3 sabre, clic attaquer, clic droit viser, R recharger, Tab maintenu roue d'objets, B manger une banane, X ranger l'objet, Echap pause. À la barre, Q et D gouvernent, Z et S hissent ou carguent les voiles.

Dans le navigateur, sur mobile ou tablette, les contrôles tactiles apparaissent tout seuls : joystick virtuel pour naviguer, boutons ACTION, TIRER, SAUT / ARME, CANON G et PLONGER, glisser pour la caméra, pincer pour zoomer. Le téléchargement initial fait environ 9 Mo compressés, la musique arrive en arrière-plan pendant la partie, et la résolution 3D s'adapte pour garder un framerate fluide. Le dossier `docs/` contient le site statique complet, prêt pour GitHub Pages ou tout hébergeur statique, détails et mesures dans `docs/WEB.md`.

## Comment ça marche

Tout le monde est construit en code depuis `godot_project/scripts/ctf/main.gd` : océan, îles, forts, navires, particules, menus, HUD. La géométrie statique est fusionnée par matériau, des centaines de palmiers et de merlons coûtent une poignée de draw calls. Les règles du drapeau, les rôles des bots et les constantes d'équilibrage vivent dans `scripts/ctf/logic.gd`, fonctions pures testées en headless dans `godot_project/tests/`, avec un smoke test d'interface, un simulateur de parties entre bots et un rapport de performance mesuré. Eau, voiles, bois, terrain, pierre et ciel ont leurs shaders custom dans `godot_project/shaders/`. Le renderer est GL Compatibility, c'est ce qui rend l'export web rapide et honnête. Les anciennes scènes et le prototype Three.js restent dans le repo en archives documentées, le jeu ne les utilise plus.

## Limites connues

Solo contre bots pour l'instant. Le multijoueur réseau est la prochaine passe, les règles sont déjà séparées du rendu pour le permettre. Navires et îles sont du low-poly stylisé construit en code, pas des modèles sculptés avec textures peintes, et l'eau n'a ni reflets planaires ni caustiques. Les performances web dépendent du GPU : choisis la qualité basse dans les réglages sur les machines faibles, elle coupe ombres, glow, MSAA et subdivision de l'océan. Les sons d'éclaboussure, de cloche de capture et d'impact de coque restent synthétisés, le repo n'a pas d'originaux pour ces trois-là.
