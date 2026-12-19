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

- **Monde ouvert** > océan de Gerstner avec shader d'eau custom, écume de rive et de sillage, neuf îles tropicales avec falaises, baies, lagon, chemins et points d’intérêt sur un vrai fond marin avec coraux et caustiques, bouées de chenal, deux bases fortifiées, cycle jour complet avec nuages qui dérivent.
- **Capture the flag** > vol, transport, drapeau perdu à la mer quand tu coules, retour de ton drapeau au contact, point seulement si le tien est à la maison. Premier équipage à 3 captures.
- **Première personne de A à Z** > tu vis sur le pont, tu marches pendant la navigation, tu prends la barre, tu hisses et bordes les voiles, tu jettes l'ancre, tu sers les canons à la main, tu abordes, tu nages, tu voles le drapeau à pied.
- **Une navigation qui se sent** > vent qui récompense ton allure, gîte et tangage transmis à ta vue, rubans de sillage, embruns d'étrave, tonneaux physiques Jolt qui roulent sur le pont.
- **Combat** > canons manuels visés à la souris, boulets balistiques, pistolet et Eye of Reach à un coup d'origine, sabre, roue d'objets avec longue-vue, boussole, lanterne, carte, seau et banane, dégâts localisés coque, barre et voiles, fumée, feu, réparations sur le pont, naufrage et respawn.
- **Équipages bots** > rôles de navires coordonnés, attaquants, défenseur, escortes du porteur, intercepteurs, retours en réparation, plus 18 bots à pied : deux matelots par navire qui servent le bord menacé, réparent ou font la vigie, et trois gardes par fort qui patrouillent jusqu’à la porte sur un navmesh Recast, interceptent les intrus et ne tirent qu’avec une ligne de vue dégagée. Trois difficultés, équilibrées sur des parties simulées entre bots.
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

Contrôles : ZQSD ou flèches marcher, souris regarder, Maj courir, Ctrl s’accroupir, Espace sauter, F ou E interagir (barre, voiles, ancre, canons, échelle du mât, réparations, abordage), 1 pistolet, 2 Eye of Reach, 3 sabre, molette pour pistolet et Eye of Reach, clic attaquer ou utiliser l’objet en main, clic droit viser, R recharger, Tab maintenu roue d’objets, B manger une banane, X ranger l’objet, Echap ou P pause. À la barre, Q et D gouvernent, Z et S hissent ou carguent les voiles. Au canon, clic tirer et G se propulser. À l’échelle du mât, Z et S grimper, F lâcher. À la nage : Maj nager plus vite, Ctrl plonger, Espace remonter, F près d’une échelle de coque monter à bord.

Dans le navigateur, sur mobile ou tablette, les contrôles tactiles apparaissent tout seuls : joystick virtuel pour marcher et naviguer, boutons ACTION, TIRER, SAUT et ARME, glisser pour regarder. Le tactile n’a pas encore de roue d’objets, de bouton de visée, d’accroupissement ni de bouton canon humain. Le téléchargement initial fait environ 10,9 Mo gzip, la musique arrive en arrière-plan pendant la partie, et la qualité s’adapte par subdivision de l’océan, particules, distance de détail et résolution 3D dynamique. Le preset d’export web exclut la musique, les tests et les anciennes scènes du pack. Détails et mesures dans `docs/WEB.md`.

## Comment ça marche

Tout le monde est construit en code depuis `godot_project/scripts/ctf/main.gd` : océan, îles, forts, navires, particules, menus, HUD. La géométrie statique est fusionnée par matériau, et les échelles, barres de navire et corps des bots sont des meshes fusionnés partagés, des centaines de palmiers et de merlons coûtent une poignée de draw calls. Les règles du drapeau, les rôles des bots et les constantes d'équilibrage vivent dans `scripts/ctf/logic.gd`, fonctions pures testées en headless dans `godot_project/tests/`, avec un smoke test d'interface, un simulateur de parties entre bots et un rapport de performance mesuré. Eau, voiles, bois, terrain, pierre et ciel ont leurs shaders custom dans `godot_project/shaders/`. Le renderer est GL Compatibility, c'est ce qui rend l'export web rapide et honnête. Les anciennes scènes et le prototype Three.js restent dans le repo en archives documentées, le jeu ne les utilise plus.

## Limites connues

Solo contre bots pour l'instant. Le multijoueur réseau est la prochaine passe, les règles sont déjà séparées du rendu pour le permettre. Navires et îles sont du low-poly stylisé construit en code, pas des modèles sculptés avec textures peintes, et l'eau n'a pas de reflets planaires, les caustiques sont un motif procédural simple sur le sable peu profond. Les performances web dépendent du GPU : la qualité basse coupe ombres, glow, MSAA, subdivision de l’océan, particules et distance de détail, et la résolution 3D s’adapte en partie. Les FPS réels restent à mesurer sur téléphone et GPU desktop. Les sons d'éclaboussure, de cloche de capture et d'impact de coque restent synthétisés, le repo n'a pas d'originaux pour ces trois-là.
