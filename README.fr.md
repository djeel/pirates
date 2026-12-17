<div align="center">

# pirates

**Vole leur drapeau. Ramène-le chez toi. Coule ceux qui protestent.**

Un capture the flag pirate en pleine mer, construit avec Godot 4. Un seul code, bureau et navigateur.

![Godot](https://img.shields.io/badge/Godot-4.3-000000?style=flat-square&logo=godotengine&logoColor=white)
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

- **Monde ouvert** > océan animé avec shader d'eau custom, écume sur les crêtes, neuf îles, palmiers, rochers, deux bases fortifiées.
- **Capture the flag** > vol, transport, drapeau perdu à la mer quand tu coules, retour de ton drapeau au contact, point seulement si le tien est à la maison. Premier équipage à 3 captures.
- **Combat naval** > bordées des deux côtés, boulets balistiques, particules d'éclaboussure et d'impact, naufrage et respawn.
- **Équipages bots** > attaquants, défenseur, chasseurs de drapeau et escortes. Ils tirent quand tu passes dans leur bordée.
- **HUD** > score, état des drapeaux, intégrité de la coque, vitesse, minimap en direct.
- **Son** > canon, éclaboussures, impacts de coque et cloches de capture, générés et spatialisés.

## Jouer

Ouvre le projet dans Godot 4.3 et appuie sur play, ou exporte-le :

```bash
godot --path godot_project
godot --headless --path godot_project --export-release "Web" exports/web/index.html
godot --headless --path godot_project --export-release "Linux" exports/linux/pirates.x86_64
```

Contrôles : ZQSD ou flèches pour naviguer, Maj pour la pleine voile, A et E pour les bordées bâbord et tribord, souris maintenue pour la caméra, R pour recommencer.

## Comment ça marche

Tout le monde est construit en code depuis `godot_project/scripts/ctf/main.gd` : océan, îles, forts, navires, particules, HUD. Les règles du drapeau vivent dans `scripts/ctf/logic.gd`, pures et testées en headless dans `godot_project/tests/`. L'eau et les voiles ont des shaders custom dans `godot_project/shaders/`. Le renderer est GL Compatibility, c'est ce qui rend l'export web rapide et honnête. Les anciennes scènes du prototype restent dans le repo en archive, le jeu ne les utilise plus.

## Limites connues

Solo contre bots pour l'instant. Le multijoueur réseau est la prochaine passe, les règles sont déjà séparées du rendu pour le permettre. Les navires sont du low-poly stylisé construit en primitives, pas des modèles sculptés. Les performances web dépendent du GPU, ombres et glow sont les premiers réglages à baisser sur les machines faibles.
