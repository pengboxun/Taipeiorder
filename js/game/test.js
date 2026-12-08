// Taipei Order — 城南華語中心 learning center: tier tests (lock readings, upgrade license) + free practice.

import { h, render, S, P, NU, newView, segsText, charInfos, isHan, tierOf, dictEntry, hideCard } from './gloss.js';
import { D, restaurant } from './data.js';
import { log } from './log.js';
import { state, charStat, addMoney, changed, licenseInfo, TEST_FEE, LICENSES, save } from './state.js';
import { eligibleRestaurants, generateOrder, makeBags, lineSegs, lineEn } from './orders.js';
import { floorOf } from './deliver.js';
import { appIcon } from './deliver.js';

const rnd = n => Math.floor(Math.random() * n);
const pick = a => a[rnd(a.length)];
const shuffle = a => { for (let i = a.length - 1; i > 0; i--) { const j = rnd(i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };

// ---------- eligibility ----------
export function tierProgress(t) {
  const chars = t.chars;
  const ready = chars.filter(c => (state.chars[c] && state.chars[c].seen >= 2)).length;
  const seen = chars.filter(c => (state.chars[c] && state.chars[c].seen > 0)).length;
  const passed = state.passedTiers.includes(t.id);
  return { total: chars.length, ready, seen, pct: chars.length ? ready / chars.length : 0, eligible: chars.length > 0 && ready / chars.length >= 0.75, passed };
}

function charSeg(c) {
  const d = dictEntry(c) || {};
  return { w: c, py: d.py, zy: d.zy, en: d.en, chars: [{ c, py: d.py, zy: d.zy, tone: d.tone, en: d.en }] };
}
const shortEn = en => String(en || '').split(/[;(]/)[0].trim() || String(en || '');

// collect glossed words from the game data that contain chars of this tier
function wordsForTier(t) {
  const set = new Set(t.chars);
  const out = new Map();
  const add = s => {
    if (!s || !s.en || !s.w) return;
    const han = [...s.w].filter(isHan);
    if (han.length < 2 || han.length > 5) return;
    if (!han.some(c => set.has(c))) return;
    if (!out.has(s.w)) out.set(s.w, s);
  };
  for (const c of t.chars) for (const ex of ((dictEntry(c) || {}).examples || [])) (Array.isArray(ex) ? ex : [ex]).forEach(add);
  for (const r of D.restaurants) { r.name.forEach(add); r.items.forEach(i => i.name.forEach(add)); }
  for (const a of D.addresses) a.segs.forEach(add);
  for (const n of D.notes) n.segs.forEach(add);
  for (const e of D.map.edges) e.street.forEach(add);
  return [...out.values()];
}

// ---------- item generation ----------
export function buildItems(t, count = 18) {
  const chars = shuffle(t.chars.filter(c => dictEntry(c)));
  const items = [];
  const words = shuffle(wordsForTier(t));
  const special = t.id === 1 ? 3 : 2;
  const nWord = Math.min(words.length, Math.round((count - special) * 0.25));
  const nChar = count - special - nWord;
  const pool = t.chars.filter(c => dictEntry(c));
  for (let i = 0; i < nChar && chars.length; i++) {
    const c = chars[i % chars.length];
    const d = dictEntry(c);
    const kind = i % 2 === 0 ? 'char_reading' : 'meaning_char';
    if (kind === 'char_reading') {
      const label = x => `${dictEntry(x).py || ''} · ${shortEn(dictEntry(x).en)}`;
      const others = shuffle(pool.filter(x => x !== c && dictEntry(x).py !== d.py && shortEn(dictEntry(x).en) !== shortEn(d.en))).slice(0, 3);
      items.push({ id: `t${t.id}-r-${c}`, type: 'char_reading', char: c, prompt: [charSeg(c)], q: 'Reading and meaning?', qZh: [S('讀音'), P(' + '), S('意思')],
        options: shuffle([c, ...others].map(x => ({ id: x, text: label(x) }))), answer: c });
    } else {
      const others = shuffle(pool.filter(x => x !== c && shortEn(dictEntry(x).en) !== shortEn(d.en))).slice(0, 3);
      items.push({ id: `t${t.id}-m-${c}`, type: 'meaning_char', char: c, promptEn: shortEn(d.en), q: 'Which character means this?',
        options: shuffle([c, ...others].map(x => ({ id: x, zh: x }))), answer: c });
    }
  }
  for (let i = 0; i < nWord; i++) {
    const w = words[i];
    const others = shuffle(words.filter(x => x !== w && shortEn(x.en) !== shortEn(w.en))).slice(0, 3);
    if (others.length < 3) continue;
    const mainChar = [...w.w].find(c => t.chars.includes(c));
    items.push({ id: `t${t.id}-w-${w.w}`, type: 'word_meaning', char: mainChar, word: w.w, prompt: [w], q: 'What does this word mean?', qZh: [S('意思')],
      options: shuffle([w, ...others].map(x => ({ id: x.w, text: shortEn(x.en) }))), answer: w.w });
  }
  items.push(...readingItems(t, special));
  // top up with more char items if data was thin
  let k = 0;
  while (items.length < Math.min(count, 15) && pool.length >= 4 && k < 40) {
    const c = pool[k++ % pool.length];
    if (items.some(x => x.id === `t${t.id}-r2-${c}`)) continue;
    const others = shuffle(pool.filter(x => x !== c)).slice(0, 3);
    items.push({ id: `t${t.id}-r2-${c}`, type: 'char_reading', char: c, prompt: [charSeg(c)], q: 'Reading and meaning?', qZh: [S('讀音'), P(' + '), S('意思')],
      options: shuffle([c, ...others].map(x => ({ id: x, text: `${dictEntry(x).py} · ${shortEn(dictEntry(x).en)}` }))), answer: c });
  }
  const fixed = items.filter(i => i.type === 'address' || i.type === 'slip');
  const rest = shuffle(items.filter(i => !(i.type === 'address' || i.type === 'slip')));
  // spread the address/slip items through the test
  const out = rest.slice(0, Math.max(0, Math.min(20, count) - fixed.length));
  fixed.forEach((f, i) => out.splice(Math.min(out.length, Math.round((i + 1) * out.length / (fixed.length + 1))), 0, f));
  return out;
}

function readingItems(t, n) {
  const out = [];
  const addrs = shuffle(D.addresses.slice());
  // address items: which floor / which number
  for (let i = 0; i < n && addrs.length; i++) {
    const a = addrs[i % addrs.length];
    if (i % 2 === 0 || t.id !== 1) {
      if (t.id !== 1 && i > 0) break;
      const f = floorOf(a.floor);
      const opts = new Set([f.id]);
      while (opts.size < 4) opts.add(String(1 + rnd(7)));
      out.push({ id: `t${t.id}-addr-floor-${a.id}`, type: 'address', char: '樓', prompt: a.segs, q: 'Which floor do you deliver to?', qZh: [S('幾樓'), P('？')],
        options: shuffle([...opts].map(x => ({ id: x, zh: segsText(floorOf(x).segs) }))), answer: f.id });
    } else {
      const opts = new Set([String(a.number)]);
      for (const d of shuffle(a.doorsInAlley.slice())) { if (opts.size >= 4) break; opts.add(String(d)); }
      while (opts.size < 4) opts.add(String(1 + rnd(60)));
      out.push({ id: `t${t.id}-addr-no-${a.id}`, type: 'address', char: '號', prompt: a.segs, q: 'Which door number?', qZh: [S('幾號'), P('？')],
        options: shuffle([...opts].map(x => ({ id: x, zh: `${x}號` }))), answer: String(a.number) });
    }
  }
  // slip item: which English line matches the printed slip
  const rs = eligibleRestaurants().length ? eligibleRestaurants() : D.restaurants;
  const tierSet = new Set(t.chars);
  for (let tries = 0; tries < 12 && out.length < n; tries++) {
    const r = pick(rs);
    if (!r) break;
    const o = generateOrder(r);
    const line = o.lines[0];
    const txt = segsText(lineSegs(line, r));
    if (![...txt].some(c => tierSet.has(c))) continue;
    const bags = makeBags({ ...o, lines: [line], showCustomer: false, orderOpts: {} });
    const ens = new Map();
    for (const b of bags) { const e = lineEn(b.lines[0], r); if (!ens.has(e)) ens.set(e, b.correct); }
    if (ens.size < 3) continue;
    const correctEn = lineEn(line, r);
    const opts = [correctEn, ...shuffle([...ens.keys()].filter(e => e !== correctEn)).slice(0, 3)];
    out.push({ id: `t${t.id}-slip-${o.id}`, type: 'slip', char: [...txt].find(c => tierSet.has(c)), prompt: lineSegs(line, r), q: 'What does this slip line say?', qZh: [S('訂單')],
      options: shuffle(opts.map(e => ({ id: e, text: e }))), answer: correctEn });
  }
  return out;
}

// ---------- UI ----------
export function openCenter(app) {
  const ctx = newView('learning-center');
  const el = h('div', { class: 'tg-screen tg-lcenter', role: 'dialog', 'aria-label': 'Learning center' });
  const close = app.overlay(el);
  const draw = () => {
    el.textContent = '';
    const lic = licenseInfo();
    const list = h('div', { class: 'tg-lc-tiers' });
    for (const t of D.chars.tiers) {
      const p = tierProgress(t);
      const status = p.passed ? 'is-passed' : p.eligible ? 'is-ready' : '';
      const take = h('button', { type: 'button', class: 'tg-btn tg-btn-primary', disabled: (!p.eligible || p.passed || state.money < TEST_FEE) ? true : null },
        render([S('考試')], { ctx, focusable: false }), ` Test NT$${TEST_FEE}`);
      const prac = h('button', { type: 'button', class: 'tg-btn' }, render([S('練習')], { ctx, focusable: false }), ' Practice (free)');
      take.dataset.tier = t.id; prac.dataset.tier = t.id;
      take.addEventListener('click', () => start(t, false));
      prac.addEventListener('click', () => start(t, true));
      list.appendChild(h('div', { class: `tg-lc-tier ${status}` },
        h('div', { class: 'tg-lc-tier-h' },
          h('span', { class: 'tg-lc-tier-no' }, `T${t.id}`),
          h('span', { class: 'tg-lc-tier-name' }, render(t.name, { ctx }), h('span', { class: 'tg-en' }, ` ${t.nameEn}`)),
          h('span', { class: 'tg-lc-tier-st' }, p.passed ? '已通過 passed' : p.eligible ? 'Ready' : `${Math.round(p.pct * 100)}% / 75%`)),
        h('div', { class: 'tg-progress' }, h('div', { class: 'tg-progress-fill', style: { width: `${Math.round(p.pct * 100)}%` } }), h('div', { class: 'tg-progress-mark' })),
        h('div', { class: 'tg-lc-tier-meta' }, `${p.ready} of ${p.total} characters seen 2+ times`, !p.eligible && !p.passed ? ' — keep delivering to see more' : ''),
        h('div', { class: 'tg-lc-tier-btns' }, take, prac)));
    }
    el.appendChild(h('div', { class: 'tg-panel tg-lc-panel' },
      h('header', { class: 'tg-lc-head' },
        h('div', null,
          h('div', { class: 'tg-kicker' }, render([S('考試'), P(' · '), S('練習')], { ctx }), h('span', { class: 'tg-en' }, ' Tests · practice')),
          h('h2', { class: 'tg-h2' }, render([S('城南華語中心')], { ctx }))),
        h('div', { class: 'tg-lc-lic' }, h('span', { class: `tg-lic-badge lv${lic.level}` }, render([S(lic.zh)], { ctx })), h('span', { class: 'tg-muted' }, ` ×${lic.mult}`))),
      h('p', { class: 'tg-lc-intro' }, 'Pass a tier test (80%+) to lock its characters: readings disappear in the game (peek costs NT$5) and your license goes up — higher pay. Practice is free and never locks anything.'),
      list,
      h('div', { class: 'tg-row-end' },
        h('button', { type: 'button', class: 'tg-btn', onclick: () => { close(); app.leaveCenter && app.leaveCenter(); } }, render([S('離開')], { ctx, focusable: false }), ' Leave'))));
  };
  draw();

  function start(t, practice) {
    if (!practice) {
      const p = tierProgress(t);
      if (!p.eligible || p.passed || state.money < TEST_FEE) return;
      addMoney(-TEST_FEE, '報名費', `Test fee T${t.id}`);
    }
    runTest(el, t, practice, app).then(() => draw());
  }
}

function runTest(el, t, practice, app) {
  return new Promise(resolve => {
    hideCard();
    const items = buildItems(t, 18);
    const answers = [];
    log('test_start', { tier: t.id, practice, items: items.length });
    let i = 0;
    const ctx = newView(`test:${t.id}`);
    const show = () => {
      el.textContent = '';
      const it = items[i];
      if (window.__taipeiOrder) window.__taipeiOrder.testItem = it; // test hook
      const t0 = performance.now();
      const opts = h('div', { class: 'tg-t-opts' + (it.options.some(o => o.zh) ? ' is-zh' : '') });
      const qZh = it.qZh ? render(it.qZh, { ctx, count: false }) : null;
      let promptEl;
      if (it.type === 'meaning_char') promptEl = h('div', { class: 'tg-t-prompt is-en' }, `“${it.promptEn}”`);
      else promptEl = h('div', { class: `tg-t-prompt is-${it.type}` }, render(it.prompt, { ctx, bare: true }));
      for (const o of it.options) {
        const b = h('button', { type: 'button', class: 'tg-t-opt' }, o.zh ? h('span', { class: 'tg-t-opt-zh', lang: 'zh-Hant-TW' }, o.zh) : o.text);
        b.dataset.opt = o.id;
        b.addEventListener('click', () => {
          if (opts.dataset.done) return;
          opts.dataset.done = '1';
          const ok = o.id === it.answer;
          const ms = Math.round(performance.now() - t0);
          answers.push({ it, ok, chosen: o.id });
          log('test_item', { tier: t.id, practice, itemId: it.id, itemType: it.type, char: it.char || null, correct: ok, ms, chosen: o.id, answer: it.answer });
          if (it.char && isHan(it.char)) { const s = charStat(it.char); s.testTotal++; if (ok) s.testCorrect++; }
          b.classList.add(ok ? 'is-right' : 'is-wrong');
          if (!ok) { const rb = opts.querySelector(`[data-opt="${CSS.escape(it.answer)}"]`); if (rb) rb.classList.add('is-answer'); }
          for (const x of opts.querySelectorAll('button')) x.disabled = true;
          setTimeout(() => { i++; if (i < items.length) show(); else finish(); }, ok ? 550 : 1300);
        });
        opts.appendChild(b);
      }
      el.appendChild(h('div', { class: 'tg-panel tg-test-panel' },
        h('header', { class: 'tg-t-head' },
          h('div', { class: 'tg-kicker' }, render([S(practice ? '練習' : '考試')], { ctx, count: false }), ` T${t.id} · ${practice ? 'Practice' : 'Test'}`),
          h('div', { class: 'tg-t-count' }, `${i + 1} / ${items.length}`)),
        h('div', { class: 'tg-progress is-thin' }, h('div', { class: 'tg-progress-fill', style: { width: `${(i / items.length) * 100}%` } })),
        h('div', { class: 'tg-t-q' }, qZh, h('span', { class: 'tg-en' }, ` ${it.q}`)),
        promptEl,
        opts,
        h('p', { class: 'tg-t-foot tg-muted' }, 'Readings are hidden during tests. Hovering does nothing here.')));
      opts.querySelector('button').focus({ preventScroll: true });
    };
    const finish = () => {
      const correct = answers.filter(a => a.ok).length;
      const score = answers.length ? correct / answers.length : 0;
      const passed = score >= 0.8;
      log('test_result', { tier: t.id, practice, score: Math.round(score * 1000) / 1000, correct, total: answers.length, passed: passed && !practice, wouldPass: passed });
      let newLevel = null;
      if (passed && !practice && !state.passedTiers.includes(t.id)) {
        const now = new Date().toISOString();
        for (const c of t.chars) { const s = charStat(c); if (!s.passedAt) s.passedAt = now; }
        state.passedTiers.push(t.id);
        state.license = Math.min(LICENSES.length - 1, state.passedTiers.length);
        newLevel = licenseInfo();
      }
      changed(); save();
      el.textContent = '';
      const rctx = newView(`test-result:${t.id}`);
      const wrong = answers.filter(a => !a.ok);
      const lic = licenseInfo();
      const panel = h('div', { class: 'tg-panel tg-result-panel' },
        h('div', { class: 'tg-result-score ' + (passed ? 'is-pass' : 'is-fail') },
          h('div', { class: 'tg-result-pct' }, `${Math.round(score * 100)}%`),
          h('div', { class: 'tg-result-label' }, render([S(passed ? (practice ? '好' : '通過') : '沒通過')], { ctx: rctx }),
            h('span', { class: 'tg-en' }, practice ? (passed ? ' Practice: you would pass!' : ' Practice: not yet (80% needed)') : (passed ? ' Passed!' : ' Not passed (80% needed)')))),
        h('div', { class: 'tg-muted tg-center' }, `${correct} of ${answers.length} correct`));
      if (newLevel) {
        panel.appendChild(h('div', { class: 'tg-result-lic' },
          h('div', { class: 'tg-kicker' }, render([S('執照'), P(' '), S('升級')], { ctx: rctx }), h('span', { class: 'tg-en' }, ' License upgraded')),
          licenseCard(lic, rctx)));
        const grid = h('div', { class: 'tg-result-locked' });
        for (const c of t.chars) grid.appendChild(h('span', { class: 'tg-lockchip', lang: 'zh-Hant-TW' }, c));
        panel.append(h('div', { class: 'tg-kicker' }, render([S('鎖定')], { ctx: rctx }), h('span', { class: 'tg-en' }, ` ${t.chars.length} characters locked — no more pinyin for these (peek NT$5)`)), grid);
      }
      if (wrong.length) {
        const ul = h('div', { class: 'tg-result-wrong' });
        for (const a of wrong.slice(0, 8)) {
          const ans = a.it.options.find(o => o.id === a.it.answer);
          ul.appendChild(h('div', { class: 'tg-rw' },
            h('span', { class: 'tg-rw-q', lang: 'zh-Hant-TW' }, a.it.type === 'meaning_char' ? `“${a.it.promptEn}”` : segsText(a.it.prompt)),
            h('span', { class: 'tg-rw-a' }, '→ ', ans ? (ans.zh || ans.text) : a.it.answer)));
        }
        panel.append(h('div', { class: 'tg-kicker' }, render([S('再試一次')], { ctx: rctx }), h('span', { class: 'tg-en' }, ' Review')), ul);
      }
      const back = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide' }, render([S('好')], { ctx: rctx, focusable: false }), ' OK');
      back.addEventListener('click', () => resolve());
      panel.appendChild(back);
      el.appendChild(panel);
      back.focus({ preventScroll: true });
    };
    show();
  });
}

export function licenseCard(lic, ctx) {
  const next = LICENSES[lic.level + 1];
  return h('div', { class: `tg-lic-card lv${lic.level}` },
    h('div', { class: 'tg-lic-top' },
      appIcon(36),
      h('div', { class: 'tg-lic-title' }, render([S('飯到了'), P(' '), S('外送員'), P(' '), S('執照')], { ctx, ruby: false }), h('div', { class: 'tg-lic-sub' }, 'Fan Dao Le rider license'))),
    h('div', { class: 'tg-lic-mid' },
      h('div', { class: 'tg-lic-level' }, h('span', { class: `tg-lic-badge lv${lic.level}` }, render([S(lic.zh)], { ctx })), h('span', { class: 'tg-lic-en' }, `${lic.en} · Level ${lic.level}`)),
      h('div', { class: 'tg-lic-mult' }, `×${lic.mult.toFixed(1)}`)),
    h('div', { class: 'tg-lic-perk' }, lic.perk, next ? ` · Next: ${next.en} ×${next.mult}` : ''));
}
