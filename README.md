# Taipei Order 台北外送

A browser game for Chinese learners living in Taipei. You start as a broke delivery driver in a run-down apartment near Shida. Orders arrive on your phone (the original app 飯到了). Reading Chinese is how you earn: read the order, ride there, pick the right bag by its slip, find the right alley, door and floor, and deliver. Pass character tests at the learning center to lock the pinyin for those characters, upgrade your license for a pay multiplier, and spend your money on scooters and furniture.

All shops, people and house numbers are fictional. Street names are real.

## Play
Open `index.html` through a web server (ES modules need http): `python3 -m http.server 8000`, then http://localhost:8000.
- **Desktop:** click to look, WASD to walk, **E** to interact, **P** for the phone.
- **Phone:** left half to walk, drag right half to look, tap the phone button.
- Dev shortcut: `index.html?loc=apartment` (or `shop:milkshack`, `learning-center`).

## Research logging
Opt-in, anonymous, stored on the player's device only. Phone → 設定 → Export research data gives a JSON event log and a per-character CSV. Declining consent logs nothing. See `CONTRACT-DELIVERY.md` for the event list.

## Files
| Path | What |
| --- | --- |
| `index.html`, `js/world/` | 3D world: apartment, Shida street, classroom, alleys |
| `js/game/`, `css/game-ui.css` | Phone, orders, cutscene, pickup, delivery, tests, shop, logging |
| `data/*.json` | Characters (261, 6 tiers), restaurants, addresses and street map, orders, notes, shop |
| `milkshack.html`, `js/scene*.js`, `js/menu-ui.js` | The original Milkshack walk-around menu slice |
| `CONTRACT.md`, `CONTRACT-DELIVERY.md` | Schemas and events |
| `js/vendor/` | Three.js r187 (MIT) |
