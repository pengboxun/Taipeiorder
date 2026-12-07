# Milkshack — build contract (shared by all agents)

Browser game slice: a low-poly 3D Taiwanese bubble-tea shop ("Milkshack 鮮奶小屋"), modeled on a real Shida-area milk-tea shop's look,
with an interactive menu where every Chinese word is hoverable. Static site for GitHub Pages. No build step.

## Branding rules (important)
- Shop name: **Milkshack**, Chinese name **鮮奶小屋**. Never write the real brand names (Milksha, 迷客夏, Milk Shop) anywhere.
- Logo: an ORIGINAL design — a neon milk bottle with a small cow-spot pattern (or a front-facing cartoon cow head). Do NOT copy the real brand's side-profile cow silhouette.
- Neighbor shops must be generic: left = 鹽水雞 (red sign), right = a generic tea/dessert shop like 豆花 (no real brand names such as 一番茶).
- The reference photos in /mnt/user-data/uploads/ are for looking only. Never copy them into the project.

## Files and owners
- `index.html`, `js/scene.js`, `js/vendor/*`, `css/game.css` — SCENE agent
- `js/menu-ui.js`, `css/menu.css` — MENU UI agent
- `data/menu.json` — MENU DATA agent

## Integration
- `index.html` contains `<div id="menu-root"></div>` and loads `<script type="module" src="js/menu-ui.js"></script>` after the scene script.
- Scene opens the menu: `window.dispatchEvent(new CustomEvent('milkshack:open-menu'))`.
- Menu UI tells the scene it is open/closed (scene must pause movement and release pointer lock / ignore keys while open):
  `window.dispatchEvent(new CustomEvent('milkshack:menu-state', {detail:{open:true|false}}))`.
- Menu UI fetches `data/menu.json` (relative path).
- Three.js is vendored at `js/vendor/three.module.js` (+ any addons under `js/vendor/addons/`), loaded via an import map in index.html:
  `{"imports":{"three":"./js/vendor/three.module.js","three/addons/":"./js/vendor/addons/"}}`. No CDN.

## menu.json schema
```jsonc
{
  "shop": { "name": "Milkshack", "zh": [Seg...] },          // 鮮奶小屋 segmented
  "source": "Transcribed from the shop's menu board dated 2022-06-08",
  "sizeNote": [Seg...] | null,
  "sections": [
    {
      "id": "kumo",
      "title": [Seg...],             // e.g. KUMO + 雲 + 奶霜
      "titleEn": "KUMO cloud cream foam",
      "sizes": ["L"] | ["M","L"] | ["M"],
      "note": [Seg...] | null,       // e.g. 升級L杯+20元
      "items": [
        {
          "id": "kumo-black-tea",
          "name": [Seg...],
          "nameEn": "Black tea with cloud cream",
          "variant": [Seg...] | null,   // small print in parentheses on the board, e.g. 娜杯/伯爵/大正, 可換青茶
          "prices": { "M": 55, "L": 65 }, // only the sizes on the board
          "tags": ["recommended","new","coldOnly","caffeineFree"],
          "descEn": "One short sentence: what it is / tastes like, for a beginner."
        }
      ]
    }
  ],
  "options": {
    "ice":    [ { "id": "normal", "label": [Seg...], "en": "regular ice" } ],   // board order: 正常 少冰 微冰 去冰 溫 熱
    "sugar":  [ { "id": "normal", "label": [Seg...], "en": "regular sugar" } ], // 正常糖 少糖 半糖 微糖 無糖
    "toppings": [ { "id": "pearl", "label": [Seg...], "en": "tapioca pearls", "price": 10 } ]
  },
  "legend": [ { "tag": "recommended", "label": [Seg...], "en": "recommended" } ],
  "phrases": [ { "id": "dine", "zh": [Seg...], "en": "For here or to go?" } ]  // a few useful ordering phrases
}
```

### Seg (one word or chunk — gloss WORDS, not single characters)
```jsonc
{ "w": "紅茶", "py": "hóngchá", "zy": "ㄏㄨㄥˊ ㄔㄚˊ", "en": "black tea (lit. red tea)",
  "chars": [ { "c": "紅", "py": "hóng", "zy": "ㄏㄨㄥˊ", "tone": 2, "en": "red" },
             { "c": "茶", "py": "chá",  "zy": "ㄔㄚˊ",  "tone": 2, "en": "tea" } ] }
```
- Non-Chinese chunks (KUMO, Q, L, +, /, numbers, punctuation) are segs with only `w` (and optionally `en`); no py/zy/chars.
- `tone`: 1–4, 5 = neutral. Use Taiwan (MOE) readings and Traditional characters.
