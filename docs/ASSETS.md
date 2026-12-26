# Asset and library licence inventory

Everything shipped in this repository is either original work made for Obada Gaming or third-party work whose licence
allows modification, redistribution and commercial use. **No ripped game assets, commercial soundtracks, real club or
league marks, or real-person likenesses are used.** `tests/engine.test.mjs` fails if a file in `assets/models`,
`assets/hdri`, `assets/textures` or `assets/sfx` is missing from this page.

## Real players and clubs

The brief mentioned Ronaldo, Messi, Mbappé and Haaland, *only where permissions allow it*. No licensed likeness is
available to this project: a photo or model licence does not cover a person's publicity rights, and those are sold through
players' agents and unions. Crown Football therefore uses eight fictional clubs with fictional squads. The sponsors on
the boards are fictional too.

## Fonts — SIL Open Font License 1.1

`assets/fonts/`: **Cairo**, **Cinzel** and **Orbitron** (variable, WOFF2), from the npm packages `@fontsource-variable/*@6.0.0`.
Each licence text is next to its font (`*-OFL.txt`).

## 3D models — CC0 1.0

Author **Quaternius** (https://quaternius.com), obtained through the npm package `@netforge/asset-library-files@0.2.0`
(its NOTICE records the CC0 status of every model). Attribution is not required; it is given anyway.

| File | Used for |
|---|---|
| `adventurer.glb` | Footballers, soldiers, player and male pedestrians (re-painted at run time) |
| `hooded_adventurer.glb` | Female pedestrians |
| `tank_heavy.glb` | Iron Falcon tank boss |

### Realistic head

| File | Source and licence |
|---|---|
| `head.bin` | Head surface of the MakeHuman base body (**CC0 1.0**, https://github.com/makehumancommunity/makehuman), taken from `anatomy-female.glb` in `open-anatomy-3d` (models **CC BY 4.0**, https://github.com/MervinR07/open-anatomy-3d). Changes: head and neck cut out, welded, simplified to two detail levels and packed. No BodyParts3D or HuBMAP geometry is included. |

Every face in the games is generated from it by `js/engine/face.js`. The identities are random, and none is modelled on a real person.

## HDRI lighting — CC0 1.0

By **Poly Haven** (https://polyhaven.com/hdris), taken from `@pmndrs/assets@1.7.0` (CC0-1.0), which resizes them to 512×256 EXR.

| File | Used for |
|---|---|
| `dawn.exr` | morning |
| `night.exr` | night |
| `park.exr` | day, overcast |
| `sky.exr` | snow |
| `sunset.exr` | sunset |

## Photo-scanned PBR textures — CC0 1.0

From **Poly Haven**, 1K versions converted to WebP: colour (`_d`), normal (`_n`) and roughness (`_r`). Loaded at Medium quality and above; Low uses the procedural versions.

| Files | Poly Haven asset | Authors |
|---|---|---|
| `asphalt_d.webp`, `asphalt_n.webp`, `asphalt_r.webp` | [clean_asphalt](https://polyhaven.com/a/clean_asphalt) | Dimitrios Savva |
| `grass_d.webp`, `grass_n.webp`, `grass_r.webp` | [leafy_grass](https://polyhaven.com/a/leafy_grass) | Charlotte Baglioni |
| `sand_d.webp`, `sand_n.webp`, `sand_r.webp` | [sand_01](https://polyhaven.com/a/sand_01) | Rob Tuytel |
| `rock_d.webp`, `rock_n.webp`, `rock_r.webp` | [rock_face_03](https://polyhaven.com/a/rock_face_03) | Dario Barresi, Rico Cilliers |
| `cliff_d.webp`, `cliff_n.webp`, `cliff_r.webp` | [cliff_side](https://polyhaven.com/a/cliff_side) | James Ray Cock, Jenelle van Heerden, Dario Barresi |
| `snow_d.webp`, `snow_n.webp`, `snow_r.webp` | [snow_02](https://polyhaven.com/a/snow_02) | Rob Tuytel |
| `brick_d.webp`, `brick_n.webp`, `brick_r.webp` | [white_sandstone_bricks_03](https://polyhaven.com/a/white_sandstone_bricks_03) | Rob Tuytel |
| `paving_d.webp`, `paving_n.webp`, `paving_r.webp` | [concrete_pavement](https://polyhaven.com/a/concrete_pavement) | Charlotte Baglioni |
| `plaster_d.webp`, `plaster_n.webp`, `plaster_r.webp` | [concrete_wall_003](https://polyhaven.com/a/concrete_wall_003) | Dimitrios Savva, Rico Cilliers |
| `concrete_d.webp`, `concrete_n.webp`, `concrete_r.webp` | [concrete_floor_02](https://polyhaven.com/a/concrete_floor_02) | Rob Tuytel |
| `wood_d.webp`, `wood_n.webp`, `wood_r.webp` | [weathered_planks](https://polyhaven.com/a/weathered_planks) | Dario Barresi, Dimitrios Savva |

## Sound effects — CC0 1.0

From the npm package `game-sound-effects@0.2.6`: its code is MIT, its sounds are CC0. The package groups files by origin
as listed below. It does not ship per-file author names for the OpenGameArt and Freesound clips; upstream says they are
listed in `more-sounds.json` at https://github.com/ChrisWu132/game-sfx.

| File | Origin |
|---|---|
| `applause-1.mp3` | OpenGameArt (CC0 authors) |
| `back_001.mp3` | Kenney – Interface Sounds |
| `car_crash-1.mp3` | OpenGameArt (CC0 authors) |
| `car_crash-2.mp3` | OpenGameArt (CC0 authors) |
| `car_horn-1.mp3` | OpenGameArt (CC0 authors) |
| `car_start-1.mp3` | OpenGameArt (CC0 authors) |
| `casing-1.mp3` | Freesound via FSD50K (CC0 clips) |
| `confirmation_001.mp3` | Kenney – Interface Sounds |
| `crowd-1.mp3` | OpenGameArt (CC0 authors) |
| `doorClose_1.mp3` | Kenney – RPG Audio |
| `doorOpen_1.mp3` | Kenney – RPG Audio |
| `explosionCrunch_000.mp3` | Kenney – Sci-fi Sounds |
| `explosionCrunch_002.mp3` | Kenney – Sci-fi Sounds |
| `explosionCrunch_004.mp3` | Kenney – Sci-fi Sounds |
| `footstep_concrete_000.mp3` | Kenney – Impact Sounds |
| `footstep_concrete_001.mp3` | Kenney – Impact Sounds |
| `footstep_concrete_002.mp3` | Kenney – Impact Sounds |
| `footstep_concrete_003.mp3` | Kenney – Impact Sounds |
| `footstep_grass_000.mp3` | Kenney – Impact Sounds |
| `footstep_grass_001.mp3` | Kenney – Impact Sounds |
| `footstep_grass_002.mp3` | Kenney – Impact Sounds |
| `footstep_snow_000.mp3` | Kenney – Impact Sounds |
| `footstep_snow_001.mp3` | Kenney – Impact Sounds |
| `footstep_snow_002.mp3` | Kenney – Impact Sounds |
| `forest-1.mp3` | OpenGameArt (CC0 authors) |
| `gunshot-1.mp3` | OpenGameArt (CC0 authors) |
| `gunshot-2.mp3` | OpenGameArt (CC0 authors) |
| `gunshot-3.mp3` | OpenGameArt (CC0 authors) |
| `gunshot-4.mp3` | OpenGameArt (CC0 authors) |
| `handleCoins.mp3` | Kenney – RPG Audio |
| `heartbeat-1.mp3` | OpenGameArt (CC0 authors) |
| `helicopter-1.mp3` | OpenGameArt (CC0 authors) |
| `impactGlass_heavy_000.mp3` | Kenney – Impact Sounds |
| `impactGlass_heavy_001.mp3` | Kenney – Impact Sounds |
| `impactMetal_heavy_000.mp3` | Kenney – Impact Sounds |
| `impactMetal_heavy_001.mp3` | Kenney – Impact Sounds |
| `impactMetal_heavy_002.mp3` | Kenney – Impact Sounds |
| `impactPlank_medium_000.mp3` | Kenney – Impact Sounds |
| `impactPlank_medium_001.mp3` | Kenney – Impact Sounds |
| `impactPunch_heavy_000.mp3` | Kenney – Impact Sounds |
| `impactPunch_heavy_001.mp3` | Kenney – Impact Sounds |
| `impactSoft_heavy_000.mp3` | Kenney – Impact Sounds |
| `impactSoft_heavy_001.mp3` | Kenney – Impact Sounds |
| `impactSoft_heavy_002.mp3` | Kenney – Impact Sounds |
| `lowFrequency_explosion_000.mp3` | Kenney – Sci-fi Sounds |
| `ocean_wave-1.mp3` | OpenGameArt (CC0 authors) |
| `rain-1.mp3` | OpenGameArt (CC0 authors) |
| `reload-1.mp3` | OpenGameArt (CC0 authors) |
| `reload-2.mp3` | OpenGameArt (CC0 authors) |
| `reload-3.mp3` | OpenGameArt (CC0 authors) |
| `select_001.mp3` | Kenney – Interface Sounds |
| `siren-1.mp3` | OpenGameArt (CC0 authors) |
| `thunder-1.mp3` | OpenGameArt (CC0 authors) |
| `tire_skid-4.mp3` | Freesound via FSD50K (CC0 clips) |
| `traffic-1.mp3` | Freesound via FSD50K (CC0 clips) |
| `whoosh-1.mp3` | OpenGameArt (CC0 authors) |
| `whoosh-4.mp3` | OpenGameArt (CC0 authors) |
| `wind-4.mp3` | OpenGameArt (CC0 authors) |

## Code libraries

| Library | Licence | Where |
|---|---|---|
| three.js r160 (core and the addons in use) | MIT, © 2010–2023 three.js authors | `js/vendor/three/` with `LICENSE` |
| fflate (inside three.js addons, used by the EXR loader) | MIT, © Arjun Barrett | `js/vendor/three/addons/libs/` |
| meshoptimizer decoder (inside three.js addons) | MIT, © Arseny Kapoulkine | `js/vendor/three/addons/libs/` |
| Cinzel, Orbitron, Cairo fonts | SIL OFL 1.1 | loaded from Google Fonts, not stored here |

## Original work in this repository

Cars and their paint shaders, weapons, helmets, stadiums, tracks, terrain, the city, the mission levels, road, grass,
brick, container and other procedural PBR textures (also the fallback for the scanned ones), building facades, foliage, crowds, sky and clouds, weather, particles, engine
sound synthesis, the generated music, kits, crests, icons, and all story text. `assets/covers/*.jpg` and
`docs/screenshots/*.jpg` are captures of the running games.
