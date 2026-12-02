# Last Lantern

Last Lantern is an original top-down horde survival game for Roblox. Carry the last lantern
through a haunted night, build up your abilities as you level, and defeat each chapter’s boss
to survive until dawn.

Built in **Luau** with **Roblox Studio**. The source is organized for **Rojo**.

## Screenshots

![The Lantern Keeper uses Lantern Flare as a horde closes in around a shrine](docs/screenshots/lantern-hollow-combat.jpg)

*Fighting the horde in Lantern Hollow.*

| Chapter lobby | Level-up choices |
| --- | --- |
| ![The Last Lantern lobby with Lantern Hollow selected](docs/screenshots/chapter-lobby.jpg) | ![Three level-up choices for weapons and charms during a run](docs/screenshots/level-up-choices.jpg) |

Captured during a Roblox Studio playtest.

## Features

- **5 chapters** with rising difficulty, a final boss for each, and **Endless Night** after you clear Chapter 5
- **4 classes**, each with its own playstyle
- **Level-up ability picks** mid-run, chapter-specific weapons and **ability evolutions**
- **13+ enemy types** (Duskmoth, Cinder Tick, Bog Blob, Grave Leaper, Hollow Mender, Gravecaller, Gilded Wisp…)
- **Dash**, **Lantern Flare**, kill-streak **Frenzy**, altars and treasure
- **Lobby** with hero upgrades, a shop, daily missions, challenges and a **Codex**
- **3 Relic game passes** (Robux) with server-side ownership checks
- Low-detail mode, saved settings, pause menu with damage breakdown, off-screen enemy arrows

### Keyboard controls

| Action | Keys |
| --- | --- |
| Move | `WASD` or arrow keys |
| Dash | `Space` or `Left Shift` |
| Lantern Flare | `E` |
| Activate a Relic | `Q` |
| Pause | `P` or `Tab` |

## Architecture

```
src/
├── client/
│   └── LanternGame.client.luau   Main game loop: player, enemies, weapons, waves, bosses
├── server/
│   └── LanternServer.server.luau Saves (DataStore), gold, upgrades, unlocks, game passes
└── shared/LastLantern/
    ├── Config.luau               All combat tuning: weapons, enemies, chapters, relics
    ├── Meta.luau                 Progression data: prices, rewards, missions
    ├── Hud.luau                  In-run HUD and menus, built in code
    ├── Lobby.luau                Lobby screens (Home, Hero, Shop, Rewards, Codex)
    └── Visuals.luau              Pooled parts, effects and sounds
```

**Key design decisions**

- **Client-side runs.** The client simulates enemy waves and pauses combat while players choose a level-up ability.
- **Server-side progression.** The server validates run results and manages gold, upgrades, unlocks and game pass ownership.
- **Data-driven tuning.** `Config` holds combat balance and `Meta` defines progression and rewards.

## How it was built

I lead the game design and development decisions. I work with an AI coding assistant connected
to Roblox Studio through MCP. I use automated playtests to compare balance changes, review visual
changes in screenshots, and test save logic with a mock DataStore before checking it live.

## Running in Roblox Studio

This repository contains the game scripts. To run the game, you also need the original Roblox
place file, which contains the map, models and other place assets.

1. Open the Last Lantern place in Roblox Studio.
2. Run `rojo serve` from this repository and connect using the Studio plugin.
3. Press **Play** in Studio to playtest.

[Rojo documentation](https://rojo.space/docs/v7/)

## Status

Last Lantern is in development. The roadmap includes live save verification, mobile playtesting,
leaderboards, and a public Roblox launch.

---

© 2026 An4ss_Hs. All rights reserved. This code is shared for review only.
