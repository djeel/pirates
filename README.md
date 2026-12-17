<div align="center">

# pirates

**Steal their flag. Sail it home. Sink anyone who objects.**

A pirate capture-the-flag on open seas, built with Godot 4. One codebase, desktop and browser.

![Godot](https://img.shields.io/badge/Godot-4.3-000000?style=flat-square&logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-7C3AED?style=flat-square)
![Web](https://img.shields.io/badge/Export-Web-7C3AED?style=flat-square)
![Linux](https://img.shields.io/badge/Export-Linux-7C3AED?style=flat-square)

[Why pirates](#why-pirates) · [What it does](#what-it-does) · [Play](#play) · [How it works](#how-it-works) · [Known limits](#known-limits)

**English** · [Français](README.fr.md)

</div>

---

## Why pirates

Sea of Thieves, minus the loading screens and the subscription. Two crews, two island forts, one flag each. You sail in, grab theirs, and bring it home while cannonballs argue otherwise. Bots fill both crews, so a match starts the second you do.

## What it does

- **Open world** > animated ocean with a custom water shader, foam on the crests, nine islands, palm trees, rocks, two fortified bases.
- **Capture the flag** > steal, carry, drop it when you sink, return your own flag by touching it, score only while yours is home. First crew to 3 captures wins.
- **Naval combat** > broadsides from both sides, ballistic cannonballs, splash and impact particles, sinking and respawn.
- **Bot crews** > attackers, a defender, flag chasers and escorts. They shoot when you cross their broadside.
- **HUD** > score, flag states, hull integrity, speed, live minimap.
- **Sound** > cannon, splash, hull hits and capture bells, generated and spatialized.

## Play

Open the project in Godot 4.3 and press play, or export it:

```bash
godot --path godot_project
godot --headless --path godot_project --export-release "Web" exports/web/index.html
godot --headless --path godot_project --export-release "Linux" exports/linux/pirates.x86_64
```

Controls: ZQSD or arrows to sail, Shift for full sail, A and E for port and starboard broadsides, hold the mouse to move the camera, R to restart.

## How it works

The whole world is built in code from `godot_project/scripts/ctf/main.gd`: ocean, islands, forts, ships, particles, HUD. The flag rules live in `scripts/ctf/logic.gd`, pure and unit tested headless in `godot_project/tests/`. Water and sails have custom shaders in `godot_project/shaders/`. The renderer is GL Compatibility, which is what makes the web export fast and honest. The older prototype scenes stay in the repo as an archive, the game no longer uses them.

## Known limits

Solo against bots for now. Networked multiplayer is the next pass, the rules are already separated from the rendering to make that possible. Ships are stylized low-poly built from primitives, not sculpted models. Web performance depends on the GPU, shadows and glow are the first things to tune down on weak machines.
