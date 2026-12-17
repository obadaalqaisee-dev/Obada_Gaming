# Obada Gaming 👑

A royal-themed browser game portal. No install, no build step: open `index.html` from any static host (e.g. GitHub Pages).

## Games (10)

| Game | Type | Idea |
|---|---|---|
| 🌪️ **Tornado Maze** | 3D | 50 seeded maze stages, roaming tornadoes, par times & ★★★ |
| 🪂 **Sky Glider** | 3D | Fly over a sunset archipelago, thread golden rings to refill energy |
| 🌀 **Hyper Tunnel** | 3D | Race down a neon tube, rotate around the walls through the gaps |
| ⚔️ **Shadow Fighter** | 2D action | Top-down arena survival: sword combos, waves and bosses |
| 🪐 **Orbit Hop** | 2D arcade | Orbit a planet, launch at the right moment, get caught by the next |
| 💎 **Prism Path** | 2D puzzle | Rotate mirrors to bend a light beam into the crystal (generated, always solvable) |
| 👑 **Crown Runner** | 2D action | One-button rooftop runner with double jump |
| 🧱 **Crown Breaker** | 2D arcade | Brick breaker with level patterns and power-ups |
| 🐍 **Royal Snake** | 2D classic | Snake with golden apples and swipe controls |
| 🃏 **Royal Memory** | 2D puzzle | Card pairs against an hourglass, boards grow each level |

Every game works with the keyboard, mouse, gamepad and touch (joystick, D-pad, action button, swipe or tap, depending on the game). Scores go into a local **Hall of Fame** (top 10 per game). Direct links such as `index.html#play=tunnel` open a game straight away.

## Features
- English / Arabic UI with full RTL layout (auto-detected, switchable).
- Responsive layout. Touch controls appear on any touch device, phone or tablet.
- Phone back button exits the game. The game auto-pauses when the tab is hidden.
- three.js is loaded lazily only when you press Play, so the portal itself loads instantly.

## Project structure
```
index.html          markup + SEO / Open Graph meta
css/style.css       all styles
js/app.js           portal: carousel, library, search, favorites, hall of fame, launching
js/catalog.js       the game library (add a game here)
js/arcade.js        shared shell for arcade games: loop, HUD, panels, input, scores
js/games/*.js       one file per arcade game (glider/tunnel use three.js)
js/thumbs.js        procedural animated cover art for every card
js/maze-ui.js       Tornado Maze overlay (stage picker, HUD, victory)
js/game.js          Tornado Maze 3D engine (three.js r160)
js/maze.js          pure maze logic (generation, BFS, scoring), unit-tested
js/i18n.js          EN / AR strings
js/storage.js       saved progress
js/audio.js         synthesized sound effects (no audio files)
tests/              node:test: maze + puzzle generation, headless run of every 2D game
```

## Develop
```bash
npm test      # unit tests (Node 18+), no dependencies
npm start     # serve locally on http://localhost:8080
```
ES modules need to be served over HTTP. Opening the file with `file://` won't work.
