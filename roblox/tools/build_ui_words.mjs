// Build src/shared/UiWords.json from the web game's UI glossary (js/game/gloss.js `const UI = {...}`),
// so the Roblox phone prints the same labels with the same readings, zhuyin and tones.
// Run from anywhere:  node roblox/tools/build_ui_words.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const { seg } = await import(pathToFileURL(resolve(ROOT, 'js/game/pinyin.js')).href);

const src = readFileSync(resolve(ROOT, 'js/game/gloss.js'), 'utf8');
const start = src.indexOf('const UI = {');
const end = src.indexOf('\n};', start);
if (start < 0 || end < 0) throw new Error('UI glossary not found in gloss.js');
// The block is a plain object literal of string arrays: safe to evaluate on its own.
const UI = new Function(`return ${src.slice(start + 'const UI = '.length, end + 2)}`)();

const out = {};
for (const [w, [py, en, ce]] of Object.entries(UI)) out[w] = seg(w, py, en, ce);
const dest = resolve(ROOT, 'roblox/src/shared/UiWords.json');
writeFileSync(dest, JSON.stringify(out), 'utf8');
console.log(`wrote ${Object.keys(out).length} words -> ${dest}`);
