# Grenzmark

**English** · [Deutsch](README.de.md)

**Current test release: v0.0.1 Alpha** — [Windows download and release notes](https://github.com/JobbeDeluxe/grenzmark/releases/tag/v0.0.1).
Extract the entire ZIP and run `Grenzmark.exe`. You do not need the Godot editor
to play. Changes: [CHANGELOG.md](CHANGELOG.md) (German).

Grenzmark is a Godot 4 settlement strategy game inspired by **The Settlers II**
(*Die Siedler II*), **Return to the Roots**, and **Widelands**. It aims to recreate
the classic gameplay with an original implementation and replaceable assets:
goods networks, flags, roads, carriers, construction, production chains,
territory, soldiers, AI, and eventually a deterministic multiplayer foundation.

**Asset and code policy:** We do not use original game files, graphics, data, or
copied code from these games. Gameplay concepts are inspiration; protected
content must not be copied.

## A 100% AI-written project

Grenzmark is an intentional experiment: **all code, and ideally all assets, is
created by AI agents.** Humans test the game, provide feedback, and guide its
direction rather than authoring the code. Development is sometimes streamed:

- Twitch: [twitch.tv/jobbedeluxe](https://www.twitch.tv/jobbedeluxe)
- Main repository: [github.com/JobbeDeluxe/grenzmark](https://github.com/JobbeDeluxe/grenzmark)
- Agent instructions: [AGENTS.md](AGENTS.md) (German, with an English summary)

Pull requests must identify the AI model or agent that created the change.

## Screenshots and previews

The first images show the prototype in play. The others are asset and design
previews. The game loads PNGs from its asset folders and uses placeholders when
an asset is missing.

<p align="center">
  <img src="docs/screenshots/ingame-preview-2026-06-15.png" alt="In-game headquarters and coast" width="48%">
  <img src="docs/screenshots/ingame-economy-2026-06-16.png" alt="In-game economy, roads, and mining" width="48%">
</p>
<p align="center">
  <img src="assets/designs/terrain_preview_v1.png" alt="Terrain preview" width="48%">
  <img src="assets/designs/buildings_preview_v2.png" alt="Building preview" width="48%">
</p>
<p align="center">
  <img src="assets/designs/field_growth_contact_v3.png" alt="Field growth stages" width="48%">
  <img src="assets/designs/tool_icons_contact_v3.png" alt="Tool icons" width="48%">
</p>

## Current state

Grenzmark is a playable prototype with a simulation core separated from rendering
and user interface code.

- **Engine:** Godot 4.6.3, GDScript.
- **Architecture:** `core/` contains the scene-tree-independent, deterministic
  simulation; `game/` contains rendering, input, and UI.
- **Simulation:** fixed 30 Hz ticks; core tests run headlessly.
- **Map:** staggered triangular/hexagonal grid with six neighbors, heights,
  terrain triangles, trees, stones, ore deposits, and finite fishing grounds.
- **Construction:** building sites, flags, roads, building overlays, demolition,
  material deliveries, and two-stage construction.
- **Economy:** headquarters, additional warehouses, inventories, carriers,
  routing, production chains, tools, workers, and population management.
- **Production:** timber, planks, stone, food, tools, and farming with field
  stages from sowing to harvest or decay.
- **Military:** territory, military buildings, soldiers, attacks, conquest,
  catapults, basic enemy AI, and an AI plugin interface.
- **UI:** main menu, bottom toolbar, construction menu, inventories, building
  windows, minimap, fog of war, settings, and a design editor.
- **Assets:** replaceable PNGs; `assets/design.json`, `assets/tuning.json`, and
  `assets/ui.json` configure sizes, positions, gameplay values, and UI appearance.

See [ROADMAP.md](ROADMAP.md) for the plan and [KNOWN_BUGS.txt](KNOWN_BUGS.txt) for
known problems. These documents are currently in German.

**Language:** The game currently uses German. The next Alpha release, **v0.0.2**,
is planned to include German and English with a switchable, saved language
preference ([issue #76](https://github.com/JobbeDeluxe/grenzmark/issues/76)).
This README is already available in both languages.

## Work ahead

- Further UI and usability improvements in roadmap stage 8.
- Complete and improved walking animations for carriers, workers, builders,
  and every soldier rank.
- More missions, map generation options, and objectives.
- Sound, music, additional languages, and multiplayer preparation.
- More tests for economy, military, and AI edge cases.

## Run from source

Godot binaries are not committed to this repository. Download **Godot 4.6.3
stable** from the [official archive](https://godotengine.org/download/archive/4.6.3-stable/)
and open this folder as a project.

Suggested local filenames on Windows:

```text
Godot_v4.6.3-stable_win64.exe
Godot_v4.6.3-stable_win64_console.exe
```

In the Godot editor, open the project and press `F5` to run it.

From PowerShell, with the executable in the project folder:

```powershell
.\Godot_v4.6.3-stable_win64.exe --path .
```

## Tests

Run the headless core tests:

```powershell
.\Godot_v4.6.3-stable_win64_console.exe --headless --path . --script res://tests/test_core.gd
```

Current expected result (the test output is German):

```text
== Ergebnis: 1126 ok, 0 fehlgeschlagen ==
```

This means 1126 checks passed and none failed. The count grows as tests are added.
Release build instructions: [docs/RELEASES.md](docs/RELEASES.md) (German).

## Controls

| Input | Action |
|---|---|
| Drag with right or middle mouse button | Pan the map |
| Mouse wheel | Zoom |
| Left click | Perform the current action or select an object |
| Bottom toolbar / construction menu | Select building and interaction modes |
| `1` / `2` / `9` / `0` | Flag / road / demolish / select |
| `Space` | Show building sites, flags, and road helpers |
| `F` | Toggle fog display |
| `K` | Enable or disable enemy AI |
| `J` | Switch enemy AI |
| `P` | Pause production in the selected building |
| `S` | Open settings |
| `F2` / `F3` | Quick save / quick load |
| `F5` / `F9` | Save / load dialog |
| `Pause` | Pause simulation |
| `+` / `-` | Speed up / slow down simulation |
| Click minimap | Center the camera |

## Assets and customization

The game loads PNGs from `assets/` and falls back to placeholders when files are
missing. Artwork can therefore be replaced without editing code.

- `assets/terrain/`: water, grassland, mountains, mountain meadows, sand, and swamp.
- `assets/roads/`: road and cobblestone variants.
- `assets/buildings/`: sprites matching the building definitions.
- `assets/objects/`: trees, stones, ore, and other map objects.
- `assets/goods/`: goods icons matching `core/goods.gd`.
- `assets/units/`: unit sprite sheets.
- `assets/ui/`: UI skin, menu background, controls, and rank badges.
- `assets/designs/`: design drafts, contact sheets, and asset references.

The in-game design editor saves sizes, entrances, and positions in
`assets/design.json`. Gameplay tuning lives in `assets/tuning.json`; UI settings
live in `assets/ui.json`.

See [assets/README.md](assets/README.md) for exact formats and asset rules (German).

## Get involved

Playtesting, feedback, bug reports, balancing ideas, and **AI-written pull
requests** are welcome. Feedback and contributions may be in German or English.

1. Download the current Alpha or run the project with Godot.
2. Report bugs through [GitHub Issues](https://github.com/JobbeDeluxe/grenzmark/issues).
   Include the version, world code/seed, reproduction steps, and expected versus
   actual behavior. Screenshots or savegames help.
3. For code changes, work with an AI agent, branch from `main`, run the core
   tests, and submit a pull request against `main`. Describe the change and its
   validation, and identify the model/agent. Code comments and technical project
   documentation remain German for now.

Before making changes, read the project documents (mostly German):

A detailed **player manual in German and English** is planned in
[issue #77](https://github.com/JobbeDeluxe/grenzmark/issues/77), covering game
mechanics, menus, and step-by-step instructions without prior Settlers knowledge.
New controls and workflows must be documented alongside their implementation.

- [AGENTS.md](AGENTS.md): agent workflow and project rules; English summary at the top.
- [ROADMAP.md](ROADMAP.md): current plan and gameplay gaps.
- [KNOWN_BUGS.txt](KNOWN_BUGS.txt): known issues.
- [assets/README.md](assets/README.md): asset formats and licensing requirements.

Never discard somebody else's local changes. Keep simulation code deterministic
and separate from rendering. Do not contribute proprietary files, original game
graphics, or copied code from commercial games or other projects.

## License

Code and included original or generated project assets use the MIT License
unless a file states otherwise. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).
