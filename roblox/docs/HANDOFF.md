# Handoff: what Claude Code should do in Studio

Division of labor: the chat side writes code and data into this repo. Claude Code (connected to Studio's MCP server) builds the 3D world, runs the game, reads the console and fixes errors.

## Step 0 — Get it running (paste this to Claude Code first)

> Read `roblox/README.md` and `roblox/docs/HANDOFF.md`. I have Rojo serving `roblox/` into Studio. Use the Studio MCP tools to:
> 1. List the open Studios, then run a playtest (start_stop_play) and read the console output.
> 2. Fix every Luau error in `roblox/src/` (edit the files on disk, not in Studio, so Rojo stays the source of truth).
> 3. Take a screenshot and tell me whether the phone screen shows Chinese with the pinyin stacked above each character, in tone colors.
> 4. Check the four "Things to check first" in the README and report results.
> Do not publish the place.

## Step 1 — Verify the text rendering (blocker for everything)
Pass/fail on a phone-sized viewport: tone marks render, Taiwan glyph forms, wrapping, tap opens the gloss card, Peek works after `DevPassTier`.

## Step 2 — World, in this order
Use `../data/addresses.json` (`map.nodes`, `map.edges`, `map.streetLabels`) for the street layout around Shida; it is approximate, not survey-accurate.
1. Apartment interior (small, run-down; furniture slots from `../data/shop.json`).
2. One street block with the Milkshack front (`../js/world/milkshack-front.js` has dimensions/colors to copy; it is Three.js, read it for layout only).
3. Alleys with doors/floors for the 15 addresses, then the other two shops.
4. Learning center interior.
Keep it low-poly and recognisable. Use Parts and simple procedural models; no Google Maps imagery or scraped assets.

## Step 3 — Port the game loop (read the JS, rewrite in Luau)
In this order, each in its own module, server-authoritative for money and progress:
`../js/game/orders.js` → `Orders` (makeBags and its mutation kinds matter: bags must differ)
`pickup.js`, `deliver.js`, `cutscene.js` (route map cutscene stands in for driving), `test.js` (tier tests; 75% seen-2+ eligibility, 80% pass, NT$100 fee), `shop.js`, `phone.js` (the real phone app; replaces the prototype screen).
Contracts: `../CONTRACT.md`, `../CONTRACT-DELIVERY.md`.

## Step 4 — Before any real players
Consent screen + research logging (needs IRB sign-off; many players are minors), remove the `DevPassTier` hook, block tiers passed out of order, replace the console-visible test answers.

## Guardrails
- Edit files on disk; do not leave changes only inside Studio.
- `save_place` is fine; never publish without asking.
- Don't regenerate `src/shared/Data/` by hand; run `tools/build_data.py`.
