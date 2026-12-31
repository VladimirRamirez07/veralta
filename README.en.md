<div align="center">

<img src="icon.png" alt="Veralta icon" width="128">

# Veralta

**An open world 3D exploration game made in Godot 4.**
A cartographer maps an island covered by a mist that erases the paths every night.

[![Validate project](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml/badge.svg)](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![GDScript](https://img.shields.io/badge/GDScript-typed-355570)](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/)
[![Status](https://img.shields.io/badge/status-in%20development-f9b838)](#roadmap)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[Español](README.md) | **English**

</div>

> The project is in active development. This README grows with every phase; by the end it will have a GIF gallery, full controls and downloads.

## The game

Lía Mora arrives on Veralta Island after a letter from her missing mentor. For a year now, a mist has covered the island every night, erasing every path that is not on a map. Her job: explore the island, draw the map and find out what causes the mist.

| | |
|---|---|
| **Genre** | Open world exploration and mystery adventure |
| **Core mechanic** | The map draws itself as you explore, and the mist only respects the paths already on it |
| **World** | A small, dense island with 6 zones: village, forest, waterfalls, coast, plains and peak |
| **Style** | Stylized low-poly, third-person camera |
| **Languages** | Spanish and English, switchable from Options |
| **Saving** | Automatic (when sleeping, lighting a lookout and changing zones) plus 3 manual slots |
| **Engine** | Godot 4.8 (Forward+, Jolt physics), typed GDScript |

## Roadmap

| Phase | Content | Status |
|---|---|---|
| 0 | Project base, CI and controls | Done |
| 1 | Third-person character and camera | Done |
| 2 | Island terrain and its 6 zones | Done |
| 3 | The self-drawing map and markers | Done |
| 4 | Day and night, mist, lantern and Shadows | Done |
| 5 | NPCs, dialogue and Kiko | Done |
| 6 | Quests, journal and inventory | Done |
| 7 | Swimming, climbing, glider, light puzzles and lookouts | Done |
| 8 | Full three-act story, interiors and cutscenes | Done |
| 9 | Menus, saving, options and languages | Done |
| 10 | Final art, music and sound | Pending |
| 11 | Polish, full README and Releases | Pending |

## Run it from source

```bash
git clone https://github.com/VladimirRamirez07/veralta.git
```

1. Open [Godot 4.8](https://godotengine.org/download).
2. Click **Import** and select `project.godot`.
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

## Quality

Every PR and every push to `main` runs [`validate.yml`](.github/workflows/validate.yml): it imports the project in headless Godot, runs it, fails on any error and runs every test in `tests/`.

```bash
godot --headless --path . --script res://tests/test_player.gd
```

## Structure

```
veralta/
├── scenes/            Scenes (.tscn)
├── scripts/           GDScript code
├── assets/            Models, textures, audio, fonts and UI
├── tests/             Automated tests
├── tools/             Development helper scripts
├── docs/media/        README images and GIFs
└── .github/workflows/ Continuous integration
```

## License

Code under the [MIT](LICENSE) license.

## Author

**Axel Vladimir Ramirez** · [GitHub](https://github.com/VladimirRamirez07) · [LinkedIn](https://www.linkedin.com/in/vladimir-ramírez-303a433ba)
