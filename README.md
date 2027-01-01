# Obada Gaming 👑

A royal-themed games portal: **19 original browser games**, led by four large 3D games (racing, football, an FPS campaign and an open world), with an animated bilingual (Arabic / English) interface, global leaderboards and a zero-dependency Node.js backend with a database.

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
| POST | `/api/scores` | `{ game, score, playerId, name, run? }` returns `{ rank, best }`; studio games require `run` |
| POST | `/api/plays` | `{ game, playerId }`; returns a signed `run` token for studio games |
| POST | `/api/players` | `{ playerId, name }` renames a player everywhere |

- **Protections:** game ids and scores are validated, names are sanitised, POSTs are rate-limited per IP, request bodies are size-limited, security headers are sent, and only `index.html`, `css/`, `js/` and `assets/` are served (server code and the database are never exposed). Responses are gzip-compressed with ETag caching.

## The four studio games

| | |
|---|---|
| ![Apex Dominion](docs/screenshots/apex.jpg) | ![Crown Football](docs/screenshots/football.jpg) |
| **Apex Dominion** – circuit, street, sprint, drift and time-trial racing on 4 tracks, 6 cars, 10-event championship | **Crown Football** – 11 v 11 with offside, fouls, set pieces, cup, league career, shootouts and replays |
| ![Iron Falcon](docs/screenshots/falcon.jpg) | ![Crown City](docs/screenshots/city.jpg) |
| **Iron Falcon** – 4-mission FPS campaign, 5 weapons, soldiers that take cover and flank, a tank boss | **Crown City** – open world with 5 districts, traffic, police, day/night, 6 story missions and side jobs |

They need a browser with **WebGL 2**. Graphics quality is chosen automatically and can be changed in each game's Settings (Low to Ultra, resolution, shadows, post effects, FPS counter). Keyboard + mouse, gamepad and touch are supported.

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): engine, game structure, how to add a game
- [docs/ASSETS.md](docs/ASSETS.md): source and licence of every third-party file

## All games (19)

| Game | Type | Idea |
|---|---|---|
| 🧟 **WRATH: Zombie Capital** | 3D survival | Hold the city against waves of zombies with your crew, defend the generator, story mode (Godot 4, runs in the browser) |
| 🏁 **Apex Dominion** | 3D racing | Championship racing with tyre-slip physics, weather and night races |
| ⚽ **Crown Football** | 3D sports | Full 11-a-side football with cup, career and shootouts |
| 🦅 **Iron Falcon** | 3D FPS | Four-mission campaign with tactical AI |
| 🌆 **Crown City** | 3D open world | Drive, explore and take on missions in a living city |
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

Every arcade game has an **Easy / Normal / Hard** selector on its briefing screen (speed, enemies, time and lives change; scores ×0.75 / ×1 / ×1.5), and every launch opens with the cinematic **OBADA AL QAISEE PRESENTS** intro followed by the game's title card (tagline, features, how to play). Every game works with the keyboard, mouse, gamepad and touch (joystick, D-pad, action button, swipe or tap, depending on the game). Scores go into the **Hall of Fame**, global (server mode) or on this device (top 10 per game). Direct links such as `index.html#play=tunnel` open a game straight away.

## Features
- English / Arabic UI with full RTL layout (auto-detected, switchable).
- Responsive layout. Touch controls appear on any touch device, phone or tablet.
- Phone back button exits the game. The game auto-pauses when the tab is hidden.
- three.js ships with the site (no CDN) and is loaded only when you press Play, so the portal itself loads instantly and 3D games work offline.

## Project structure
```
index.html          markup + SEO / Open Graph meta
css/style.css       portal + arcade styles (studio.css: large 3D games, fonts.css: self-hosted fonts)
js/app.js           portal entry point: header, language, wiring
js/portal/          portal sections: featured, library, hall, profile, launcher (opens / closes games)
js/dom.js           small DOM helpers shared by the portal and the game shells
js/catalog.js       the game library (add a game here)
js/engine/          shared engine for the four studio games (see docs/ARCHITECTURE.md)
js/games3d/<id>/    apex, football, falcon, city: simulation + presentation
js/vendor/three/    three.js r160 and the addons in use
assets/             models, HDRI lighting, sounds, covers (licences in docs/ASSETS.md)
js/arcade.js        shared shell for arcade games: loop, HUD, panels, input, scores
js/games/*.js       one file per arcade game (glider/tunnel use three.js)
js/thumbs.js        procedural cover art, animated under the mouse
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
tests/              node:test: portal foundations, maze + puzzle generation, headless run of every 2D game
```

## Interface
Player **levels and XP** (Squire → Emperor) and **20 achievements** with unlock toasts. A fullscreen button sits in every game.

Animated intro, ember particle background that reacts to the mouse, a shimmering title, floating icons, a featured carousel, scroll-reveal sections, count-up stats, 3D card tilt with a light spot, button ripples, a live score ticker and an online indicator. Everything is available in Arabic (RTL) and English. All motion turns off when the device asks for reduced motion.

## Develop
```bash
npm test      # maze/puzzles, headless races, matches, missions and city days, engine, database + HTTP API
npm start     # server + open browser
```

## Mobile game: ASHTIDE · مدّ الرماد

A separate, original Android game made with Godot 4 lives in [`mobile/ashtide`](mobile/ashtide/README.md): a third-person survival shooter prototype. Its browser version is on the website in `assets/wrath/`: `index.html` and `page.js` are the start page, the other files are built by `mobile/ashtide/tools/build_web.sh` (run it again after changing the game). Rooms shared over Wi-Fi are only in the app version.
