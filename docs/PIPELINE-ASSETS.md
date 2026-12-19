# Pipeline assets 3D

Retour playtest du 2026-12-19 : la génération d'assets 3D n'est pas
au point, orientations fausses partout. Ce document fixe la méthode
pour les prochaines passes : conventions, outil choisi, contrôles
obligatoires avant commit.

## Diagnostic

Le bug type, vu dans la barre de navire (`fps.gd`, `_add_wheel`) :
le tore de la jante est ajouté sans rotation, donc dans son plan
natif XZ (anneau à plat, comme une roue posée au sol), pendant que
les rayons sont tournés autour de Z, donc dans le plan XY. Jante et
rayons ne sont pas coplanaires. Aucun test ne pouvait l'attraper :
les pièces étaient fusionnées via `append_from` avec des angles
d'Euler, sans transform inspectable ni mesure.

Cause racine : orientations composées à la main en Euler, sans
convention écrite ni vérification chiffrée. Le remède n'est pas un
outil plus gros, c'est une bibliothèque de helpers dont chaque
sortie est définie par des axes explicites et testée en chiffres.

## Conventions d'axes

Référence complète en tête de `godot_project/scripts/ctf/assets_lib.gd`,
vérifiée par AABB mesurées sous Godot 4.4.1 le 2026-12-19 :

- Monde : -Z avant, +Z arrière, +Y haut, +X droite.
- `CylinderMesh`, `CapsuleMesh` : axe Y, centrés à l'origine,
  `top_radius` côté +Y.
- `TorusMesh` : anneau dans le plan XZ, axe Y. Un anneau vertical
  transversal (plan XY, axe Z) exige une rotation de PI/2 sur X.
- `BoxMesh` : `size` = (x, y, z), centré.
- `SphereMesh` : `radius` en XZ, `height` en Y.
- `QuadMesh` : plan XY, face +Z. `PlaneMesh` : plan XZ, face +Y.
- `PrismMesh` : arête haute le long de Z, pentes dans le plan XY.

## Décision : helpers GDScript, pas Blender pour l'instant

### État des lieux mesuré

- Tous les meshes du jeu sont procéduraux (primitives fusionnées
  dans `fps.gd` et `main.gd`). `godot_project/assets/` ne contient
  que de l'audio, zéro modèle 3D.
- Pack web actuel : 1,26 Mo, téléchargement initial 9,2 Mo gzip
  dont 8,0 Mo de moteur (voir `docs/WEB.md`). Les assets 3D
  procéduraux pèsent zéro octet dans le pack.
- Direction artistique : low-poly, couleurs plates, formes simples
  (coque, mâts, tonneaux, canons, barre). Aucune forme organique
  ni sculptée au programme.
- Blender n'est pas installé sur la machine de travail et les
  listes apt y sont vides : l'installer serait un téléchargement
  de plusieurs centaines de Mo plus la mise en place d'une chaîne
  d'export, sans gain démontré pour des formes de ce niveau.
  Aucun essai Blender n'a donc été fait, et ce document ne prétend
  pas le contraire.

### Comparaison honnête

| Critère | Helpers GDScript | Blender headless > glTF |
| --- | --- | --- |
| Poids web | 0 octet, le code génère les meshes | Chaque modèle ajoute ses Ko au pack de 1,26 Mo |
| Itération | Modifier un paramètre, relancer un test headless en 2 s | Modifier le .blend ou le script bpy, réexporter, réimporter, vérifier l'import |
| Paramétrique | Natif : taille de coque, nombre de rayons, variantes d'équipe par couleur | Figé à l'export, une variante = un fichier de plus |
| Formes complexes | Limité aux primitives et fusions | Supérieur dès qu'il faut une coque galbée, un personnage, de l'UV |
| Orientation | Définie par Basis explicites, testée en chiffres | Conversion d'axes Blender (Z haut) vers glTF/Godot (Y haut, -Z avant) à chaque export, source classique d'objets couchés ou retournés |
| Revue | Diff de code lisible, tests en CI headless | Binaires .blend et .glb opaques en diff |
| Coût d'entrée | Fait : `assets_lib.gd` + 50 contrôles verts | Installation, scripts bpy, presets d'export, discipline d'origine et d'échelle |

Le point décisif : le problème du playtest est un problème
d'orientation et de vérification, pas de richesse de formes.
Blender déplacerait le problème (conversion d'axes à l'export,
origines à discipliner dans chaque .blend) sans le résoudre,
et ajouterait du poids à un pack web déjà dominé par le moteur.

### Quand réévaluer Blender

Réouvrir la question si un asset exige une forme non primitive
(coque galbée lisse, personnage articulé, voile déformée) ou si
Jules veut modéliser à la main. Dans ce cas, l'essai minimal avant
adoption : un asset réel exporté en glTF, importé, capturé sous
3 angles, poids mesuré dans le pack, et convention d'axes écrite
(origine au pivot de gameplay, -Z avant après import). Pas
d'adoption sur promesse.

## Méthode pour les prochaines passes

1. Construire uniquement via `scripts/ctf/assets_lib.gd`
   (`CtfAssets`) : `tube_between`, `ring_vertical`, `radial_copies`,
   `oriented_box`, `merge_node`, `mat`. Aucun `append_from` avec
   Euler composé à la main dans le code de gameplay.
2. Chaque nouvel asset composé expose ses pièces (`*_parts`) ou au
   minimum un AABB attendu, pour pouvoir le tester sans capture.
3. Ajouter les mesures au test d'orientation ou à un smoke dédié :
   axe principal, plan, pivot, AABB. Un asset sans mesure n'est
   pas terminé.
4. Captures de contrôle obligatoires, 3 angles minimum, avant
   commit : face (+Z), profil (+X), dessus (+Y), asset isolé sur
   fond neutre avec un repère d'axes visible si possible. Les
   captures existantes (`tests/capture_*.gd`) servent de modèle.
   Une capture en jeu ne suffit pas : elle masque les pièces
   couchées ou retournées derrière le décor.
5. Regarder les captures avant de committer, pas après. Le test
   chiffré attrape les axes, la capture attrape le reste (échelle,
   proportions, pivot visuel).

## Checklist orientation avant commit

- [ ] Aucun Euler composé à la main pour orienter une pièce.
- [ ] Pivot documenté et à l'endroit du gameplay (centre de
      rotation, point d'attache), vérifié par le test ou l'AABB.
- [ ] Axe principal de l'asset aligné sur la convention annoncée
      (-Z avant, +Y haut), mesuré, pas supposé.
- [ ] Pièces coplanaires quand elles doivent l'être (jante et
      rayons, échelle et coque, canon et affût).
- [ ] Test headless vert, exit 0, chiffres imprimés.
- [ ] Captures 3 angles produites et regardées.
- [ ] Aucun matériau créé en double : passer par `CtfAssets.mat`.
- [ ] Draw calls : fusion par matériau via `merge_node`, pas un
      MeshInstance3D par primitive.

## Limites connues

- Les helpers couvrent primitives, tubes, anneaux, radial et
  fusions. Pas de CSG, pas de déformation, pas d'UV custom :
  les formes galbées resteront approximées en facettes, ce qui
  colle à la direction low-poly actuelle.
- `merge_parts` ignore les matériaux des pièces ; `merge_node`
  groupe par matériau. Mélanger les deux sans le savoir donne un
  asset monochrome.
- La bibliothèque est neuve et pas encore branchée sur `fps.gd`
  ni `main.gd` : la migration de la barre et des autres pièces
  fautives est la passe suivante, asset par asset, avec captures.
