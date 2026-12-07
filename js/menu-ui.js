// Milkshack 鮮奶小屋 — interactive menu overlay (MENU UI agent).
// Plain ES module. No frameworks, no CDN. All data rendered via DOM APIs / textContent.

const MENU_URL = 'data/menu.json';
const PREFS_KEY = 'milkshack.menu.prefs.v1';
const SVG_NS = 'http://www.w3.org/2000/svg';
const HAN_RE = /[㐀-鿿豈-﫿]/;

// ---------- stylesheet ----------
(function injectCss() {
  try {
    const href = new URL('../css/menu.css', import.meta.url).href;
    if (![...document.querySelectorAll('link[rel="stylesheet"]')].some(l => l.href === href)) {
      const link = document.createElement('link');
      link.rel = 'stylesheet';
      link.href = href;
      document.head.appendChild(link);
    }
  } catch (e) { /* ignore */ }
})();

// ---------- prefs ----------
const DEFAULT_PREFS = { reading: 'py', ruby: false, tones: true, english: false };
function loadPrefs() {
  try {
    const raw = localStorage.getItem(PREFS_KEY);
    if (raw) {
      const p = JSON.parse(raw);
      const out = { ...DEFAULT_PREFS };
      if (['py', 'zy', 'off'].includes(p.reading)) out.reading = p.reading;
      for (const k of ['ruby', 'tones', 'english']) if (typeof p[k] === 'boolean') out[k] = p[k];
      return out;
    }
  } catch (e) { /* ignore */ }
  return { ...DEFAULT_PREFS };
}
function savePrefs() {
  try { localStorage.setItem(PREFS_KEY, JSON.stringify(prefs)); } catch (e) { /* ignore */ }
}
const prefs = loadPrefs();

// ---------- built-in glossary (for UI labels and the read-back sentence) ----------
function mk(w, py, zy, en, charEns) {
  const pys = py.split(/\s+/);
  const zys = zy.split(/\s+/);
  const cs = [...w];
  const chars = cs.length === pys.length && cs.length === zys.length
    ? cs.map((c, i) => ({ c, py: pys[i], zy: zys[i], tone: toneFromZy(zys[i]) || toneFromPy(pys[i]), en: charEns ? charEns[i] : undefined }))
    : undefined;
  return { w, py: py.replace(/\s+/g, cs.length > 2 ? ' ' : ''), zy, en, chars };
}
const T = (w, en) => ({ w, en }); // non-Chinese chunk

const G = {
  woyao: mk('我要', 'wǒ yào', 'ㄨㄛˇ ㄧㄠˋ', 'I want / I\'d like', ['I, me', 'want']),
  big: mk('大杯的', 'dà bēi de', 'ㄉㄚˋ ㄅㄟ ˙ㄉㄜ', 'large-size (cup)', ['big', 'cup', '(particle linking a description to a noun)']),
  mid: mk('中杯的', 'zhōng bēi de', 'ㄓㄨㄥ ㄅㄟ ˙ㄉㄜ', 'medium-size (cup)', ['middle', 'cup', '(particle linking a description to a noun)']),
  sizeL: mk('大杯', 'dà bēi', 'ㄉㄚˋ ㄅㄟ', 'large (L)', ['big', 'cup']),
  sizeM: mk('中杯', 'zhōng bēi', 'ㄓㄨㄥ ㄅㄟ', 'medium (M)', ['middle', 'cup']),
  jia: mk('加', 'jiā', 'ㄐㄧㄚ', 'add', ['add']),
  haiyou: mk('還有', 'hái yǒu', 'ㄏㄞˊ ㄧㄡˇ', 'and also', ['still, also', 'have']),
  normalIce: mk('正常冰', 'zhèng cháng bīng', 'ㄓㄥˋ ㄔㄤˊ ㄅㄧㄥ', 'regular ice', ['proper', 'normal', 'ice']),
  tiandu: mk('甜度', 'tián dù', 'ㄊㄧㄢˊ ㄉㄨˋ', 'sweetness level', ['sweet', 'degree']),
  bingliang: mk('冰量', 'bīng liàng', 'ㄅㄧㄥ ㄌㄧㄤˋ', 'amount of ice', ['ice', 'amount']),
  tangliang: mk('糖量', 'táng liàng', 'ㄊㄤˊ ㄌㄧㄤˋ', 'amount of sugar', ['sugar', 'amount']),
  jialiao: mk('加料', 'jiā liào', 'ㄐㄧㄚ ㄌㄧㄠˋ', 'add-ons, toppings', ['add', 'ingredients']),
  shuliang: mk('數量', 'shù liàng', 'ㄕㄨˋ ㄌㄧㄤˋ', 'quantity', ['number', 'amount']),
  daxiao: mk('大小', 'dà xiǎo', 'ㄉㄚˋ ㄒㄧㄠˇ', 'size', ['big', 'small']),
  dingdan: mk('訂單', 'dìng dān', 'ㄉㄧㄥˋ ㄉㄢ', 'order (list)', ['to order, book', 'list, slip']),
  yigong: mk('一共', 'yí gòng', 'ㄧˊ ㄍㄨㄥˋ', 'altogether, in total', ['one', 'together']),
  yuan: mk('元', 'yuán', 'ㄩㄢˊ', 'dollar (NT$)', ['dollar']),
  shiyong: mk('實用', 'shí yòng', 'ㄕˊ ㄩㄥˋ', 'useful, practical', ['real, solid', 'use']),
  juzi: mk('句子', 'jù zi', 'ㄐㄩˋ ˙ㄗ', 'sentence', ['sentence', '(noun suffix)']),
  songchu: mk('送出', 'sòng chū', 'ㄙㄨㄥˋ ㄔㄨ', 'send out, submit', ['send', 'out']),
  caidan: mk('菜單', 'cài dān', 'ㄘㄞˋ ㄉㄢ', 'menu', ['dish', 'list']),
  jiaru: mk('加入', 'jiā rù', 'ㄐㄧㄚ ㄖㄨˋ', 'add into', ['add', 'enter']),
};
const NUMS = [
  null,
  ['一', 'yì', 'ㄧˋ', 'one'], ['兩', 'liǎng', 'ㄌㄧㄤˇ', 'two'], ['三', 'sān', 'ㄙㄢ', 'three'],
  ['四', 'sì', 'ㄙˋ', 'four'], ['五', 'wǔ', 'ㄨˇ', 'five'], ['六', 'liù', 'ㄌㄧㄡˋ', 'six'],
  ['七', 'qī', 'ㄑㄧ', 'seven'], ['八', 'bā', 'ㄅㄚ', 'eight'], ['九', 'jiǔ', 'ㄐㄧㄡˇ', 'nine'],
  ['十', 'shí', 'ㄕˊ', 'ten'],
];
function cupsSeg(n) {
  const d = NUMS[n];
  if (!d) return T(`${n}杯`, `${n} cups`);
  return mk(d[0] + '杯', `${d[1]} bēi`, `${d[2]} ㄅㄟ`, n === 1 ? 'one cup (of)' : `${d[3]} cups (of)`,
    [d[3], 'cup (measure word for drinks)']);
}

// ---------- tone helpers ----------
function toneFromZy(z) {
  if (!z) return 0;
  if (z.startsWith('˙') || z.endsWith('˙')) return 5;
  if (z.includes('ˊ')) return 2;
  if (z.includes('ˇ')) return 3;
  if (z.includes('ˋ')) return 4;
  return 1;
}
const TONE_MARKS = { 1: 'āēīōūǖĀĒĪŌŪǕ', 2: 'áéíóúǘÁÉÍÓÚǗ', 3: 'ǎěǐǒǔǚǍĚǏǑǓǙ', 4: 'àèìòùǜÀÈÌÒÙǛ' };
function toneFromPy(p) {
  if (!p) return 0;
  for (const t of [1, 2, 3, 4]) for (const ch of TONE_MARKS[t]) if (p.includes(ch)) return t;
  return 5;
}
function isChineseSeg(s) { return !!(s && typeof s.w === 'string' && HAN_RE.test(s.w)); }

// Characters of a seg with readings/tone, degrading gracefully.
function charsOf(seg) {
  if (Array.isArray(seg.chars) && seg.chars.length) {
    return seg.chars.map(c => ({
      c: c.c || '', py: c.py, zy: c.zy, en: c.en,
      tone: c.tone || toneFromZy(c.zy) || toneFromPy(c.py) || 0,
    }));
  }
  const cs = [...(seg.w || '')];
  const zys = seg.zy ? seg.zy.trim().split(/\s+/) : [];
  const pys = seg.py ? seg.py.trim().split(/\s+/) : [];
  return cs.map((c, i) => {
    const han = HAN_RE.test(c);
    const zy = han && zys.length === cs.length ? zys[i] : undefined;
    const py = han && pys.length === cs.length ? pys[i] : undefined;
    return { c, zy, py, tone: zy ? toneFromZy(zy) : (py ? toneFromPy(py) : 0), derived: true };
  });
}
function reading(obj) {
  if (!obj) return '';
  if (prefs.reading === 'zy') return obj.zy || obj.py || '';
  if (prefs.reading === 'py') return obj.py || obj.zy || '';
  return '';
}
const segsText = segs => (segs || []).map(s => (s && s.w) || '').join('');

// ---------- DOM helpers ----------
function h(tag, attrs, ...kids) {
  const el = document.createElement(tag);
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k === 'text') el.textContent = v;
      else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? '' : String(v));
    }
  }
  for (const k of kids.flat()) {
    if (k == null || k === false) continue;
    el.appendChild(typeof k === 'string' || typeof k === 'number' ? document.createTextNode(String(k)) : k);
  }
  return el;
}
function svg(tag, attrs, ...kids) {
  const el = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs || {})) el.setAttribute(k, String(v));
  for (const k of kids) if (k) el.appendChild(k);
  return el;
}

// ---------- icons (inline SVG) ----------
const ICON_EN = { recommended: 'recommended', new: 'new item', coldOnly: 'cold only', caffeineFree: 'caffeine-free' };
function icon(tag, size = 14) {
  const s = svg('svg', { viewBox: '0 0 16 16', width: size, height: size, class: `ms-ic ms-ic-${tag}`, 'aria-hidden': 'true', focusable: 'false' });
  if (tag === 'recommended') {
    s.appendChild(svg('path', { d: 'M2 12.5 1.2 4.6l3.9 3.1L8 2.6l2.9 5.1 3.9-3.1-.8 7.9z', fill: '#f4d35e', stroke: '#9a7b12', 'stroke-width': '1.1', 'stroke-linejoin': 'round' }));
    s.appendChild(svg('rect', { x: 2.2, y: 13, width: 11.6, height: 1.6, rx: .5, fill: '#9a7b12' }));
  } else if (tag === 'new') {
    s.appendChild(svg('path', { d: 'M8 1.2l2.05 4.3 4.7.6-3.45 3.25.88 4.65L8 11.75 3.82 14l.88-4.65L1.25 6.1l4.7-.6z', fill: '#d62f2f' }));
  } else if (tag === 'coldOnly') {
    const g = svg('g', { stroke: '#1e7fc2', 'stroke-width': '1.5', 'stroke-linecap': 'round', fill: 'none' });
    for (const a of [0, 60, 120]) {
      const r = svg('g', { transform: `rotate(${a} 8 8)` });
      r.appendChild(svg('path', { d: 'M8 1.5v13M6 3.2 8 5l2-1.8M6 12.8 8 11l2 1.8' }));
      g.appendChild(r);
    }
    s.appendChild(g);
  } else if (tag === 'caffeineFree') {
    s.appendChild(svg('circle', { cx: 8, cy: 8, r: 5.9, fill: 'none', stroke: '#33413f', 'stroke-width': '1.5' }));
    s.appendChild(svg('path', { d: 'M3.9 12.1 12.1 3.9', stroke: '#33413f', 'stroke-width': '1.5' }));
  }
  return s;
}
function tagMark(tag) {
  return h('span', { class: `ms-mark ms-mark-${tag}`, role: 'img', 'aria-label': ICON_EN[tag] || tag, title: ICON_EN[tag] || tag }, icon(tag));
}
function logoSvg(size = 46) {
  // Original mark: a glowing milk bottle with cow spots.
  const s = svg('svg', { viewBox: '0 0 40 56', width: size * 40 / 56, height: size, class: 'ms-logo', 'aria-hidden': 'true', focusable: 'false' });
  s.appendChild(svg('path', { d: 'M13 3h14v7l5 9v30a4 4 0 0 1-4 4H12a4 4 0 0 1-4-4V19l5-9z', fill: '#ffffff', stroke: '#2e8b3a', 'stroke-width': '2.6', 'stroke-linejoin': 'round' }));
  s.appendChild(svg('rect', { x: 11.5, y: 1.5, width: 17, height: 5, rx: 1.6, fill: '#2e8b3a' }));
  s.appendChild(svg('path', { d: 'M10 26c3-1.8 6 1.2 3.6 4.2-2 2.6-5.2.8-3.6-4.2z', fill: '#2e8b3a' }));
  s.appendChild(svg('path', { d: 'M22 33c3.4-2.6 9 .2 7.6 4.6-1.2 3.6-7 3.6-8.4.6-.6-1.6-.2-4 .8-5.2z', fill: '#2e8b3a' }));
  s.appendChild(svg('path', { d: 'M24 21.5c1.6-1 3.6.2 3 1.8-.6 1.4-3 1.6-3.6.4-.3-.7 0-1.6.6-2.2z', fill: '#2e8b3a' }));
  s.appendChild(svg('path', { d: 'M12 44c4-1 12-1 16 0', stroke: '#2e8b3a', 'stroke-width': '1.6', fill: 'none', 'stroke-linecap': 'round' }));
  return s;
}
// Cup with an ice level (0..1) for the legend strip; hot=steam.
function cupIcon(level, kind) {
  const s = svg('svg', { viewBox: '0 0 20 24', width: 18, height: 22, class: 'ms-cup', 'aria-hidden': 'true', focusable: 'false' });
  s.appendChild(svg('path', { d: 'M3 5h14l-1.6 17H4.6z', fill: kind === 'hot' ? '#f6d9b8' : kind === 'warm' ? '#f1e6cf' : '#bfe3b5', stroke: '#2e8b3a', 'stroke-width': '1.3', 'stroke-linejoin': 'round' }));
  if (level > 0) {
    const n = Math.round(level * 4);
    for (let i = 0; i < n; i++) {
      s.appendChild(svg('rect', { x: 5 + (i % 2) * 5, y: 18 - Math.floor(i / 2) * 4.5 - (i % 2) * 1.5, width: 4, height: 3.6, rx: .6, fill: '#eaf8ff', stroke: '#3a8fc4', 'stroke-width': '.8' }));
    }
  }
  if (kind === 'hot' || kind === 'warm') {
    const op = kind === 'hot' ? 1 : .55;
    s.appendChild(svg('path', { d: 'M7 3.6c-1-1 1-1.8 0-3M10.5 3.6c-1-1 1-1.8 0-3M14 3.6c-1-1 1-1.8 0-3', stroke: '#c0612b', 'stroke-width': '1', fill: 'none', opacity: op, 'stroke-linecap': 'round' }));
  }
  return s;
}
function sugarIcon(level) {
  const s = svg('svg', { viewBox: '0 0 20 22', width: 18, height: 20, class: 'ms-sugar', 'aria-hidden': 'true', focusable: 'false' });
  s.appendChild(svg('rect', { x: 1, y: 3, width: 18, height: 18, rx: 2, fill: '#ffffff', stroke: '#2e8b3a', 'stroke-width': '1.2' }));
  const hgt = 16 * level;
  if (hgt > 0) s.appendChild(svg('rect', { x: 2.6, y: 19.4 - hgt, width: 14.8, height: hgt, rx: 1, fill: '#55a84f' }));
  return s;
}

// ---------- word rendering (glossable) ----------
const segOf = new WeakMap();
function toneClass(t) { return prefs.tones && t ? ` ms-t${t}` : ''; }

/**
 * Render an array of segs. opts.focusable (default true) makes Chinese words tab stops;
 * set false when inside a <button>/<label> (no nested interactive content).
 */
function words(segs, opts = {}) {
  const focusable = opts.focusable !== false;
  const frag = document.createDocumentFragment();
  for (const s of segs || []) {
    if (!s || typeof s.w !== 'string') continue;
    if (!isChineseSeg(s)) {
      frag.appendChild(h('span', { class: 'ms-plain', title: s.en || null }, s.w));
      continue;
    }
    const el = h('span', {
      class: 'ms-w',
      lang: 'zh-Hant-TW',
      tabindex: focusable ? '0' : null,
      'aria-label': focusable ? `${s.w}${s.py ? ', ' + s.py : ''}${s.en ? ', ' + s.en : ''}` : null,
      'aria-describedby': focusable ? 'ms-tip' : null,
    });
    segOf.set(el, s);
    if (prefs.ruby && prefs.reading !== 'off') {
      const cs = charsOf(s);
      const perChar = cs.length && cs.every(c => !HAN_RE.test(c.c) || reading(c));
      if (perChar) {
        for (const c of cs) {
          const r = HAN_RE.test(c.c) ? reading(c) : '';
          const rb = h('ruby', { class: 'ms-rb' + toneClass(c.tone) }, c.c);
          rb.appendChild(h('rt', { 'aria-hidden': 'true' }, r));
          el.appendChild(rb);
        }
      } else {
        const rb = h('ruby', { class: 'ms-rb' });
        for (const c of cs) rb.appendChild(h('span', { class: toneClass(c.tone).trim() || null }, c.c));
        rb.appendChild(h('rt', { 'aria-hidden': 'true' }, reading(s)));
        el.appendChild(rb);
      }
    } else {
      el.textContent = s.w;
    }
    frag.appendChild(el);
  }
  return frag;
}

// ---------- state ----------
let data = null;
let dataPromise = null;
let isOpen = false;
let lastFocus = null;
let order = []; // {key, item, section, size, sugar, ice, toppings:[opt], qty, unit}
let panelState = null; // {item, section, size, sugar, ice, toppings:Set, qty}
let phrasesOpen = false;
let ticketOpen = true;
const ui = {};

function loadData() {
  if (data) return Promise.resolve(data);
  if (!dataPromise) {
    dataPromise = fetch(MENU_URL, { cache: 'no-cache' })
      .then(r => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.json(); })
      .then(j => (data = normalize(j)))
      .catch(err => { dataPromise = null; throw err; });
  }
  return dataPromise;
}
function normalize(j) {
  const d = j && typeof j === 'object' ? j : {};
  d.shop = d.shop || {};
  d.sections = Array.isArray(d.sections) ? d.sections : [];
  for (const sec of d.sections) {
    sec.items = Array.isArray(sec.items) ? sec.items : [];
    if (!Array.isArray(sec.sizes) || !sec.sizes.length) {
      const set = new Set();
      for (const it of sec.items) for (const k of Object.keys(it.prices || {})) set.add(k);
      sec.sizes = ['M', 'L'].filter(k => set.has(k));
      if (!sec.sizes.length) sec.sizes = [...set];
    }
    for (const it of sec.items) { it.prices = it.prices || {}; it.tags = Array.isArray(it.tags) ? it.tags : []; }
  }
  d.options = d.options || {};
  for (const k of ['ice', 'sugar', 'toppings']) d.options[k] = Array.isArray(d.options[k]) ? d.options[k] : [];
  d.legend = Array.isArray(d.legend) ? d.legend : [];
  d.phrases = Array.isArray(d.phrases) ? d.phrases : [];
  return d;
}

// ---------- skeleton ----------
function ensureRoot() {
  let root = document.getElementById('menu-root');
  if (!root) { root = document.createElement('div'); root.id = 'menu-root'; document.body.appendChild(root); }
  return root;
}

function prefButton(label, key, title) {
  const b = h('button', { type: 'button', class: 'ms-tbtn', 'aria-pressed': String(!!prefs[key]), title, onclick: () => {
    prefs[key] = !prefs[key];
    savePrefs();
    refresh();
  } }, label);
  b.dataset.pref = key;
  return b;
}

function buildSkeleton() {
  const root = ensureRoot();
  root.textContent = '';
  const overlay = h('div', { class: 'ms-overlay', hidden: true });
  const backdrop = h('div', { class: 'ms-backdrop', onclick: () => closeMenu() });
  const board = h('div', { class: 'ms-board', tabindex: '-1', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'ms-title' });

  // header
  const brand = h('div', { class: 'ms-brand' },
    logoSvg(),
    h('div', { class: 'ms-brand-text' },
      h('div', { class: 'ms-brand-en', id: 'ms-title' }, 'Milkshack'),
      ui.brandZh = h('div', { class: 'ms-brand-zh' })));

  const readingGroup = h('div', { class: 'ms-seg', role: 'group', 'aria-label': 'Reading aid' });
  for (const [val, label, title] of [['py', 'Pinyin', 'Show pinyin'], ['zy', '注音', 'Show Zhuyin (Bopomofo)'], ['off', 'Off', 'Hide readings (test yourself)']]) {
    const b = h('button', { type: 'button', class: 'ms-tbtn', title, 'aria-pressed': String(prefs.reading === val), onclick: () => {
      prefs.reading = val; savePrefs(); refresh();
    } }, label);
    b.dataset.reading = val;
    readingGroup.appendChild(b);
  }
  const toolbar = h('div', { class: 'ms-toolbar', role: 'toolbar', 'aria-label': 'Menu display options' },
    readingGroup,
    prefButton('Readings above text', 'ruby', 'Show readings above every word'),
    prefButton('Tone colors', 'tones', 'Color characters by tone'),
    prefButton('English names', 'english', 'Show English names under each drink'));
  ui.toolbar = toolbar;
  const closeBtn = h('button', { type: 'button', class: 'ms-close', 'aria-label': 'Close menu', title: 'Close (Esc)', onclick: () => closeMenu() }, '✕');
  const header = h('header', { class: 'ms-head' }, brand, toolbar, closeBtn);

  ui.scroll = h('div', { class: 'ms-scroll' });
  ui.ticket = h('section', { class: 'ms-ticket', 'aria-label': 'Your order' });
  ui.panel = h('aside', { class: 'ms-panel', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Customize drink', hidden: true });
  ui.modal = h('div', { class: 'ms-modal-wrap', hidden: true });
  ui.tip = h('div', { class: 'ms-tip', id: 'ms-tip', role: 'tooltip', hidden: true });
  ui.live = h('div', { class: 'ms-sr', 'aria-live': 'polite' });

  board.append(header, ui.scroll, ui.ticket, ui.panel, ui.modal, ui.live);
  overlay.append(backdrop, board, ui.tip);
  root.appendChild(overlay);
  ui.root = root; ui.overlay = overlay; ui.board = board;

  wireTooltip(overlay);
  ui.tip.addEventListener('pointerenter', () => clearTimeout(tipHideTimer));
  ui.tip.addEventListener('pointerleave', () => scheduleHideTip());
}

// ---------- board rendering ----------
function sizeHeadCells(sizes) {
  return h('span', { class: 'ms-sizes' }, ...['M', 'L'].filter(s => sizes.includes(s)).concat(sizes.filter(s => s !== 'M' && s !== 'L'))
    .map(s => h('span', { class: 'ms-pc' }, s)));
}
function orderedSizes(sizes) {
  return ['M', 'L'].filter(s => sizes.includes(s)).concat(sizes.filter(s => s !== 'M' && s !== 'L'));
}
const PRE_TAGS = ['recommended', 'new', 'coldOnly'];

function renderBoard() {
  const sc = ui.scroll;
  const keepTop = sc.scrollTop;
  sc.textContent = '';
  ui.brandZh.textContent = '';
  ui.brandZh.appendChild(words(data.shop.zh && data.shop.zh.length ? data.shop.zh : [mk('鮮奶小屋', 'xiān nǎi xiǎo wū', 'ㄒㄧㄢ ㄋㄞˇ ㄒㄧㄠˇ ㄨ', 'Fresh Milk Cottage')]));

  const cols = h('div', { class: 'ms-cols' });
  if (data.sizeNote && data.sizeNote.length) cols.appendChild(h('p', { class: 'ms-sizenote' }, words(data.sizeNote)));
  for (const sec of data.sections) {
    const sizes = orderedSizes(sec.sizes);
    const head = h('div', { class: 'ms-sec-head' },
      h('h2', { class: 'ms-sec-title' }, h('span', { class: 'ms-leaf', 'aria-hidden': 'true' }), h('span', null, words(sec.title || [T(sec.id || '')]))),
      sec.note && sec.note.length ? h('span', { class: 'ms-sec-note' }, words(sec.note)) : null,
      sizeHeadCells(sizes));
    const list = h('ul', { class: 'ms-items' });
    for (const it of sec.items) {
      const name = segsText(it.name) || it.nameEn || it.id;
      const pre = h('span', { class: 'ms-pre' }, ...it.tags.filter(t => PRE_TAGS.includes(t)).slice(0, 2).map(tagMark));
      const nameEl = h('span', { class: 'ms-name' }, words(it.name || [T(it.nameEn || it.id || '?')]));
      if (it.tags.includes('caffeineFree')) nameEl.appendChild(tagMark('caffeineFree'));
      if (it.variant && it.variant.length) nameEl.appendChild(h('span', { class: 'ms-variant' }, '(', words(it.variant), ')'));
      const priceBtn = h('button', { type: 'button', class: 'ms-prices', 'aria-label': `Order ${name}${it.nameEn ? ' (' + it.nameEn + ')' : ''}: ${sizes.filter(s => it.prices[s] != null).map(s => `${s} ${it.prices[s]} dollars`).join(', ')}` },
        ...sizes.map(s => h('span', { class: 'ms-pc' }, it.prices[s] != null ? String(it.prices[s]) : '\u00a0')));
      const li = h('li', { class: 'ms-item' },
        h('div', { class: 'ms-row' }, pre, nameEl, priceBtn),
        prefs.english && it.nameEn ? h('div', { class: 'ms-en' }, it.nameEn) : null);
      li.addEventListener('click', e => {
        if (e.defaultPrevented) return;
        openPanel(it, sec, priceBtn);
      });
      list.appendChild(li);
    }
    cols.appendChild(h('section', { class: 'ms-sec', 'aria-label': sec.titleEn || segsText(sec.title) },
      head, prefs.english && sec.titleEn ? h('div', { class: 'ms-en ms-en-sec' }, sec.titleEn) : null, list));
  }
  sc.appendChild(cols);
  sc.appendChild(renderStrip());
  sc.appendChild(renderPhrases());
  if (data.source) sc.appendChild(h('p', { class: 'ms-source' }, data.source));
  sc.scrollTop = keepTop;
}

function isHotOpt(o) {
  return ['warm', 'hot'].includes(o.id) || /[溫熱]/.test(segsText(o.label));
}
function iceLevel(o, i, arr) {
  const map = { normal: 1, less: .75, light: .5, little: .5, none: 0, no: 0 };
  if (o.id in map) return map[o.id];
  const cold = arr.filter(x => !isHotOpt(x));
  const idx = cold.indexOf(o);
  return idx < 0 ? 0 : 1 - idx / Math.max(1, cold.length - 1);
}
function sugarLevel(o, i, arr) { return 1 - i / Math.max(1, arr.length - 1); }

function renderStrip() {
  const o = data.options;
  const strip = h('div', { class: 'ms-strip' });
  if (o.ice.length) {
    strip.appendChild(h('div', { class: 'ms-strip-grp' },
      h('span', { class: 'ms-strip-label' }, words([G.bingliang])),
      ...o.ice.map((x, i, a) => h('span', { class: 'ms-lv' },
        cupIcon(isHotOpt(x) ? 0 : iceLevel(x, i, a), isHotOpt(x) ? (x.id === 'warm' || segsText(x.label).includes('溫') ? 'warm' : 'hot') : ''),
        h('span', { class: 'ms-lv-t' }, words(x.label))))));
  }
  if (o.sugar.length) {
    strip.appendChild(h('div', { class: 'ms-strip-grp' },
      h('span', { class: 'ms-strip-label' }, words([G.tangliang])),
      ...o.sugar.map((x, i, a) => h('span', { class: 'ms-lv' }, sugarIcon(sugarLevel(x, i, a)), h('span', { class: 'ms-lv-t' }, words(x.label))))));
  }
  const legend = data.legend.length ? data.legend : Object.keys(ICON_EN).map(t => ({ tag: t, label: [T(ICON_EN[t])], en: ICON_EN[t] }));
  strip.appendChild(h('div', { class: 'ms-strip-grp ms-legend' },
    ...legend.map(l => h('span', { class: 'ms-leg' }, icon(l.tag), words(l.label && l.label.length ? l.label : [T(l.en || l.tag)])))));
  if (o.toppings.length) {
    const byPrice = new Map();
    for (const t of o.toppings) { const p = Number(t.price) || 0; if (!byPrice.has(p)) byPrice.set(p, []); byPrice.get(p).push(t); }
    const tops = h('div', { class: 'ms-strip-grp ms-tops' });
    for (const [p, list] of [...byPrice.entries()].sort((a, b) => a[0] - b[0])) {
      const line = h('div', { class: 'ms-topline' },
        h('span', { class: 'ms-topprice' }, words([G.jialiao]), `${p}`, words([G.yuan])));
      list.forEach((t, i) => { if (i) line.appendChild(h('span', { class: 'ms-plain ms-slash' }, '/')); line.appendChild(words(t.label && t.label.length ? t.label : [T(t.en || t.id)])); });
      tops.appendChild(line);
    }
    strip.appendChild(tops);
  }
  return strip;
}

function renderPhrases() {
  const wrap = h('section', { class: 'ms-phrases' + (phrasesOpen ? ' is-open' : '') });
  const btn = h('button', { type: 'button', class: 'ms-phr-toggle', 'aria-expanded': String(phrasesOpen), 'aria-controls': 'ms-phr-list', onclick: () => {
    phrasesOpen = !phrasesOpen;
    const keep = ui.scroll.scrollTop;
    const fresh = renderPhrases();
    wrap.replaceWith(fresh);
    ui.scroll.scrollTop = keep;
    fresh.querySelector('.ms-phr-toggle').focus();
  } },
  h('span', { class: 'ms-chev', 'aria-hidden': 'true' }, phrasesOpen ? '▾' : '▸'),
  ' ', words([G.shiyong, G.juzi], { focusable: false }), ' ', h('span', { class: 'ms-en-inline' }, 'Useful phrases'));
  wrap.appendChild(h('h3', { class: 'ms-phr-h' }, btn));
  const list = h('ul', { class: 'ms-phr-list', id: 'ms-phr-list', hidden: !phrasesOpen });
  for (const p of data.phrases) {
    list.appendChild(h('li', null, h('span', { class: 'ms-phr-zh' }, words(p.zh || [])), h('span', { class: 'ms-phr-en' }, p.en || '')));
  }
  if (!data.phrases.length) list.appendChild(h('li', { class: 'ms-muted' }, 'No phrases yet.'));
  wrap.appendChild(list);
  return wrap;
}

// ---------- order panel ----------
function sizeSeg(s) { return s === 'L' ? G.sizeL : s === 'M' ? G.sizeM : T(s); }

function openPanel(item, section, opener) {
  hideTip();
  const sizes = orderedSizes(section.sizes).filter(s => item.prices[s] != null);
  const avail = sizes.length ? sizes : Object.keys(item.prices);
  panelState = {
    item, section, opener: opener || null,
    size: avail.length === 1 ? avail[0] : null,
    sugar: null, ice: null, toppings: new Set(), qty: 1,
  };
  renderPanel();
  ui.panel.hidden = false;
  ui.board.classList.add('has-panel');
  requestAnimationFrame(() => {
    ui.panel.classList.add('is-in');
    const f = ui.panel.querySelector('.ms-panel-close');
    if (f) f.focus();
  });
}
function closePanel(restore = true) {
  if (!panelState) return;
  const opener = panelState.opener;
  panelState = null;
  ui.panel.classList.remove('is-in');
  ui.board.classList.remove('has-panel');
  ui.panel.hidden = true;
  ui.panel.textContent = '';
  if (restore && opener && opener.isConnected) opener.focus();
}
function unitPrice(ps) {
  if (!ps || !ps.size) return 0;
  let p = Number(ps.item.prices[ps.size]) || 0;
  for (const id of ps.toppings) {
    const t = data.options.toppings.find(x => x.id === id);
    if (t) p += Number(t.price) || 0;
  }
  return p;
}

function chip(labelSegs, en, pressed, disabled, onClick, extraLabel) {
  const b = h('button', { type: 'button', class: 'ms-chip', 'aria-pressed': String(!!pressed), disabled: disabled || null,
    title: disabled ? `${en || ''} — not available for cold-only drinks` : (en || null), onclick: onClick },
    h('span', { class: 'ms-chip-zh' }, words(labelSegs, { focusable: false })),
    extraLabel ? h('span', { class: 'ms-chip-x' }, extraLabel) : null);
  b.setAttribute('aria-label', `${segsText(labelSegs)}${en ? ', ' + en : ''}${extraLabel ? ', ' + extraLabel : ''}`);
  return b;
}

function renderPanel() {
  const ps = panelState;
  if (!ps) return;
  const { item, section } = ps;
  const p = ui.panel;
  const focusedKey = document.activeElement && p.contains(document.activeElement) ? document.activeElement.dataset.k : null;
  p.textContent = '';
  const cold = item.tags.includes('coldOnly');

  const top = h('div', { class: 'ms-panel-top' },
    h('div', { class: 'ms-panel-tags' }, ...item.tags.map(t => h('span', { class: 'ms-tagpill' }, icon(t, 13), ICON_EN[t] || t))),
    h('button', { type: 'button', class: 'ms-panel-close', 'aria-label': 'Close drink options', onclick: () => closePanel() }, '✕'));
  const title = h('h2', { class: 'ms-panel-name' }, words(item.name || [T(item.nameEn || item.id)]));
  const variant = item.variant && item.variant.length ? h('p', { class: 'ms-variant ms-panel-variant' }, '(', words(item.variant), ')') : null;
  const en = h('p', { class: 'ms-panel-en' }, prefs.english && item.nameEn ? h('strong', null, item.nameEn + '. ') : null, item.descEn || '');
  const sectionLine = h('p', { class: 'ms-panel-sec' }, words(section.title || []), section.titleEn ? h('span', { class: 'ms-en-inline' }, ' · ' + section.titleEn) : null);

  const body = h('div', { class: 'ms-panel-body' }, top, sectionLine, title, variant, en);

  const group = (labelSeg, en2, ...kids) => h('div', { class: 'ms-group', role: 'group', 'aria-label': en2 },
    h('div', { class: 'ms-group-h' }, words([labelSeg]), h('span', { class: 'ms-en-inline' }, en2)), h('div', { class: 'ms-chips' }, ...kids));

  const sizes = orderedSizes(section.sizes).filter(s => item.prices[s] != null);
  const sizeList = sizes.length ? sizes : Object.keys(item.prices);
  const set = (k, v) => () => { ps[k] = v; renderPanel(); };
  body.appendChild(group(G.daxiao, 'Size', ...sizeList.map(s => {
    const c = chip([sizeSeg(s)], `${s === 'L' ? 'large' : s === 'M' ? 'medium' : s}`, ps.size === s, false, set('size', s), `${s} · NT$${item.prices[s]}`);
    c.dataset.k = 'size-' + s; return c;
  })));
  if (data.options.sugar.length) body.appendChild(group(G.tiandu, 'Sugar', ...data.options.sugar.map(o => {
    const c = chip(o.label || [T(o.id)], o.en, ps.sugar === o.id, false, set('sugar', o.id)); c.dataset.k = 'sugar-' + o.id; return c;
  })));
  if (data.options.ice.length) body.appendChild(group(G.bingliang, cold ? 'Ice (cold only)' : 'Ice / temperature', ...data.options.ice.map(o => {
    const dis = cold && isHotOpt(o);
    const c = chip(o.label || [T(o.id)], o.en, ps.ice === o.id, dis, set('ice', o.id)); c.dataset.k = 'ice-' + o.id; return c;
  })));
  if (data.options.toppings.length) {
    const tops = h('div', { class: 'ms-group', role: 'group', 'aria-label': 'Toppings' },
      h('div', { class: 'ms-group-h' }, words([G.jialiao]), h('span', { class: 'ms-en-inline' }, 'Toppings')));
    const grid = h('div', { class: 'ms-tops-grid' });
    for (const t of data.options.toppings) {
      const id = `ms-top-${t.id}`;
      const cb = h('input', { type: 'checkbox', id, class: 'ms-cb' });
      cb.checked = ps.toppings.has(t.id);
      cb.dataset.k = 'top-' + t.id;
      cb.addEventListener('change', () => { cb.checked ? ps.toppings.add(t.id) : ps.toppings.delete(t.id); renderPanel(); });
      cb.setAttribute('aria-label', `${segsText(t.label)}, ${t.en || ''}, plus ${t.price} dollars`);
      grid.appendChild(h('label', { class: 'ms-top', for: id }, cb, h('span', { class: 'ms-top-zh' }, words(t.label || [T(t.id)], { focusable: false })), h('span', { class: 'ms-top-p' }, `+${t.price}`)));
    }
    tops.appendChild(grid);
    body.appendChild(tops);
  }
  const qty = h('div', { class: 'ms-group' },
    h('div', { class: 'ms-group-h' }, words([G.shuliang]), h('span', { class: 'ms-en-inline' }, 'Quantity')),
    h('div', { class: 'ms-stepper', role: 'group', 'aria-label': 'Quantity' },
      h('button', { type: 'button', class: 'ms-step', 'aria-label': 'One fewer', 'data-k': 'qminus', disabled: ps.qty <= 1 || null, onclick: () => { ps.qty = Math.max(1, ps.qty - 1); renderPanel(); } }, '−'),
      h('output', { class: 'ms-qty', 'aria-live': 'polite' }, String(ps.qty)),
      h('button', { type: 'button', class: 'ms-step', 'aria-label': 'One more', 'data-k': 'qplus', disabled: ps.qty >= 20 || null, onclick: () => { ps.qty = Math.min(20, ps.qty + 1); renderPanel(); } }, '+')));
  body.appendChild(qty);
  p.appendChild(body);

  const missing = [];
  if (!ps.size) missing.push('size');
  if (data.options.sugar.length && !ps.sugar) missing.push('sugar');
  if (data.options.ice.length && !ps.ice) missing.push('ice');
  const total = unitPrice(ps) * ps.qty;
  const add = h('button', { type: 'button', class: 'ms-add', 'data-k': 'add', disabled: missing.length ? true : null, onclick: () => addToOrder() },
    h('span', null, '加入訂單 Add to order'), h('span', { class: 'ms-add-p' }, ps.size ? `NT$${total}` : ''));
  const foot = h('div', { class: 'ms-panel-foot' },
    missing.length ? h('p', { class: 'ms-hint' }, `Choose ${missing.join(', ')} first`) : null, add);
  p.appendChild(foot);
  if (focusedKey) {
    const el = p.querySelector(`[data-k="${CSS.escape(focusedKey)}"]`);
    if (el && !el.disabled) el.focus(); else if (focusedKey === 'qminus' || focusedKey === 'qplus') p.querySelector('.ms-qty')?.previousElementSibling?.focus();
  }
}

function addToOrder() {
  const ps = panelState;
  if (!ps || !ps.size) return;
  const sugar = data.options.sugar.find(o => o.id === ps.sugar) || null;
  const ice = data.options.ice.find(o => o.id === ps.ice) || null;
  const tops = data.options.toppings.filter(t => ps.toppings.has(t.id));
  const key = [ps.item.id, ps.size, ps.sugar, ps.ice, [...ps.toppings].sort().join('+')].join('|');
  const existing = order.find(l => l.key === key);
  if (existing) existing.qty = Math.min(99, existing.qty + ps.qty);
  else order.push({ key, item: ps.item, section: ps.section, size: ps.size, sugar, ice, toppings: tops, qty: ps.qty, unit: unitPrice(ps) });
  ui.live.textContent = `Added ${segsText(ps.item.name)} to your order.`;
  ticketOpen = true;
  closePanel();
  renderTicket();
  const t = ui.ticket;
  t.classList.remove('ms-flash'); void t.offsetWidth; t.classList.add('ms-flash');
}

// ---------- ticket ----------
function iceSegs(ice) {
  if (!ice) return [];
  if (ice.id === 'normal' || segsText(ice.label) === '正常') return [G.normalIce];
  return ice.label || [T(ice.id)];
}
function renderTicket() {
  const t = ui.ticket;
  t.textContent = '';
  const count = order.reduce((a, l) => a + l.qty, 0);
  const total = order.reduce((a, l) => a + l.unit * l.qty, 0);
  t.classList.toggle('is-empty', !order.length);
  t.classList.toggle('is-collapsed', !ticketOpen);
  const head = h('div', { class: 'ms-ticket-h' },
    h('span', { class: 'ms-ticket-title' }, words([G.dingdan]), ' Order'),
    h('span', { class: 'ms-ticket-sum' }, count ? `${count} · NT$${total}` : ''),
    h('button', { type: 'button', class: 'ms-ticket-tg', 'aria-expanded': String(ticketOpen), 'aria-label': ticketOpen ? 'Collapse order' : 'Expand order', onclick: () => { ticketOpen = !ticketOpen; renderTicket(); t.querySelector('.ms-ticket-tg').focus(); } }, ticketOpen ? '▾' : '▴'));
  t.appendChild(head);
  if (!ticketOpen) return;
  if (!order.length) {
    t.appendChild(h('p', { class: 'ms-ticket-empty' }, 'Tap a drink to start your order.'));
    return;
  }
  const ul = h('ul', { class: 'ms-ticket-list' });
  order.forEach((l, idx) => {
    const line = h('span', { class: 'ms-tl-text' },
      words(l.item.name || [T(l.item.nameEn || '')]), ` ${l.size}`,
      h('span', { class: 'ms-dot' }, ' · '), words([...(l.sugar ? l.sugar.label || [] : []), ...iceSegs(l.ice)]));
    if (l.toppings.length) {
      line.appendChild(h('span', { class: 'ms-dot' }, ' · '));
      l.toppings.forEach((tp, i) => { line.appendChild(document.createTextNode(i ? '、' : '+')); line.appendChild(words(tp.label || [T(tp.id)])); });
    }
    ul.appendChild(h('li', { class: 'ms-tl' }, line,
      h('span', { class: 'ms-tl-q' }, `×${l.qty}`),
      h('span', { class: 'ms-tl-p' }, `NT$${l.unit * l.qty}`),
      h('button', { type: 'button', class: 'ms-tl-x', 'aria-label': `Remove ${segsText(l.item.name)}`, onclick: () => {
        order.splice(idx, 1); renderTicket();
        ui.live.textContent = 'Removed from order.';
        const next = ui.ticket.querySelector('.ms-tl-x') || ui.ticket.querySelector('.ms-ticket-tg');
        if (next) next.focus();
      } }, '✕')));
  });
  t.appendChild(ul);
  t.appendChild(h('div', { class: 'ms-ticket-total' }, words([G.yigong]), h('span', null, ` NT$${total}`)));
  t.appendChild(h('button', { type: 'button', class: 'ms-send', onclick: () => openSubmit() }, '送出 Order'));
}

// ---------- submit placeholder ----------
function buildSentence() {
  const segs = [G.woyao];
  const en = [];
  order.forEach((l, i) => {
    if (i) segs.push(T('，'), G.haiyou);
    segs.push(cupsSeg(l.qty));
    if (l.size === 'L') segs.push(G.big); else if (l.size === 'M') segs.push(G.mid);
    segs.push(...(l.item.name || [T(l.item.nameEn || '')]));
    const opt = [...(l.sugar ? l.sugar.label || [] : []), ...iceSegs(l.ice)];
    if (opt.length) segs.push(T('，'), ...opt);
    if (l.toppings.length) {
      segs.push(T('，'), G.jia);
      l.toppings.forEach((tp, j) => { if (j) segs.push(T('、')); segs.push(...(tp.label || [T(tp.id)])); });
    }
    const sz = l.size === 'L' ? 'large' : l.size === 'M' ? 'medium' : l.size;
    let e = `${l.qty === 1 ? 'one' : l.qty} ${sz} ${l.item.nameEn || segsText(l.item.name)}`;
    const oe = [l.sugar && l.sugar.en, l.ice && l.ice.en].filter(Boolean).join(', ');
    if (oe) e += `, ${oe}`;
    if (l.toppings.length) e += `, with ${l.toppings.map(t => t.en || segsText(t.label)).join(' and ')}`;
    en.push(e);
  });
  segs.push(T('。'));
  return { segs, en: `I'd like ${en.join('; and ')}.` };
}
function openSubmit() {
  if (!order.length) return;
  const { segs, en } = buildSentence();
  const m = ui.modal;
  m.textContent = '';
  const ok = h('button', { type: 'button', class: 'ms-add ms-ok', onclick: () => closeSubmit() }, '好 OK');
  const dlg = h('div', { class: 'ms-modal', role: 'alertdialog', 'aria-modal': 'true', 'aria-labelledby': 'ms-modal-h', 'aria-describedby': 'ms-modal-d' },
    h('div', { class: 'ms-modal-logo' }, logoSvg(40)),
    h('h2', { id: 'ms-modal-h' }, 'Next step: the shopkeeper will ask you questions in Chinese!'),
    h('p', { id: 'ms-modal-d', class: 'ms-muted' }, 'Here is your order, read back in Chinese. Hover or tap each word:'),
    h('p', { class: 'ms-sentence' }, words(segs)),
    h('p', { class: 'ms-sentence-en' }, en),
    h('p', { class: 'ms-ticket-total' }, words([G.yigong]), ` NT$${order.reduce((a, l) => a + l.unit * l.qty, 0)}`),
    ok);
  m.appendChild(dlg);
  m.hidden = false;
  ok.focus();
}
function closeSubmit() {
  ui.modal.hidden = true;
  ui.modal.textContent = '';
  const s = ui.ticket.querySelector('.ms-send');
  if (s) s.focus();
}

// ---------- tooltip ----------
let tipFor = null;
let tipHideTimer = 0;
let lastPointer = 'mouse';
let tipAtDown = null;

function showTip(wordEl) {
  const seg = segOf.get(wordEl);
  if (!seg) return;
  clearTimeout(tipHideTimer);
  if (tipFor === wordEl && !ui.tip.hidden) return;
  tipFor = wordEl;
  const tip = ui.tip;
  tip.textContent = '';
  const cs = charsOf(seg);
  const big = h('div', { class: 'ms-tip-word', lang: 'zh-Hant-TW' });
  for (const c of cs) big.appendChild(h('span', { class: toneClass(c.tone).trim() || null }, c.c));
  tip.appendChild(big);
  const r = reading(seg);
  if (r) tip.appendChild(h('div', { class: 'ms-tip-read' + (prefs.reading === 'zy' ? ' is-zy' : '') }, r));
  else if (prefs.reading === 'off') tip.appendChild(h('div', { class: 'ms-tip-read ms-muted' }, '(readings hidden)'));
  if (seg.en) tip.appendChild(h('div', { class: 'ms-tip-en' }, seg.en));
  const han = cs.filter(c => HAN_RE.test(c.c));
  const hasInfo = han.some(c => c.en || reading(c));
  if (han.length > 1 || (han.length === 1 && han[0].en && han[0].en !== seg.en)) {
    if (hasInfo) {
      const row = h('div', { class: 'ms-tip-chars' });
      for (const c of han) {
        row.appendChild(h('div', { class: 'ms-tip-ch' },
          h('span', { class: 'ms-tip-c' + toneClass(c.tone), lang: 'zh-Hant-TW' }, c.c),
          reading(c) ? h('span', { class: 'ms-tip-cr' }, reading(c)) : null,
          c.en ? h('span', { class: 'ms-tip-ce' }, c.en) : null));
      }
      tip.appendChild(row);
    }
  }
  tip.hidden = false;
  positionTip(wordEl);
}
function positionTip(el) {
  const tip = ui.tip;
  const r = el.getBoundingClientRect();
  tip.style.left = '0px'; tip.style.top = '0px';
  const tw = tip.offsetWidth, th = tip.offsetHeight;
  const vw = window.innerWidth, vh = window.innerHeight;
  let x = r.left + r.width / 2 - tw / 2;
  x = Math.max(8, Math.min(vw - tw - 8, x));
  let y = r.bottom + 8;
  let below = true;
  if (y + th > vh - 8) { y = r.top - th - 8; below = false; }
  if (y < 8) y = 8;
  tip.style.left = `${Math.round(x)}px`;
  tip.style.top = `${Math.round(y)}px`;
  tip.classList.toggle('is-above', !below);
}
function hideTip() {
  clearTimeout(tipHideTimer);
  tipFor = null;
  if (ui.tip) ui.tip.hidden = true;
}
function scheduleHideTip() {
  clearTimeout(tipHideTimer);
  tipHideTimer = setTimeout(hideTip, 160);
}
function wireTooltip(overlay) {
  overlay.addEventListener('pointerdown', e => {
    lastPointer = e.pointerType || 'mouse';
    tipAtDown = ui.tip.hidden ? null : tipFor;
  }, true);
  overlay.addEventListener('pointerover', e => {
    if (e.pointerType === 'touch') return;
    const w = e.target.closest && e.target.closest('.ms-w');
    if (w && overlay.contains(w)) showTip(w);
  });
  overlay.addEventListener('pointerout', e => {
    if (e.pointerType === 'touch') return;
    const w = e.target.closest && e.target.closest('.ms-w');
    if (w && !(e.relatedTarget && (w.contains(e.relatedTarget) || ui.tip.contains(e.relatedTarget)))) scheduleHideTip();
  });
  overlay.addEventListener('focusin', e => {
    const t = e.target;
    if (t.classList && t.classList.contains('ms-w')) { showTip(t); return; }
    if (t.matches && t.matches('.ms-chip, .ms-cb')) {
      const host = t.matches('.ms-cb') ? t.closest('label') : t;
      const w = host && host.querySelector('.ms-w');
      if (w && t.matches(':focus-visible')) showTip(w); else hideTip();
      return;
    }
    hideTip();
  });
  overlay.addEventListener('focusout', e => {
    if (!e.relatedTarget || !ui.tip.contains(e.relatedTarget)) {
      if (tipFor && (e.target === tipFor || e.target.contains(tipFor))) scheduleHideTip();
    }
  });
  // touch: first tap on a word shows its gloss; second tap passes through
  overlay.addEventListener('click', e => {
    const w = e.target.closest && e.target.closest('.ms-w');
    if (!w) {
      if (lastPointer === 'touch' && !ui.tip.contains(e.target)) hideTip();
      return;
    }
    if (lastPointer !== 'touch') return;
    const inControl = w.closest('button, label');
    if (tipAtDown === w) { if (!inControl) hideTip(); return; }
    showTip(w);
    if (!inControl) e.preventDefault();
  }, true);
  window.addEventListener('resize', () => { if (tipFor && tipFor.isConnected && !ui.tip.hidden) positionTip(tipFor); });
  overlay.addEventListener('scroll', () => hideTip(), true);
}

// ---------- open / close ----------
function refresh() {
  if (!ui.toolbar) return;
  for (const b of ui.toolbar.querySelectorAll('[data-pref]')) b.setAttribute('aria-pressed', String(!!prefs[b.dataset.pref]));
  for (const b of ui.toolbar.querySelectorAll('[data-reading]')) b.setAttribute('aria-pressed', String(prefs.reading === b.dataset.reading));
  const rubyBtn = ui.toolbar.querySelector('[data-pref="ruby"]');
  if (rubyBtn) rubyBtn.disabled = prefs.reading === 'off';
  ui.board.classList.toggle('is-ruby', prefs.ruby && prefs.reading !== 'off');
  ui.board.classList.toggle('is-zy', prefs.reading === 'zy');
  hideTip();
  if (!data) return;
  renderBoard();
  renderTicket();
  if (panelState) renderPanel();
  if (!ui.modal.hidden && order.length) openSubmit();
}

async function openMenu() {
  if (!ui.overlay) buildSkeleton();
  if (isOpen) return;
  isOpen = true;
  lastFocus = document.activeElement;
  try { if (document.pointerLockElement) document.exitPointerLock(); } catch (e) { /* ignore */ }
  ui.overlay.hidden = false;
  document.documentElement.classList.add('ms-menu-open');
  requestAnimationFrame(() => ui.overlay.classList.add('is-in'));
  window.dispatchEvent(new CustomEvent('milkshack:menu-state', { detail: { open: true } }));
  if (!data) {
    ui.scroll.textContent = '';
    ui.scroll.appendChild(h('p', { class: 'ms-loading' }, '載入中… Loading menu…'));
  }
  ui.board.focus({ preventScroll: true });
  try {
    await loadData();
    if (!isOpen) return;
    refresh();
  } catch (err) {
    console.error('[menu-ui] could not load menu:', err);
    ui.scroll.textContent = '';
    ui.scroll.appendChild(h('div', { class: 'ms-loading' },
      h('p', null, 'Sorry — the menu could not be loaded.'),
      h('button', { type: 'button', class: 'ms-tbtn', onclick: () => { isOpen = false; ui.overlay.hidden = true; openMenu(); } }, 'Try again')));
  }
}
function closeMenu() {
  if (!isOpen) return;
  hideTip();
  closePanel(false);
  if (!ui.modal.hidden) { ui.modal.hidden = true; ui.modal.textContent = ''; }
  isOpen = false;
  ui.overlay.classList.remove('is-in');
  ui.overlay.hidden = true;
  document.documentElement.classList.remove('ms-menu-open');
  window.dispatchEvent(new CustomEvent('milkshack:menu-state', { detail: { open: false } }));
  if (lastFocus && lastFocus.isConnected && typeof lastFocus.focus === 'function') {
    try { lastFocus.focus({ preventScroll: true }); } catch (e) { /* ignore */ }
  }
}

// ---------- keyboard: Esc, focus trap, and shield the game ----------
function activeLayer() {
  if (!ui.modal.hidden) return ui.modal;
  if (panelState && !ui.panel.hidden) return ui.panel;
  return ui.board;
}
function focusables(container) {
  return [...container.querySelectorAll('button, [href], input, select, textarea, [tabindex]:not([tabindex="-1"])')]
    .filter(el => !el.disabled && !el.closest('[hidden]') && el.getClientRects().length > 0 &&
      (container !== ui.board || (!ui.panel.contains(el) && !ui.modal.contains(el))));
}
function onKey(e) {
  if (!isOpen) return;
  if (e.type === 'keydown') {
    if (e.key === 'Escape') {
      e.preventDefault();
      if (!ui.tip.hidden && tipFor) hideTip();
      else if (!ui.modal.hidden) closeSubmit();
      else if (panelState) closePanel();
      else closeMenu();
    } else if (e.key === 'Tab') {
      const layer = activeLayer();
      const f = focusables(layer);
      if (f.length) {
        const i = f.indexOf(document.activeElement);
        let next;
        if (i === -1) next = e.shiftKey ? f[f.length - 1] : f[0];
        else if (e.shiftKey && i === 0) next = f[f.length - 1];
        else if (!e.shiftKey && i === f.length - 1) next = f[0];
        if (next) { e.preventDefault(); next.focus(); }
      } else e.preventDefault();
    } else if ((e.key === 'Enter' || e.key === ' ') && e.target.classList && e.target.classList.contains('ms-w')) {
      // Enter on a word in an item row opens that item; Space toggles the gloss.
      const li = e.target.closest('.ms-item');
      e.preventDefault();
      if (e.key === 'Enter' && li) li.querySelector('.ms-prices')?.click();
      else if (tipFor === e.target && !ui.tip.hidden) hideTip(); else showTip(e.target);
    }
  }
  // Keep the game from seeing keys while the menu is open.
  e.stopImmediatePropagation();
}
window.addEventListener('keydown', onKey, true);
window.addEventListener('keyup', onKey, true);
window.addEventListener('keypress', onKey, true);
document.addEventListener('focusin', e => {
  if (!isOpen || !ui.overlay) return;
  if (!ui.overlay.contains(e.target)) {
    const f = focusables(activeLayer());
    if (f.length) f[0].focus();
  }
});

window.addEventListener('milkshack:open-menu', () => { openMenu(); });
window.addEventListener('milkshack:close-menu', () => { closeMenu(); });

export { openMenu, closeMenu };
