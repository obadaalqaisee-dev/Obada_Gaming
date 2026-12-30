# Architecture

No build step and no runtime npm dependencies: browsers load the ES modules directly, and `server/server.js` uses only Node built-ins.

## Three kinds of games

| `type` in `js/catalog.js` | Shell | Games |
|---|---|---|
| `maze` | `js/maze-ui.js` | Tornado Maze |
| `arcade` | `js/arcade.js` | the 13 smaller 2D / 3D games |
| `studio` | `js/engine/studio.js` | Apex Dominion, Crown Football, Iron Falcon, Crown City |

`js/app.js` downloads the studio engine only when one of its games is launched. Scores, favourites, XP, achievements and
the hall of fame are shared by all three.

## Portal (`js/portal/`)

`js/app.js` only wires the sections together. Each module owns its DOM elements and exports `init…()` (listeners, called once)
and `render…()` (called again when the language changes).

| Module | Responsibility |
|---|---|
| `launcher.js` | Opens and closes games. One *session* at a time; every async step checks that its session is still current. Owns the browser history |
| `library.js` | Categories, search, favourites, cards, "continue playing", footer links |
| `featured.js`, `hall.js`, `profile.js` | Carousel; leaderboards; stats, level, achievements and ticker |
| `state.js`, `labels.js` | Shared UI state; text used by several sections |

Rules that keep the page fast: the page must be idle when nobody touches it. No `filter`, `backdrop-filter` or infinite
`background-position` / `box-shadow` animation on page content, no ambient motion on touch devices, one shared observer
for all covers (`js/thumbs.js`). A new static import of the portal also needs a `modulepreload` line in `index.html`
(`tests/portal.test.mjs` checks this). `js/storage.js` validates saved data on load: add new fields to `sanitizeState`.

## Engine (`js/engine/`)

| Module | Responsibility |
|---|---|
| `studio.js` | Lifecycle (cinematic → loading → menu → play → pause → results), frame loop, settings, scoring, disposal |
| `intro.js` | "OBADA AL QAISEE PRESENTS" opening and the game's logo reveal |
| `renderer.js` | WebGL 2 renderer, HDR post chain (GTAO → bloom → ACES → grading / motion blur), shadow rig, adaptive resolution |
| `quality.js` | Low / Medium / High / Ultra presets, GPU detection, adaptive-resolution controller, settings sanitising (pure) |
| `input.js` | Named actions over keyboard, pointer-locked mouse, gamepad (with rumble) and touch |
| `audio.js` | Master / music / effects buses, lazy samples, positional sound, engine synth, generated music |
| `assets.js` | Cached GLB (meshopt) and HDRI (PMREM) loading with progress |
| `human.js` | One-draw-call characters, per-pixel kits and camouflage, locomotion blending, upper-body layers, two-bone IK |
| `face.js` | Realistic heads: identities morphed from one anatomical head, painted skin / eyes / brows / stubble, hair, beards, headscarves |
| `vehicles.js` | Lofted car bodies (7 types), clearcoat paint, lights, dents, dirt; full and traffic detail levels |
| `sky.js` | Sky, clouds, stars, time-of-day presets, continuous day/night, rain and snow |
| `fx.js` | Pooled GPU particles, explosions, tracers, decals, skid marks |
| `textures.js`, `props.js` | Poly Haven scanned surfaces with procedural fallbacks, facades; instanced trees, crowds, buildings, lamps, rocks |
| `ui.js`, `math.js` | Menus and HUD toolkit with focus navigation and `T(en, ar)` strings; math and collision helpers |

## Simulation and presentation are separate

Each game in `js/games3d/<id>/` keeps its rules in modules that import neither three.js nor the DOM, so Node can run
whole races, matches, missions and city days in tests. `index.js` reads that state every frame and turns the
simulation's `events` into sound, particles, camera and HUD.

| Game | Simulation | Presentation |
|---|---|---|
| Apex Dominion | `track.js`, `physics.js`, `race.js` | `world.js`, `index.js` |
| Crown Football | `sim.js`, `teams.js` | `stadium.js`, `index.js` |
| Iron Falcon | `sim.js`, `levels.js` | `world.js`, `arsenal.js`, `index.js` |
| Crown City | `sim.js`, `map.js`, `missions.js` | `world.js`, `index.js` |

## Adding a studio game

1. Add an entry with `type: 'studio'`, `theme` and `verify` to `js/catalog.js`, plus its strings in both languages in `js/i18n.js`.
2. Create `js/games3d/<id>/index.js` with `export default async (ctx) => ({ mainMenu, restart, quit, update, idle, controls, dispose })`.
   `ctx` provides `renderer`, `scene`, `assets`, `audio`, `input`, `ui`, `fx`, `save`, `shell` and `T`.
3. Call `shell.play({...})` to begin and `shell.finish({...})` to end a run. The cinematic, pause, settings, saving and scoring come with the shell.
4. Add `assets/covers/<id>.webp` (960×540), list new files in `docs/ASSETS.md`, and test the simulation in `tests/`.

## Performance

- **Presets** set pixel ratio, shadow size, texture size, MSAA, post effects, vegetation, crowd and particle density. Auto mode reads the GPU name, cores and memory.
- **Adaptive resolution** aims for 55+ fps by scaling the render size between 50 % and 100 %. If the game is still slow at 50 % and
  quality is on Auto, the renderer moves to the next lighter preset and remembers it (`autoCap`).
- **No mid-game freezes**: `Renderer.warm()` compiles all shaders behind the loading veil before the menu and before each run. A game
  must therefore add its objects to the scene (hidden if needed) before calling `shell.play()`.
- **People**: vertices are shared, and beyond about 7 m each person uses a light head (`updateHumanDetail` in `human.js`).
- **Openings**: the full studio credit plays once per visit; later games show a short title. Hovering or touching a play button starts
  the download (`prefetch` in `launcher.js`).
- **Draw calls**: instancing, merged static geometry, spatial chunks for culling, one mesh per character, simplified traffic cars.
- **Memory**: nothing 3D loads until a game starts, and closing one frees its geometry, textures, audio and GL context.
- **Fallbacks**: Low skips post-processing and shadows; missing HDRIs, scanned textures or sounds are replaced or skipped; without WebGL 2 the player sees a clear message.

## Leaderboard protection

`POST /api/plays` returns a signed run token for games with a `verify` rule. `POST /api/scores` then requires it and rejects
scores with a wrong, reused or expired token, one from another game or player, a run that was too short, or more points
than `perMinute` or `max` allow. The game runs in the player's browser, so this stops casual forgery and replay but
**cannot stop someone who modifies the client and waits a realistic time**. That would need server-side simulation.
Tokens are kept in memory, so a server restart invalidates runs in progress.

## Test hook

`window.__obada.studio.manual = true` stops the live loop; `__obada.studio.step(1 / 60)` then advances exactly one frame.
