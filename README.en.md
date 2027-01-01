<div align="center">

<img src="icon.png" alt="Veralta icon" width="128">

# Veralta

**An open world 3D exploration game made in Godot 4.**
A cartographer maps an island covered by a mist that erases the paths every night.

[![Validate project](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml/badge.svg)](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml)
[![Release](https://img.shields.io/github/v/release/VladimirRamirez07/veralta?label=version&color=2e9e6b)](https://github.com/VladimirRamirez07/veralta/releases/latest)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![GDScript](https://img.shields.io/badge/GDScript-typed-355570)](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/)
[![Tests](https://img.shields.io/badge/tests-16%20suites-2e9e6b)](#quality)
[![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20Linux-6b7280)](#download)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[Español](README.md) | **English**

<img src="docs/media/pueblo.gif" alt="The village of Puerto Niebla at dusk: the windows light up one by one" width="760">

</div>

## The game

Lía Mora arrives at Veralta Island after a letter from her missing mentor, the cartographer Elías. For a year now, a mist has covered the island every night and erased any path that is not on a map. Her job: walk the island, draw the map, light the three ancient lookouts and find out what causes the mist.

| | |
|---|---|
| **Genre** | Open world exploration and mystery adventure |
| **Core mechanic** | The map draws itself as you explore, and the mist only respects the paths already on it |
| **World** | A small, dense island with 6 zones: village, forest, waterfalls, coast, plains and peak |
| **Length** | A three-act story, with side quests and lost pages of Elías's notebook |
| **Style** | Stylized low-poly, third-person camera |
| **Languages** | Spanish and English, switchable from Options |
| **Saving** | Automatic (when sleeping, lighting a lookout and changing zones) plus 3 manual slots |
| **Engine** | Godot 4.8 (Forward+, Jolt physics), typed GDScript |

## Gallery

| | |
|:---:|:---:|
| <img src="docs/media/exploracion.gif" alt="Lía runs and jumps across the fields" width="380"><br>**Explore:** run, jump and climb across the island | <img src="docs/media/planeo.gif" alt="Lía glides with her glider" width="380"><br>**Glide** from high places |
| <img src="docs/media/mapa.gif" alt="The map draws itself while exploring" width="380"><br>**The map** draws itself as you explore | <img src="docs/media/noche.gif" alt="At night, with the lantern in the mist" width="380"><br>**The night:** the lantern lights the way through the mist |
| <img src="docs/media/conversacion.gif" alt="Talking to Marisol with cinematic shots" width="380"><br>**Conversations** with cinematic shots | <img src="docs/media/interior.gif" alt="The inn with the fireplace burning" width="380"><br>**Furnished interiors** with fire and candles |
| <img src="docs/media/mirador.gif" alt="A lookout lights up at dusk" width="380"><br>**Lookouts** light up when you solve their light puzzle | <img src="docs/media/muelle.jpg" alt="The dock and Captain Rosa's ferry" width="380"><br>**The dock** and Captain Rosa's ferry |

## Features

**Exploration**
- An island generated from noise and hand-shaped into 6 zones, each with its own relief, color and vegetation.
- Run, jump, swim (with currents that carry you back to shore), climb marked rocks and glide.
- New zones are revealed with a camera shot the first time you reach them.

**The self-drawing map**
- It reveals itself around Lía as she walks, and can be annotated with 4 kinds of markers.
- At night the mist covers everything that is not on the map, and Shadows inside it push you back.

**Day, night and life**
- A 20-minute day and night cycle with a custom sky (clouds, stars, moon phases).
- Villagers with schedules: they work, sit in the square, chat with each other, greet and look at Lía.
- Every house lights its windows at dusk and turns them off late at night, each at its own time; chimneys smoke when there is a fire inside.

**Story and quests**
- Three acts with cutscenes, dialogue choices, daily conversation topics and an ending.
- Quests with a journal, inventory, rewards and a hidden treasure.
- Three lookouts with mirror and light puzzles, and Kiko, a stone guardian who follows you.

**Art**
- Animated characters (Quaternius, CC0) with custom outfits and hair, plus extra climbing, gliding and landing clips.
- Houses, dock, lighthouse, windmills and furniture built in code, with a material shader (plaster, wood, stone, tiles, metal, cloth) and no painted textures.
- Water with shore waves and foam, waterfalls, grass and trees swaying in the wind.

**Audio**
- Original music written for the game: menu, day, night and interior themes, plus stingers for key moments.
- Sound effects synthesized from scratch: different footsteps on grass, sand, stone and wood, water, climbing, items, doors and UI.
- Ambience that follows place and time: wind up high, sea on the coast, birds by day, crickets at night.

**Menus and options**
- Main menu, pause, 3 save slots, language, master, music and effects volume, camera, graphics quality and fullscreen.

## Download

**Windows** and **Linux** builds are on [Releases](https://github.com/VladimirRamirez07/veralta/releases/latest). Unzip and run `Veralta.exe` (Windows) or `Veralta.x86_64` (Linux).

You can also run it from source:

```bash
git clone https://github.com/VladimirRamirez07/veralta.git
```

1. Open [Godot 4.8](https://godotengine.org/download).
2. **Import** and select `project.godot`.
3. Press **F5**.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | W A S D or arrow keys | Left stick |
| Camera | Mouse | Right stick |
| Jump (in water: climb out to the shore) | Space | A |
| Open or close the glider (in the air) | Space | A |
| Climb (with gloves) | Walk into a rock with ochre marks | Left stick |
| Sprint | Shift | Left stick click |
| Interact | E | X |
| Map | M or Tab | Back / Select |
| Lantern | F | Y |
| Journal | J | RB |
| Whistle (calls Kiko) | V | D-pad up |
| Pause | Esc | Start |
| On the map: place marker | Left click | A (with the stick cursor) |
| On the map: remove marker | Right click | X |
| On the map: marker type | 1 to 4 | Y |

Controls are defined in [`tools/setup_input.gd`](tools/setup_input.gd), which writes them into `project.godot`.

## How it is made

- **No giant scenes:** the island, houses, interiors and landmarks are built in code when the game loads. [`MeshKit`](scripts/world/mesh_kit.gd) merges each building into a single vertex-colored mesh, and [`props.gdshader`](shaders/props.gdshader) adds the detail of each material.
- **Characters:** Quaternius models are retargeted to Godot's humanoid skeleton; an animation tree blends walk, jog and sprint by real speed, and a skeleton modifier leans the body and turns the head toward what Lía is looking at.
- **Villagers:** baked navigation for the village, hourly schedules, poses (sitting, working) and an orchestrator that starts chats between them.
- **Data separate from code:** dialogue, quests, items and pages live in JSON (`data/`); Spanish is the key and English lives in `translations/en.json`.
- **Generated audio:** [`tools/audio`](tools/audio) composes the music note by note and synthesizes every effect and ambience; the [`Sound`](scripts/autoload/sound.gd) autoload handles buses, crossfades and stingers.

## Quality

- Every PR and every push to `main` runs [`validate.yml`](.github/workflows/validate.yml): it imports the project headless, runs it, fails on any error and runs the 16 suites in `tests/` (player, island, map, night, villagers, quests, exploration, story, menus, saving, graphics, characters, cutscenes, village, audio and project structure).
- The tests also run at 30 and 20 fps so nothing depends on the machine's speed.
- [`tools/check_warnings.py`](tools/check_warnings.py) lists every GDScript warning in the project using Godot's language server (currently: none).
- When a Release is published, [`release-builds.yml`](.github/workflows/release-builds.yml) exports Windows and Linux builds and attaches them.

```bash
godot --headless --path . --script res://tests/test_player.gd
```

## Structure

```
veralta/
├── scenes/            Scenes (.tscn)
├── scripts/           GDScript code (autoloads, player, world, villagers, story, UI)
├── shaders/           Sky, water, terrain, vegetation, materials, windows and characters
├── data/              Dialogue, quests, items and pages (JSON)
├── translations/      English translation
├── assets/            Characters, audio and UI
├── tests/             Automated tests
├── tools/             Audio generation, controls, templates and warnings
├── docs/media/        README GIFs
└── .github/workflows/ Continuous integration and downloads
```

## Roadmap

| Phase | Content | Status |
|---|---|---|
| 0 | Project base, CI and controls | Done |
| 1 | Third-person character and camera | Done |
| 2 | Island terrain and its 6 zones | Done |
| 3 | The self-drawing map and markers | Done |
| 4 | Day and night, mist, lantern and Shadows | Done |
| 5 | Villagers, dialogue and Kiko | Done |
| 6 | Quests, journal and inventory | Done |
| 7 | Swimming, climbing, glider, light puzzles and lookouts | Done |
| 8 | Full three-act story, interiors and cutscenes | Done |
| 9 | Menus, saving, options and languages | Done |
| 10A | Sky, water, waterfalls, grass, trees and light | Done |
| 10B | Animated characters, living villagers and cutscenes | Done |
| 10C | Houses, interiors and details | Done |
| 10D | Music, sound effects and ambience | Done |
| 11 | Polish, full README and Releases | Done |

## Credits

- **Design, code, procedural art, music and sound:** Axel Vladimir Ramirez.
- **Characters and animations:** [Quaternius](https://quaternius.com), CC0 license ([details](assets/characters/CREDITS.md)).
- **SoundFont used to play the music:** TimGM6mb by Tim Brechbill (GPL 2), used only to render the audio files ([details](assets/audio/CREDITS.md)).
- **Engine:** [Godot Engine](https://godotengine.org).

## License

Code under the [MIT](LICENSE) license. Quaternius characters are CC0.

## Author

**Axel Vladimir Ramirez** · [GitHub](https://github.com/VladimirRamirez07) · [LinkedIn](https://www.linkedin.com/in/vladimir-ramírez-303a433ba)
