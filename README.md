<div align="center">

# pirates

**A pirate game you sail straight from the browser.**

Three.js ocean, Rapier physics, procedural noise for the world. A Godot version lives in the same repo, because some ideas deserve two engines.

![TypeScript](https://img.shields.io/badge/TypeScript-5.3-000000?style=flat-square&logo=typescript&logoColor=white)
![Three.js](https://img.shields.io/badge/Three.js-0.160-7C3AED?style=flat-square)
![Vite](https://img.shields.io/badge/Vite-5-7C3AED?style=flat-square)
![Godot](https://img.shields.io/badge/Godot-project-7C3AED?style=flat-square)

[Why pirates](#why-pirates) · [What it does](#what-it-does) · [Install](#install) · [How it works](#how-it-works) · [Known limits](#known-limits)

**English** · [Français](README.fr.md)

</div>

---

## Why pirates

Pirates is a playground for sailing, physics and procedural worlds. The web build runs anywhere, no install, no launcher. The Godot project explores the same idea with a real game engine.

## What it does

- **3D ocean** rendered with Three.js, world shaped by simplex noise.
- **Physics** through Rapier 3D, so the ship moves like it has weight.
- **Godot version** in `godot_project/` with scenes, scripts, shaders and translations.

## Install

```bash
npm install
npm run dev      # Vite dev server
npm run build    # typecheck + production build
npm run preview  # preview the build
```

## How it works

`src/` splits into `config`, `core`, `entities`, `physics` and `world`, with `main.ts` as the entry point. The Godot side keeps its own `scenes/`, `scripts/` and `shaders/` under `godot_project/`.

## Known limits

Version 0.2.0, private prototype. Expect rough seas: features land when they are fun, not on a roadmap.
