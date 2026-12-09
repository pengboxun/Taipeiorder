# Handoff: city-scale rebuild (paste these to Claude Code, in order)

Read `docs/DESIGN-CITY.md` first, then `data/city.json` (use `python3 tools/route_ref.py` as the reference router).
Rules: edit files on disk, keep Rojo as the source of truth, regenerate data with `python3 tools/gen_city.py` then `python3 roblox/tools/build_data.py`, never publish.

## 0. Sync the new data
> Pull the repo. Run `python3 roblox/tools/build_data.py`. Confirm `Data.load("city")` works in Studio and that `Data.load("chars")` now has 7 tiers. Fix anything that breaks. Then commit and push your earlier Roblox work to GitHub so the chat side can see the current Luau.

## 1. World from the street graph
> Write a world builder module that reads `Data.load("city")` and builds the whole city: ground, roads/streets/lanes/alleys as strips along each entity (widths: road 20 m, street 12 m, lane 5 m, alley 3 m; 1 m = 2.8 studs), sidewalks, intersections from `nodes`. Fill both sides with low-poly building façades (3-6 floors, random 9-16 m widths). Give every address in `addresses` a detailed building: house-number plate and the 巷/弄/號 signs as SurfaceGui text, a door at the `x,y + n*offset` point, and a floor-button panel. Give every restaurant a walk-in shop with a Chinese sign (use `Data.load("restaurants")` names + branch rule in DESIGN-CITY.md), counter, and an order kiosk with a ProximityPrompt. Enable StreamingEnabled. Put it all in chunk Models so streaming works. Playtest, screenshot a street, a lane, an alley and the food street (龍泉街), and report instance counts and frame rate.

## 2. Apartment + bicycle
> Put the player's apartment building at `city.home` with the bicycle parked at its front, facing the lane. Write a stable arcade bicycle controller (W/S throttle, A/D steer, brake, mobile thumbstick) at ~7 m/s top speed, never flipping, handling curbs. Remove the old cutscene/teleport travel. Add the vehicle upgrades from `shop.json` as speed multipliers. Playtest riding from home to 龍泉街 and report how long it takes.

## 3. Map app on the phone
> Add a Map app to the phone UI. Draw `edges` as lines (arterials thick, lanes thin), street names via GlossText (tap for gloss card), restaurants as pins with branch names, the player as an arrow, and a highlighted route. Port `tools/route_ref.py` to Luau (`Navigation.lua`: Dijkstra over edges, `steps_for`, `render_zh`) and show the next step on top as glossed Chinese, counting down distance as the player moves; re-route when off route. Directions go from the player's position to the target (restaurant first, then customer).

## 4. Ordering flow and delivery verdict
> Replace the pickup-bag minigame. Server state machine: Offered → Accepted (route to restaurant) → Ordering → Ordered (route to customer) → AtDoor → Resolved. At the restaurant kiosk, open a cart UI built from the restaurant's real menu (item, size, sugar, ice, qty, add-ons) and a 下單 button; no validation and no feedback. At the customer's door, compare cart vs slip on the **server** using the severity table in DESIGN-CITY.md, apply the pay multipliers in `Config.lua`, and show a glossed Chinese customer reaction that names the mistake. The order generator should pick a restaurant, then a customer address 400-1,100 m away by route, filtered by license.

## 5. Check
> Ride a full job twice (one correct order, one deliberately wrong), confirm pay and the complaint, confirm characters get counted and tier 7 locks pinyin after DevPassTier(7). List everything that is rough.

## Chat side will write next (tell me when you want it)
More restaurant brands with hand-typed glossed menus, complaint/reaction templates in Chinese, the city order generator spec.
