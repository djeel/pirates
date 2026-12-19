# Références UI

Recherche du 19 décembre 2026, avant la refonte des interfaces.
Objectif : repartir de références de jeux aboutis, pas de l'ancien GUI.

## Sea of Thieves

- HUD quasi absent : santé et munitions en coin, le reste vit dans le
  monde (boussole, carte, longue-vue en main). La santé disparaît à
  pleine vie. Leçon retenue : rien de permanent à l'écran, chaque
  information apparaît en contexte puis s'efface.
  Source : https://ssvar.ch/7-lessons-sea-of-thieves-can-teach-us-about-great-vr-game-design/
- La carte au trésor tenue en main remplace journal de quêtes,
  marqueurs et minimap : parchemin, grille, croix. Leçon retenue :
  pas de minimap par défaut, la carte en main et la pause donnent
  l'objectif.
  Source : https://playcraft.space/gallery/sea-of-thieves/treasure-map-held-open/
- Roue d'objets radiale maintenue (Q ou LB), sélection au stick ou à
  la souris, relâcher pour équiper, raccourcis chiffres en secours.
  Leçon retenue : roue maintenue, secteur survolé agrandi et nommé au
  centre, geste de sortie écrit au centre.
  Sources : https://news.xbox.com/en-us/2018/03/16/sea-of-thieves-controls-feature-xbox-one-windows-10/
  et https://support.seaofthieves.com:443/articles/360026570874
- Menus front-end en cartes illustrées avec onglets, pas de listes
  administratives. Leçon retenue : écrans en cartes, navigation
  horizontale courte, action principale évidente.
  Source : https://forums.unrealengine.com/t/sea-of-thieves-like-main-menu/467422

## Principes généraux de HUD et menus

- HUD minimum viable : permanent seulement ce qui sert à survivre,
  contextuel pour prompts et objectifs, à la demande pour le reste.
  Coins pour le persistant, centre pour le momentané, fondu quand
  l'information expire.
  Source : https://www.strayspark.studio/blog/game-ui-ux-design-principles
- Visibilité contextuelle en quatre états : caché, aperçu bref,
  persistant, détaillé à la demande. Santé cachée à pleine vie,
  munitions quand l'arme est sortie.
  Source : https://github.com/mte90/dotfiles/blob/HEAD/.config/opencode/skills/game-ui-design/references/patterns.md
- Menus peu profonds, retour toujours visible, pause instantanée,
  réglages regroupés par catégorie, retour d'action visuel et sonore
  immédiat.
  Source : https://skilldb.dev/skills/game-design-skills/game-ui-ux

## Accessibilité, chiffres

- Texte : minimum 18 px de hauteur de corps à 1080p sur PC, 26 px
  sur console, échelle jusqu'à 200 % sans perte de contenu.
  Source : https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-101-text-display
- Contraste : 4.5:1 pour le texte standard, 3:1 pour le grand texte
  et les éléments inactifs, placeholders compris.
  Source : https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-102-contrast
- Synthèse chiffrée des deux guides ci-dessus, HUD et menus compris.
  Source : https://playtested.guide/make-games/guides/ui-ux-for-games/

## Traduction dans Pirates

- Design system chaud caraïbes sobre : teck sombre, sable, corail en
  action principale, lagon en accent secondaire rare, filets fins.
- Écrans : en-tête haut, onglets horizontaux, cartes de contenu,
  zone défilante pour qu'aucun texte ne soit coupé sur mobile.
- États explicites : hover, focus clavier visible, pressed,
  selected coché, disabled lisible à 3:1 minimum.
- HUD contextuel quasi invisible : santé en segments seulement
  blessé, arme au changement, prompt une ligne en contexte, bannière
  score et objectif en fondu, tactile transparent au repos et
  boutons seulement utiles au contexte.
- Roue : anneau teck, secteur corail au survol, nom et geste au
  centre, rayon borné à l'écran.
