# Hide & Seek [MP]

[![Steam Workshop](https://img.shields.io/badge/Steam-Workshop-blue?logo=steam)](https://steamcommunity.com/sharedfiles/filedetails/?id=3624969238)
[![Docs](https://img.shields.io/badge/Docs-bisocm.org-informational)](https://bisocm.org/projects/hide-seek-teardown)
[![License](https://img.shields.io/badge/License-Apache_2.0-green)](LICENSE)

A multiplayer Hide & Seek game mode for Teardown.

## Features

- **Match Flow:** Setup, Hiding, Seeking, and Intermission phases with team balancing, role rotation, spectating, and join-in-progress.
- **Rules & Presets:** Tag (`E`) and combat elimination modes, optional Infection mode, and one-click presets (Classic, Infection, Stealth).
- **Hider Abilities:** Dash, Super Jump, Prop Mimic, Invisibility, and Smoke Bomb.
- **Seeker Abilities:** Radar, Footprint Trail, and togglable Superstrength (lift heavy props/vehicles with RMB, throw with LMB).
- **Taunts & Scoreboard:** Hider whistle taunts (`T`) with an optional auto-taunt timer, plus a live and end-of-round scoreboard (`Tab`).
- **Admin Menu (`F6`):** Host controls for weapon loadouts, per-ability toggles/cooldowns, and presets.
- **Localization:** English and Russian.

## Controls

| Key | Action |
| --- | --- |
| `E` | Tag hider (Seekers) |
| `Q` / `F` / `X` / `C` / `V` / `G` / `B` | Ability slots |
| `T` | Whistle taunt (Hiders) |
| `RMB` + `LMB` | Lift and throw heavy props/vehicles (Seekers) |
| `Tab` | Scoreboard |
| `F6` | Admin menu (Host) |
| `Scroll` | Cycle spectator target |

## Install

Subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3624969238), or clone this repo into `Documents/Teardown/mods/Hide & Seek [MP]/` and select **Hide and Seek** when hosting a multiplayer game.

Detailed documentation is available at [bisocm.org/projects/hide-seek-teardown](https://bisocm.org/projects/hide-seek-teardown).

## Development

Run the verification suite (Teardown API lint, layer checks, annotations, flatten, and LuaLS diagnostics):

```sh
python scripts/verify.py
```

## Notes & Licensing

- **AI Disclosure:** In-game ability icons are AI-generated. Community icon contributions are welcome.
- **License:** Apache 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
