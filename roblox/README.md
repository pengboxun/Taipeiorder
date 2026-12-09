# Taipei Order — Roblox version

Rojo project. The web game in the repo root stays as the reference; this folder is the Roblox port.

**Status: first scaffold. Written outside Studio and never run.** Expect small Luau errors on first sync. Claude Code (with Studio MCP) should be the one to run it, read the console and fix them. See `docs/HANDOFF.md`.

## What's here

| Path | What |
|---|---|
| `default.project.json` | Rojo map: `src/shared` → ReplicatedStorage.Shared, `src/server` → ServerScriptService.Server, `src/client` → StarterPlayerScripts.Client |
| `tools/build_data.py` | Converts `../data/*.json` into Rojo JSON modules in `src/shared/Data/` (generated, committed) |
| `src/shared/Data/` | `Data.load("chars")` etc. Generated, do not hand-edit |
| `src/shared/Config.lua` | Costs, tier rules, license multipliers, tone colors |
| `src/shared/Remotes.lua` | The whole client/server API in one file |
| `src/server/` | Profile + DataStore save, seen-character counting, Peek (NT$5) |
| `src/client/GlossText.lua` | Tappable words with the reading stacked above every character, tone colored |
| `src/client/GlossCard.lua` | Tap-a-word sheet with per-character breakdown + Peek button |
| `src/client/Main.client.lua` | Prototype phone screen using real menu and address data |

## Setup

1. Install Rojo (CLI + Studio plugin): https://rojo.space/docs
2. Regenerate data if `../data/*.json` changed: `python3 roblox/tools/build_data.py`
3. From this folder: `rojo serve`, then in Studio open a new **saved** place and click Connect in the Rojo plugin.
4. Studio → Game Settings → Security → turn on **Enable Studio Access to API Services** (DataStore needs it).
5. Press Play. You should see the phone with the Shida address, ten Milkshack drinks and a phrase.

## Things to check first (the risky bits)

- Do tone marks (ǎ ǐ ǔ ǖ) render in the reading font? If not, change `FONT_READING` in `GlossText.lua`.
- Do Traditional characters use the Taiwan glyph forms (e.g. 骨, 這)? Test on a Taiwan-locale client.
- Does Rojo turn `.json` files into ModuleScripts that `require` correctly? (It should in current Rojo.) If a generated module is too large for Studio, lower `MAX_BYTES` in `build_data.py` and regenerate.
- Is `Wraps = true` on `UIListLayout` laying words out correctly on a phone-sized viewport (use Studio's device emulator)?

## Testing the pinyin lock without taking the test

In Studio's command bar (server context, while playing):

    game.ServerScriptService.Server.Main.DevPassTier:Invoke(game.Players:GetPlayers()[1], 1)

Tier 1 characters then show no reading; tapping a word shows `???` and a Peek button. The dev hook exists only when `RunService:IsStudio()`.

## Big city version

See `../docs/DESIGN-CITY.md` and `docs/HANDOFF-CITY.md`.

## Not ported yet

Orders engine (`js/game/orders.js` makeBags etc.), pickup, delivery, cutscene, learning-center tests, shop, the 3D world, research logging. Order of work is in `docs/HANDOFF.md`.

## Research logging: do this before collecting anything

Many Roblox players are under 13. Get NTU IRB guidance, keep logs inside the experience, and add a consent screen before any logging. `PlayerData.consented` is reserved for that. Nothing is logged yet.
