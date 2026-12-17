# Obada Gaming 👑

A royal-themed games portal: **14 original browser games** (6 in 3D, including a first-person shooter and a circuit racer), an animated bilingual (Arabic / English) interface, global leaderboards and a zero-dependency Node.js backend with a database.

## ▶ Run it / التشغيل

1. Install **Node.js 18 or newer** from https://nodejs.org (the LTS version). Node 22.5+ is recommended so the SQLite database is used.
   ثبّت **Node.js** (نسخة LTS) من الموقع أعلاه.
2. **Windows:** double-click **`start.bat`**. The server starts and your browser opens on `http://localhost:8080`.
   **ويندوز:** انقر مرتين على **`start.bat`** — يعمل الخادم ويفتح المتصفح تلقائياً.
3. **macOS / Linux:** run `./start.sh` (or `npm start`).

To play from your phone, connect it to the same Wi-Fi and open the **Phone / Wi-Fi** address the server prints, e.g. `http://192.168.1.20:8080`.
للعب من الجوال: اتصل بنفس شبكة الواي فاي وافتح عنوان **Phone / Wi-Fi** الذي يظهر في نافذة الخادم.

| File | What it does |
|---|---|
| `start.bat` | Starts the server and opens the browser |
| `start-server-only.bat` | Starts the server without opening a browser |
| `reset-database.bat` | Deletes all global scores and players (asks for confirmation) |
| `start.sh` | Same as `start.bat` for macOS / Linux |

Change the port with `set PORT=9000` before `start.bat`, or `PORT=9000 ./start.sh`. If the port is busy the server tries the next ones automatically.

The site still works as a plain static site (e.g. GitHub Pages). Without the backend it runs in offline mode: scores stay on the device and the global features are hidden.

## Backend & database

`server/server.js` serves the site and a small JSON API. It needs no `npm install`.

- **Database:** Node's built-in **SQLite** (`data/obada-gaming.sqlite`). On Node versions without it, it falls back to a JSON file (`data/obada-gaming.json`) automatically.
- **Tables:** `players` (anonymous id, name), `scores` (game, player, score, time), `plays` (counter per game).
- **API**

| Method | Path | |
|---|---|---|
| GET | `/api/health` | status and database engine |
| GET | `/api/stats` | players, plays, scores, best score per game |
| GET | `/api/scores?game=<id>&limit=10` | global top players (best score per player) |
| GET | `/api/scores/recent` | latest scores (live ticker) |
| POST | `/api/scores` | `{ game, score, playerId, name }` returns `{ rank, best }` |
| POST | `/api/plays` | `{ game, playerId }` |
| POST | `/api/players` | `{ playerId, name }` renames a player everywhere |

- **Protections:** game ids and scores are validated, names are sanitised, POSTs are rate-limited per IP, request bodies are size-limited, security headers are sent, and only `index.html`, `css/`, `js/` and `assets/` are served (server code and the database are never exposed). Responses are gzip-compressed with ETag caching.

## Games (14)

| Game | Type | Idea |
|---|---|---|
| 🔫 **Strike Force** | 3D FPS | First-person shooter: rifle + shotgun with recoil and reload, 3 robot classes that flank and shoot back, headshots, explosive barrels, waves, radar |
| 🏎️ **Royal Racer** | 3D racing | 3-lap circuit race vs 5 AI drivers: gears, grip and drifting, nitro, guardrails, speedometer, minimap, lap records, engine sound |
| 🌪️ **Tornado Maze** | 3D | 50 seeded maze stages, roaming tornadoes, par times & ★★★ |
| 🪂 **Sky Glider** | 3D | Fly over a sunset archipelago, thread golden rings to refill energy |
| 🌀 **Hyper Tunnel** | 3D | Race down a neon tube, rotate around the walls through the gaps |
| 🌍 **Planet Guard** | 3D | Tap meteors to laser them before they hit your planet; giants split, comets heal |
| ⚔️ **Shadow Fighter** | 2D action | Top-down arena survival: sword combos, waves and bosses |
| 💠 **Royal Jewels** | 2D puzzle | Match-3 with Crown gems that blast rows and columns, cascades and time bonuses |
| 🪐 **Orbit Hop** | 2D arcade | Orbit a planet, launch at the right moment, get caught by the next |
| 💎 **Prism Path** | 2D puzzle | Rotate mirrors to bend a light beam into the crystal (generated, always solvable) |
| 👑 **Crown Runner** | 2D action | One-button rooftop runner with double jump |
| 🧱 **Crown Breaker** | 2D arcade | Brick breaker with level patterns and power-ups |
| 🐍 **Royal Snake** | 2D classic | Snake with golden apples and swipe controls |
| 🃏 **Royal Memory** | 2D puzzle | Card pairs against an hourglass, boards grow each level |

Every arcade game has an **Easy / Normal / Hard** selector on its briefing screen (speed, enemies, time and lives change; scores ×0.75 / ×1 / ×1.5), and every launch opens with the cinematic **TORNADO GAMING · OBADA** intro followed by the game's title card (tagline, features, how to play). Every game works with the keyboard, mouse, gamepad and touch (joystick, D-pad, action button, swipe or tap, depending on the game). Scores go into the **Hall of Fame**, global (server mode) or on this device (top 10 per game). Direct links such as `index.html#play=tunnel` open a game straight away.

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
js/api.js           client for the backend (falls back to offline mode)
js/fx.js            motion layer: intro, embers, reveals, tilt, count-up, ripples
server/server.js    static files + JSON API, LAN addresses, auto-open browser
server/db.js        SQLite (node:sqlite) or JSON-file storage
js/maze-ui.js       Tornado Maze overlay (stage picker, HUD, victory)
js/game.js          Tornado Maze 3D engine (three.js r160)
js/maze.js          pure maze logic (generation, BFS, scoring), unit-tested
js/i18n.js          EN / AR strings
js/storage.js       saved progress
js/audio.js         synthesized sound effects (no audio files)
tests/              node:test: maze + puzzle generation, headless run of every 2D game
```

## Interface
Player **levels and XP** (Squire → Emperor) and **16 achievements** with unlock toasts. A fullscreen button sits in every game.

Animated intro, ember particle background that reacts to the mouse, a shimmering title, floating icons, a featured carousel, scroll-reveal sections, count-up stats, 3D card tilt with a light spot, button ripples, a live score ticker and an online indicator. Everything is available in Arabic (RTL) and English. All motion turns off when the device asks for reduced motion.

## Develop
```bash
npm test      # 24 tests: maze/puzzle generation, headless game runs, database + HTTP API
npm start     # server + open browser
```
