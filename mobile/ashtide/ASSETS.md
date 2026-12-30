# WRATH: ZOMBIE CAPITAL asset and licence inventory

Everything here is original work or carries a licence that allows modification, redistribution and commercial use.
No assets, logos, names or likenesses come from another game or a real person.

## Photo-scanned props and surfaces — CC0 1.0, Poly Haven

Decimated, merged and re-textured to 512/1024 px by `tools/build_props.py`.

| File | Source | Authors |
|---|---|---|
| `service_pistol.glb` | [service_pistol](https://polyhaven.com/a/service_pistol) | Mateusz Sadek |
| `ammo_box.glb` | [ammo_box](https://polyhaven.com/a/ammo_box) | DanKit |
| `medical_box.glb` | [medical_box](https://polyhaven.com/a/medical_box) | Ulan Cabanilla |
| `covered_car.glb` | [covered_car](https://polyhaven.com/a/covered_car) | MP |
| `road_barrier.glb` | [concrete_road_barrier](https://polyhaven.com/a/concrete_road_barrier) | Amal Kumar |
| `street_lamp.glb` | [street_lamp_01](https://polyhaven.com/a/street_lamp_01) | Josh Dean |
| `explosive_barrel.glb` | [Barrel_01](https://polyhaven.com/a/Barrel_01) | Jorge Camacho |
| `barrel_blue.glb` | [barrel_03](https://polyhaven.com/a/barrel_03) | Serhii Khromov |
| `crate_a.glb` | [wooden_crate_01](https://polyhaven.com/a/wooden_crate_01) | James Ray Cock |
| `crate_b.glb` | [wooden_crate_02](https://polyhaven.com/a/wooden_crate_02) | James Ray Cock, Jurita Burger |
| `military_crate.glb` | [old_military_crate](https://polyhaven.com/a/old_military_crate) | Jack Mavar |
| `fence.glb` | [modular_chainlink_fence](https://polyhaven.com/a/modular_chainlink_fence) | James Ray Cock, Amal Kumar |
| `warehouse.glb` | [modular_factory_facade](https://polyhaven.com/a/modular_factory_facade) | James Ray Cock |
| `apartments.glb` | [modular_urban_apartments_facade](https://polyhaven.com/a/modular_urban_apartments_facade) | James Ray Cock |
| `trashbag.glb` | [trashbag](https://polyhaven.com/a/trashbag) | Benny Weimer |
| `generator.glb` | [portable_generator](https://polyhaven.com/a/portable_generator) | James Ray Cock |
| `flood_light.glb` | [flood_lights](https://polyhaven.com/a/flood_lights) | James Ray Cock |
| `manhole.glb` | [water_manhole_cover](https://polyhaven.com/a/water_manhole_cover) | Raunox |
| `trash_can.glb` | [metal_trash_can](https://polyhaven.com/a/metal_trash_can) | GurJas Studios |
| `tyre.glb` | [old_tyre](https://polyhaven.com/a/old_tyre) | MP |
| `utility_box.glb` | [utility_box_01](https://polyhaven.com/a/utility_box_01) | James Ray Cock |
| `sea_marker.glb` | [lateral_sea_marker](https://polyhaven.com/a/lateral_sea_marker) | James Ray Cock, Kuutti Siitonen |
| `buoy.glb` | [ocean_buoy](https://polyhaven.com/a/ocean_buoy) | Mateusz Sadek |
| `cement_bag.glb` | [cement_bag](https://polyhaven.com/a/cement_bag) | PierreB3D |
| `container.glb (texture)` | [container_side](https://polyhaven.com/a/container_side) | Dimitrios Savva |
| `textures/asphalt_*` | [asphalt_02](https://polyhaven.com/a/asphalt_02) | Rob Tuytel |
| `textures/concrete_*` | [concrete_floor_worn_001](https://polyhaven.com/a/concrete_floor_worn_001) | Dimitrios Savva, Rico Cilliers |
| `textures/wall_*` | [concrete_wall_008](https://polyhaven.com/a/concrete_wall_008) | Dario Barresi, Charlotte Baglioni |

## People — MIT, Microsoft Rocketbox

`layth`, `faris`, `ziad`, `keeper_a`, `keeper_b`, `trader_a`, `trader_b`, `ashen_drifter`, `ashen_docker`, `ashen_clerk`, `ashen_stray`, `ashen_caller` are built by `tools/build_people.py` from https://github.com/microsoft/Microsoft-Rocketbox (MIT, Copyright (c) 2020 Microsoft; the notice is in `data/credits.txt`). Avatars used: Male_Adult_04, 06, 07, 08, Female_Adult_06, Business_Male_02, Business_Female_01, 02, Construction_Male_02, 06, 08, Delivery_Male_01, Medical_Male_02. Every character is a fully dressed adult.

Original work on top: all animation, facial motion, clothing dye and dirt, the Ashen look, and for the two heroes the reshaped faces, painted brows and stubble, hair and beard, pack, webbing, pouches and scarf (`tools/gear.py`).

The heroes' look follows concept art supplied by the project owner, who states it was generated with an AI image tool and shows no real person. No pixels of it are used on the models.

## Cover art — supplied by the owner

`assets/textures/cover.jpg`: AI-generated image supplied by the project owner, upscaled from 580x332. Check the image tool's terms before a store release.

## Characters — CC0 1.0, MakeHuman

`assets/characters/*.glb` are assembled by `tools/build_characters.py`.

- Base body, body shapes, facial shapes, skeleton and skin weights: MakeHuman / MPFB2 data (CC0 1.0), read from the PyPI package `anny` 0.6.2, folder `data/mpfb2`. Only that CC0 folder is used.
- Clothes, shoes, hair, eyes, teeth and skin textures: MakeHuman system assets (CC0 1.0, © Data Collection AB, Joel Palmius, Jonas Hauquier), read from the npm package `ara3d-data` 1.4.0. Its motion-capture data is **not** used.
- Still in use from this source: `ashen_spitter` and `ashen_hulk`.
- The Ashen look, the atlases and **all 36 animation clips** (`tools/clips.py`) are original.

## Sound — CC0 1.0

Foley, creature voices and ambience from the npm package `game-sound-effects` 0.2.6 (sounds CC0: Kenney, OpenGameArt, Freesound via FSD50K). The mapping from source file to game sound is the `COPY` table in `tools/build_audio.py`.

## Voices — synthetic, Kokoro-82M (Apache License 2.0)

All `voice_*` files are generated by `tools/build_voice.py` with https://huggingface.co/hexgrad/Kokoro-82M (Apache 2.0). They are stock synthetic voices and imitate no real person.

## Fonts — SIL Open Font License 1.1

Cairo and Orbitron; licence texts are next to the fonts.

## Original work

- Models: Kestrel rifle, Gantry shotgun, tug NOUR-7, lighthouse, gantry crane, container frame (`tools/build_props.py`).
- Sky, noise, effect sprites and icon (`tools/build_textures.py`).
- Music, gunshots, ship horn and interface sounds (`tools/build_audio.py`).
- Opening, room and spitter sounds, all synthesised (`tools/build_audio.py synth`): `name_swell`, `dread_loop`, `creak`, `drag_step`, `near_breath`, `lights_out`, `scare`, `tick`, `go`, `zone_won`, `zone_lost`, `spit_charge`, `spit_throw`, `spit_burn`; and the war sounds (`tools/build_audio.py dread`): `siren`, `horde`, `wail_1-3`, `whisper_1-3`, `drum_hit`.
- All shaders, code, story and text.

## Engine

Godot Engine 4.7.2, MIT licence, https://godotengine.org/license. The licence notice is shown in the game under Settings > Credits (`data/credits.txt` plus the engine's own text).
