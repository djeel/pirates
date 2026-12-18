<div align="center">

# pirates

**First person, on deck. Steal their flag. Sail it home.**

A pirate capture-the-flag on open seas, built with Godot 4. One codebase, desktop and browser.

![Godot](https://img.shields.io/badge/Godot-4.4-000000?style=flat-square&logo=godotengine&logoColor=white)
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

- **Open world** > Gerstner ocean with a custom water shader, shore and wake foam, nine islands, navigation buoys, two fortified bases, a full day cycle with drifting clouds.
- **Capture the flag** > steal, carry, drop it when you sink, return your own flag by touching it, score only while yours is home. First crew to 3 captures wins.
- **First person, start to finish** > you live on deck, walk the ship while it sails, take the wheel, raise and trim the sails, drop anchor, serve the cannons by hand, board enemy ships, swim, and steal the flag on foot.
- **Sailing that feels like sailing** > wind that rewards your point of sail, heel and pitch transmitted to your view, wake ribbons, bow spray, Jolt Physics barrels rolling on deck.
- **Combat** > manual cannons aimed with the mouse, ballistic cannonballs, the original one-shot pistol and Eye of Reach, saber, item wheel with spyglass, compass, lantern, map, bucket and banana, localized damage to hull, rudder and sails, smoke, fire, deck repairs, sinking and respawn.
- **Bot crews** > coordinated roles, attackers, defender, carrier escorts, interceptors, repair runs. Three difficulties, balanced over simulated bot matches.
- **Menus and HUD** > main menu, pause, settings, a four step tutorial, live objective line, off-screen flag markers with distance, minimap with wind, heading wedges and flag states, end screen with your match stats.
- **Settings that persist** > difficulty, three graphics quality levels, music and effects volume, saved between sessions.
- **Sound** > the original soundtrack and ambience from the repo, four music tracks in rotation, waves and wind loops, real cannon and reload samples, spatialized.

## Play

Open the project in Godot 4.4 and press play, or export it:

```bash
godot --path godot_project
godot --headless --path godot_project --export-release "Web" exports/web/index.html
godot --headless --path godot_project --export-release "Linux" exports/linux/pirates.x86_64
```

Controls: ZQSD to walk, mouse to look, Shift to run, Space to jump, F to interact (wheel, sail winch, anchor capstan, cannons, repair hatch, ladders), G at a cannon to launch yourself as a human cannonball, Ctrl to dive while swimming, 1 pistol, 2 Eye of Reach, 3 saber, click to attack, right click to aim, R to reload, hold Tab for the item wheel, B to eat a banana, X to stow, Esc to pause. At the wheel, Q and D steer, Z and S raise or lower the sails.

In the browser, on mobile or tablet, touch controls appear on their own: a virtual joystick to walk, ACTION, FIRE, JUMP / WEAPON, CANNON G and DIVE buttons, drag to look around. The initial download is about 9 MB compressed, the soundtrack streams in the background while you play, and the 3D resolution adapts itself to hold a smooth frame rate. The `docs/` folder is the complete static site, ready for GitHub Pages or any static host, details and measurements in `docs/WEB.md`.

## How it works

The whole world is built in code from `godot_project/scripts/ctf/main.gd`: ocean, islands, forts, ships, particles, menus, HUD. Static geometry is merged per material, so hundreds of palms and merlons cost a handful of draw calls. The flag rules, bot roles and balance constants live in `scripts/ctf/logic.gd`, pure functions tested headless in `godot_project/tests/`, alongside a UI smoke test, a bot-versus-bot match simulator and a measured performance report. Water, sails, wood, terrain, stone and sky have custom shaders in `godot_project/shaders/`. The renderer is GL Compatibility, which is what makes the web export fast and honest. The older prototype scenes and the Three.js prototype stay in the repo as documented archives, the game no longer uses them.

## Known limits

Solo against bots for now. Networked multiplayer is the next pass, the rules are already separated from the rendering to make that possible. Ships and islands are stylized low-poly built in code, not sculpted models with painted textures, and there are no planar reflections or caustics in the water. Web performance depends on the GPU: mobile defaults to the low quality level and the 3D resolution adapts during play, real-device frame rates still need measuring on actual phones. The splash, capture bell and hull hit sounds are still synthesized, the repo has no originals for those three.
