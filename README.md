# 🏮 Last Lantern

An original horde-survival game for Roblox. You carry the last lantern through a haunted
night, survive waves of enemies, level up abilities and face a boss at the end of each chapter.

Built in Luau with an AI coding assistant connected directly to Roblox Studio.

---

## Features

- **5 chapters** with rising difficulty, a final boss for each, and **Endless Night** after you clear Chapter 5
- **4 classes**, each with its own playstyle
- **Level-up ability picks** mid-run, chapter-specific weapons and **ability evolutions**
- **13+ enemy types** (Duskmoth, Cinder Tick, Bog Blob, Grave Leaper, Hollow Mender, Gravecaller, Gilded Wisp…)
- **Dash**, **Lantern Flare**, kill-streak **Frenzy**, altars and treasure
- **Lobby** with hero upgrades, a shop, daily missions, challenges and a **Codex**
- **3 Relic game passes** (Robux) with server-side ownership checks
- Low-detail mode, saved settings, pause menu with damage breakdown, off-screen enemy arrows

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

- **Runs are simulated on the client.** That allows hundreds of enemies and lets the level-up menu
  pause time without lag. The server only accepts run results within what's actually possible.
- **The server owns the save.** Gold, upgrades and unlocks change only on the server. Treasure gold
  is capped server-side so it can't be farmed.
- **Data-driven tuning.** Balance lives in `Config` and `Meta`, so designing doesn't mean editing code.
- **No leaderboards yet.** They're held back on purpose until cheat protection is stronger.

## How it was built

I build Last Lantern with an AI coding assistant connected to Roblox Studio through MCP. It can
read and edit scripts, run playtests, take screenshots and publish through Roblox Open Cloud.
I handle design, direction and decisions. The assistant implements, and we verify together:

- **Automated bot playtests** to compare balance changes (treated as noisy evidence, not proof)
- **Screenshots** of every visual change, adjusted until they look right
- **Mock DataStore tests** for save logic, followed by live checks

## Running it

The repo holds the game's code. The map, models and UI assets live in the Roblox place file.
The layout follows [Rojo](https://rojo.space) conventions (`default.project.json`), so the
scripts can be synced into a place that has the map.

## Status

Work in progress. Next up: confirming saves on live servers, phone controls, leaderboards with
anti-cheat, and a public launch.

---

© 2026 An4ss_Hs. All rights reserved. This code is shared for review only.
