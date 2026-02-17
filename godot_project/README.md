# 🏴‍☠️ Pirates Godot

Un environnement de pirate stylisé, immersif et techniquement avancé, propulsé par **Godot 4.6**. Explorez un archipel généré de manière procédurale en solo ou avec des amis grâce au mode **multijoueur** intégré.

## 🤝 Mode Multijoueur

Le projet inclut désormais un système multijoueur complet utilisant l'API haut niveau de Godot 4.

- **Démarrage** : Au lancement, un menu vous permet de choisir entre **HOST** (Héberger) ou **JOIN** (Rejoindre).
- **Synchronisation du Monde** : Le serveur (Hôte) génère le monde et transmet automatiquement le "seed" aux clients pour garantir que tous les joueurs explorent exactement le même archipel.
- **Interaction Synchrone** : Le déplacement des joueurs, l'équipement des objets et même le pilotage du radeau sont synchronisés en temps réel.

## 🌟 Présentation

Bienvenue dans **Pirates Godot**. Ce projet n'est pas seulement un jeu, c'est une vitrine technique de ce que Godot 4 peut accomplir en matière de génération procédurale, de shaders personnalisés et d'optimisation de rendu à grande échelle.

---

## 🎨 Style Graphique & Ambiance

Le projet adopte une esthétique **stylisée "Premium"**, inspirée des packs de shaders modernes.

- **Cycle Jour/Nuit Dynamique** : Les couleurs du ciel, de l'eau et de la brume évoluent en temps réel (aurores boréales, couchers de soleil flamboyants, nuits étoilées).
- **Rendu Avancé** : Utilisation intensive du mode **Forward Plus** pour des effets de post-traitement de haute qualité :
  - **SSAO (Ambient Occlusion)** : Pour des ombres de contact réalistes.
  - **SSIL (Indirect Lighting)** : Pour un rebond de lumière subtil et immersif.
  - **Brouillard Volumétrique** : Pour une profondeur atmosphérique qui change selon l'heure.
- **Shaders Personnalisés** :
  - **Eau** : Rendu stylisé avec vagues gérées par le vertex shader, couleurs de profondeur et effets de mousse.
  - **Terrain** : Shader multi-textures avec transitions douces entre le sable, l'herbe et la roche.
  - **Ciel** : Shader procédural incluant nuages dynamiques, étoiles et transitions de couleurs "Minecraft-Shader style".

---

## 🕹️ Commandes & Gameplay

### Contrôles de base
| Action | Touche |
| :--- | :--- |
| **Déplacement** | `Z` `Q` `S` `D` (ou `W` `A` `S` `D`) |
| **Courir** | `Shift` |
| **S'accroupir** | `Ctrl` |
| **Sauter** | `Espace` (Nager vers le haut dans l'eau) |
| **Interagir** | `E` (Utiliser le radeau) |
| **Ranger l'item** | `X` |
| **Régénérer le monde** | `N` |
| **Roue des objets** | `Tab` (Maintenir et choisir à la souris) |

### Système d'Objets
Chaque objet a un comportement spécifique une fois équipé :
- **🔭 Longue-vue** : Cliquez gauche pour zoomer avec un effet d'overlay circulaire.
- **🧭 Boussole** : Cliquez gauche pour la lever et lire l'orientation précise.
- **🏮 Lanterne** : Cliquez gauche pour l'allumer/éteindre. Cliquez droit pour la lever.
- **🗺️ Carte** : Cliquez gauche pour lever un parchemin 3D affichant une carte générée en temps réel de votre monde.
- **🪣 Seau** : Cliquez gauche pour effectuer une animation de "scoop".

---

## ⚙️ Systèmes Techniques (A à Z)

### 1. Génération de Terrain Procédurale
Le monde est un archipel de 2km par 2km généré à partir d'un **seed** unique.
- **Cœur Algorithmique** : Utilisation de `FastNoiseLite` pour le bruit simplex et fractal.
- **Masques d'Îles** : Les îles ne sont pas de simples taches de bruit ; elles sont définies par des structures mathématiques (IslandDef) incluant rotation, élongation et rugosité personnalisée.
- **Multi-threading** : La génération est déchargée sur le `WorkerThreadPool` pour éviter les saccades (freezes) du jeu pendant la construction du monde.

### 2. Optimisation des Performances
Pour afficher des milliers d'arbres et de rochers sans chute de FPS :
- **MultiMeshInstance3D** : Les arbres, buissons et rochers sont fusionnés en lots (batches) pour réduire les appels de rendu (draw calls).
- **Système de LOD de Distance** : Les objets lointains disparaissent ou réduisent leur complexité automatiquement.
- **Bulle de Physique Dynamique** : Seuls les arbres à proximité immédiate du joueur possèdent des collisions actives. Elles sont créées et détruites à la volée.

### 3. Navigation & Interaction
- **Le Radeau** : Utilise un système de parentage dynamique. Quand vous interagissez avec le radeau, le joueur devient un enfant physique du radeau, assurant une stabilité parfaite du mouvement sur l'eau agitée.
- **Génération de Carte en Arrière-plan** : Lorsque vous équipez la carte, une vue "top-down" du monde est calculée dans un thread séparé et rendue sur une texture de Viewport portée par le parchemin 3D.

---

## 🛠️ Stack Technique

- **Moteur** : [Godot Engine 4.6](https://godotengine.org/)
- **Langage** : GDScript 2.0
- **Rendu** : Forward+ (Vulkan)
- **Internationalisation** : Support du Français (par défaut), Anglais et Espagnol.

---

## 🌍 Traductions
Le projet utilise le système de localisation natif de Godot. Si vous modifiez les textes, assurez-vous de mettre à jour le fichier `translations/translations.csv` et de les traduire dans les fichiers `.po` respectifs.

---

📌 *Créé avec passion pour l'exploration et la technique Godot.*
