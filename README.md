# Milkshack 鮮奶小屋

A walkable low-poly Taiwanese milk-tea shop for learners of Chinese. Walk up to the counter, open the menu, hover any word for its meaning, reading and character breakdown, then build an order (size, 甜度, 冰量, 加料) and hear it read back as a Chinese sentence.

Milkshack is a fictional shop inspired by Taipei's milk-tea stands.

## Play
- **Desktop:** click to look around, WASD to walk (Shift = faster), **E** at the counter to order, Esc to close.
- **Phone:** touch the left half to walk, drag the right half to look, tap the 點餐 pill.

## Run locally
Static files, no build step. Serve the folder (ES modules need http, not file://):

```
python3 -m http.server 8000
```
Then open http://localhost:8000. For GitHub Pages, push the folder as-is and enable Pages on the branch root.

## Files
| Path | What |
| --- | --- |
| `index.html` | Page, import map, HUD |
| `js/scene.js`, `js/scene-world.js`, `js/scene-textures.js` | Three.js world, controls, Canvas2D signage |
| `js/menu-ui.js`, `css/menu.css` | Menu overlay, hover glosses, order builder |
| `data/menu.json` | Menu: 54 drinks, word-segmented with pinyin, 注音, English, per-character glosses |
| `js/vendor/` | Three.js r187 (MIT), vendored, no CDN |
| `CONTRACT.md` | Event names and the `menu.json` schema |

## Adding a shop later
Write a new `menu.json` following the schema in `CONTRACT.md`; the menu UI renders any shop that matches it.

## Credits
Three.js © three.js authors (MIT).
