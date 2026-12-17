<div align="center">

# pirates

**Un jeu de pirates qui se navigue direct dans le navigateur.**

Océan Three.js, physique Rapier, bruit procédural pour le monde. Une version Godot vit dans le même repo, parce que certaines idées méritent deux moteurs.

![TypeScript](https://img.shields.io/badge/TypeScript-5.3-000000?style=flat-square&logo=typescript&logoColor=white)
![Three.js](https://img.shields.io/badge/Three.js-0.160-7C3AED?style=flat-square)
![Vite](https://img.shields.io/badge/Vite-5-7C3AED?style=flat-square)
![Godot](https://img.shields.io/badge/Godot-project-7C3AED?style=flat-square)

[Pourquoi pirates](#pourquoi-pirates) · [Ce que ça fait](#ce-que-ça-fait) · [Installation](#installation) · [Comment ça marche](#comment-ça-marche) · [Limites connues](#limites-connues)

[English](README.md) · **Français**

</div>

---

## Pourquoi pirates

Pirates est un terrain de jeu pour la navigation, la physique et les mondes procéduraux. La version web tourne partout, sans installation ni lanceur. Le projet Godot explore la même idée avec un vrai moteur de jeu.

## Ce que ça fait

- **Océan 3D** rendu avec Three.js, monde façonné par du bruit simplex.
- **Physique** via Rapier 3D, pour que le navire bouge avec du poids.
- **Version Godot** dans `godot_project/`, avec scènes, scripts, shaders et traductions.

## Installation

```bash
npm install
npm run dev      # serveur de dev Vite
npm run build    # typecheck + build de production
npm run preview  # prévisualiser le build
```

## Comment ça marche

`src/` se découpe en `config`, `core`, `entities`, `physics` et `world`, avec `main.ts` en point d'entrée. Côté Godot, `scenes/`, `scripts/` et `shaders/` vivent sous `godot_project/`.

## Limites connues

Version 0.2.0, prototype privé. Mer agitée à prévoir : les fonctionnalités arrivent quand elles sont fun, pas selon une roadmap.
