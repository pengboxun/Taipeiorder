# Taipei Order 台北外送 — v1 build contract (shared by all agents)

A browser game for Chinese learners living in Taipei. You start as a broke food-delivery driver in a run-down apartment near Shida (師大).
Orders arrive on an in-game phone. Reading Chinese is how you earn: read the order, ride there (map cutscene), pick the right bagged order
by reading its slip, ride to the customer, find the right alley / door number / floor, get paid. Every character you see or look up is tracked.
At the learning center you test on a tier of characters; passing locks pinyin for them (peek costs money), upgrades your license
(pay multiplier + perks). Money buys scooters (faster rides) and apartment furniture.

Static site (GitHub Pages), ES modules, no build step, no CDN. Three.js r187 is vendored at js/vendor (import map `three`, `three/addons/`).
The earlier Milkshack slice (index.html, js/scene*.js, js/menu-ui.js, css/menu.css, data/menu.json) already exists and is reused.

## Branding / realism rules
- Delivery app is ORIGINAL: **飯到了 Fan Dao Le** (orange-red, an original rice-bowl-with-wheels icon). Never "foodpanda", never a panda, never pink.
- Restaurants are fictional: Milkshack 鮮奶小屋 (exists), **阿嬤滷肉飯 A-Ma Braised Pork Rice**, **師大鹽酥雞 Shida Popcorn Chicken**. Learning center: **城南華語中心** (fictional).
- Real street names are fine (師大路, 龍泉街, 泰順街, 浦城街, 和平東路一段, 雲和街); house numbers, customer names and phone numbers are fictional.
- Traditional characters, Taiwan (MOE) readings.

## Files and owners
| Owner | Files |
| --- | --- |
| DATA agent | `data/chars.json`, `data/restaurants.json`, `data/addresses.json`, `data/orders.json`, `data/notes.json`, `data/shop.json` |
| SYSTEMS/UI agent | `js/game/main.js`, `js/game/state.js`, `js/game/log.js`, `js/game/gloss.js`, `js/game/phone.js`, `js/game/orders.js`, `js/game/cutscene.js`, `js/game/pickup.js`, `js/game/deliver.js`, `js/game/test.js`, `js/game/shop.js`, `css/game-ui.css` |
| WORLD agent (3D) | `index.html` (new game entry), `milkshack.html` (old slice moved here, still working), `js/world/*.js`, `css/world.css`; may refactor `js/scene*.js` into `js/world/` |

## Global API between WORLD and SYSTEMS (window-level, no imports needed across owners)
WORLD exposes `window.World`:
```js
World.ready            // Promise resolved when the renderer is up
World.goto(locationId, params)  // returns Promise; fades out/in, places player at the location's spawn
World.setInputEnabled(bool)     // UI calls false while phone/overlays are open (release pointer lock, stop movement)
World.setFurniture(ids)         // array of owned furniture ids → shows those objects in the apartment
World.setVehicle(id|null)       // shows owned scooter parked outside apartment/at shops (cosmetic)
```
Location ids and params:
- `apartment` — small run-down room (peeling paint, bare bulb, mattress on floor, fan, window with Taipei night view). Interactables: `bed` (sleep → next day), `door` (go out → phone map).
- `shop:<restaurantId>` — Shida street at night in front of that restaurant (reuse Milkshack street; the street block has all three restaurants side by side plus the learning center a few doors down). Interactables: `counter:<restaurantId>`, `learning-center` (door).
- `learning-center` — classroom interior with a test desk. Interactable: `test-desk`.
- `alley:<addressId>` — params: `{ address }` (the address object from addresses.json). A Taipei 巷/弄 alley: lane sign at entrance (e.g. "龍泉街 52巷"), 弄 sub-sign if any, a row of 6–8 doors with blue/white Taipei door-number plates (e.g. "3號", "5號"), scooters, AC units, potted plants. Door numbers come from `address.doorsInAlley` (array of numbers, includes the right one). Interactables: `door:<number>`.

WORLD emits interactions; SYSTEMS listens:
```js
window.dispatchEvent(new CustomEvent('game:interact', { detail: { id: 'counter:milkshack' } }))
```
WORLD shows a prompt pill near an interactable ("E 互動" + a short label passed by WORLD, e.g. "櫃台 Counter", "3號"). E key / tap triggers.
Pressing **P** or tapping the on-screen phone button (bottom-right) dispatches `game:phone` (SYSTEMS opens/closes the phone).
WORLD listens to nothing else; SYSTEMS calls World.* functions.

## Game flow (SYSTEMS owns)
1. First load: title screen → short story card ("你剛搬到台北…") → research consent screen (see Logging) → `World.goto('apartment')`.
2. Phone app 飯到了 shows 3 order offers (from orders generator). Accept one. Order card shows restaurant, items (glossed), customer address (glossed), note (glossed), base pay.
3. Leaving the apartment / tapping 出發 → map cutscene (2D SVG of the Shida blocks, a scooter/bike icon travels along streets to the restaurant; duration: bike 4 s, scooter 2 s; in-game minutes advance) → `World.goto('shop:<id>')`.
4. At `counter:<id>` → PICKUP screen: 4–6 bagged orders on the counter, each with a printed slip (order number like #A17, short item list, sometimes customer surname 陳先生). Pick the one matching your order. Wrong pick = −rating, retry costs time.
5. Phone → 出發 to customer → cutscene → `World.goto('alley:<addressId>')`. Address shown on phone (glossed). Walk to the right door → `door:<n>` → if wrong number: "不是這裡" + time penalty. Right door → INTERCOM screen with floor buttons (1樓…6樓, some buildings label 地下室) → pick floor → handoff; if note says 放門口 / 請打電話 / 不要按電鈴, the correct action must be chosen (choice buttons) for full tip.
6. Payout screen: base pay × license multiplier + tip (speed, correctness, notes followed). Rating stars. Back to phone with new offers.
7. Day ends after ~8 orders or sleeping; small daily rent (NT$150) auto-deducted at sleep.

## Characters, lookups, locks, licenses
- Every Chinese char rendered through `gloss.js` counts as **seen** (once per render of a given order/screen, not per frame).
- Hover/tap a word → gloss card (word, reading, English, per-char breakdown) = a **lookup** (logged per char).
- A tier is test-eligible when ≥80% of its chars have been seen ≥3 times. Test fee NT$100.
- Test (`test-desk`): 15–20 items drawn from the tier: char → pick reading+meaning (4 options); word → pick meaning; meaning → pick char; plus 2–3 "read this address/slip" items. Pass ≥80%.
- Passing: all chars in that tier become **locked** (status `passed`): gloss shows the character but NO pinyin/zhuyin and no English; card offers "偷看 Peek NT$5" which reveals for that one view (logged as `peek`, money deducted, peeks reduce tips? no — just cost).
- License levels: 0 新手 (×1.0) → 1 銅牌 (×1.2) → 2 銀牌 (×1.5) → 3 金牌 (×1.8) → 4 鑽石 (×2.2). Each passed tier = +1 level. Perks: L1 unlocks 阿嬤滷肉飯 orders (higher pay); L2 unlocks night bonus; (later tiers just data).
- Reading display setting: pinyin / 注音 / tone colors on/off (like Milkshack).

## Logging (research) — SYSTEMS owns `js/game/log.js`
- Consent screen on first run: explain plainly that anonymous learning data stays on this device and can be exported by the player; choice "Allow" / "No thanks" (game works either way; if declined, nothing is logged). Changeable in phone 設定.
- Anonymous `playerId` (random uuid), `sessionId` per page load, schema version.
- Events (each: `t` ISO timestamp, `ms` since session start, `type`, payload): `session_start` (ua, viewport, readingMode), `consent`, `char_seen` (char, ctx), `lookup` (char, word, ctx), `peek` (char, cost), `order_offer`, `order_accept`, `pickup_attempt` (correct:boolean, chosenId, ms), `door_attempt` (correct, number), `floor_attempt`, `note_action`, `delivery_complete` (pay, tip, durationMs, errors), `test_start` (tier), `test_item` (itemId, type, char, correct, ms, chosen), `test_result` (tier, score, passed), `purchase`, `setting_change`, `session_end` (on visibilitychange/hidden).
- Storage: IndexedDB if available else localStorage, batched; cap ~50k events with oldest dropped.
- Phone 設定 → "Export research data": downloads JSON (all events + per-char summary table) and CSV of per-char summary (char, tier, firstSeen, seenCount, lookupCount, peekCount, testCorrect, testTotal, passedAt).
- Save game state separately (localStorage key `taipeiorder.save.v1`), with try/catch; "Reset game" in 設定.

## Data schemas (DATA agent writes; SYSTEMS reads)
Seg (same as Milkshack): `{ "w":"紅茶","py":"hóngchá","zy":"ㄏㄨㄥˊ ㄔㄚˊ","en":"black tea","chars":[{"c":"紅","py":"hóng","zy":"ㄏㄨㄥˊ","tone":2,"en":"red"},...] }`; non-Chinese segs have only `w`.

`data/chars.json`
```jsonc
{ "tiers": [ { "id": 1, "name":[Seg], "nameEn":"Numbers & addresses", "chars": ["一","二",...] }, ... ],
  "chars": { "號": { "py":"hào","zy":"ㄏㄠˋ","tone":4,"en":"number (house no.)", "examples":[ [Seg...] ] } } }
```
Tier 1 (~40): numerals 一–十 百 千 兩 零, 號 樓 巷 弄 段 路 街 東 西 南 北 大 中 小 杯 份 個 元 先生 小姐 (先 生 小 姐), 門 口. Tier 2 (~40): drink/sugar/ice/size words from Milkshack + 飯 麵 湯 雞 肉 蛋 菜 辣 加 不 要 冰 糖 茶 奶 珍 珠 etc. Tiers 3–5 can be defined as data (meals, places, notes) even if v1 only tests 1–2. Every char used anywhere in orders/addresses/notes/slips must exist in `chars` with a tier.

`data/restaurants.json` — 3 restaurants: `{id, name:[Seg], nameEn, street:[Seg], licenseRequired, payBase, items:[{id,name:[Seg],nameEn,price,options?}]}`. Milkshack items may reference `data/menu.json` ids (include `menuRef: "data/menu.json"` and a curated list of ~12 item ids + the sugar/ice options).

`data/addresses.json` — ~15 addresses within the Shida blocks: `{id, segs:[Seg] (full address e.g. 臺北市大安區龍泉街52巷7號3樓 split into meaningful chunks), street, lane, alley|null, number, floor, doorsInAlley:[...], customer:{surname:[Seg], title:"先生"|"小姐"}, mapNode}`; plus `map` with simple street graph (nodes with x,y in a 0–1000 SVG space, edges with street name seg) covering the restaurants, apartment, learning center and every address.

`data/notes.json` — customer notes: `{id, segs:[Seg], en, action:"leave_at_door"|"call"|"no_bell"|"none"|"extra_sauce"..., correctChoice}` e.g. 放門口就好, 到了請打電話, 不要按電鈴，寶寶在睡覺, 謝謝外送員.

`data/orders.json` — generator rules: per restaurant, item combos, quantities, option combos (半糖少冰…), slip format; and slip-distractor rules (same restaurant, differ by 1 item/size/sugar/number).

`data/shop.json` — vehicles: 腳踏車 (start, owned), 二手機車 NT$12000 (2× speed), 電動機車 NT$38000 (2.5×, cheaper per ride); furniture: 床架 bed frame NT$3000, 書桌 desk NT$2500, 電視 TV NT$6000, 盆栽 plant NT$600, 地毯 rug NT$1200, 冰箱 fridge NT$5000, 冷氣 AC NT$15000; each with name Seg, ids used by World.setFurniture. All names glossed.

Starting money NT$300. Base pay NT$60–120 per delivery.

## Shared UI style
Phone = a portrait phone frame (max 380×760) sliding up from bottom-right, dark mode, app grid: 飯到了 (orders), 地圖 Map, 錢包 Wallet, 漢字 Characters (tier progress, per-char status seen/passed), 執照 License, 購物 Shop, 設定 Settings. All Chinese text through gloss.js. Font stack "Noto Sans TC","PingFang TC","Microsoft JhengHei",sans-serif. Mobile-friendly.
