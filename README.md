# Obada Gaming 👑

A royal-themed browser game portal. No install, no build step: open `index.html` from any static host (e.g. GitHub Pages).

## Games

### 🌪️ Tornado Maze (3D)
Roll the ball to the golden tile across **50 stages** that get bigger as you go.

- **Easy (1–10):** learn the ropes.
- **Medium (11–30):** roaming tornadoes appear. Touching one costs **+5 s**. Mazes have a few loops so you can route around them.
- **Hard (31–50):** more, faster tornadoes that sometimes hunt you.
- Each stage's maze is always the same (seeded), so best times are fair. Beat the **par time** for ★★★.
- The clock starts on your first move.

| Action | Keyboard | Touch | Gamepad |
|---|---|---|---|
| Move | Arrows / WASD | On-screen pad | Stick / D-pad |
| Pause | P / Esc | ⏸ button | Start |
| Restart | R | Pause menu | — |
| Minimap | M | 🗺 button | — |
| Next stage (after a win) | N | Button | — |

Progress (unlocked stages, best times, stars), language and sound settings are saved in `localStorage` on the device.

## Features
- English / Arabic UI with full RTL layout (auto-detected, switchable).
- Responsive layout. Touch controls appear on any touch device, phone or tablet.
- Phone back button exits the game. The game auto-pauses when the tab is hidden.
- three.js is loaded lazily only when you press Play, so the portal itself loads instantly.

## Project structure
```
index.html          markup + SEO / Open Graph meta
css/style.css       all styles
js/app.js           site shell: nav, i18n, progress, stage picker, HUD, panels
js/game.js          3D engine (three.js r160): rendering, physics, tornadoes, minimap
js/maze.js          pure maze logic (generation, BFS, scoring), unit-tested
js/i18n.js          EN / AR strings
js/storage.js       saved progress
js/audio.js         synthesized sound effects (no audio files)
tests/              node:test unit tests for maze.js
```

## Develop
```bash
npm test      # unit tests (Node 18+), no dependencies
npm start     # serve locally on http://localhost:8080
```
ES modules need to be served over HTTP. Opening the file with `file://` won't work.
