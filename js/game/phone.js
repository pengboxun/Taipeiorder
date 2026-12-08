// Taipei Order — the in-game phone: 飯到了 orders, 地圖, 錢包, 漢字, 執照, 購物, 設定.

import { h, svg, render, S, P, NU, MONEY, newView, segsText, dictEntry, hideCard, peekedRecently } from './gloss.js';
import { D, restaurant, address, note, nodeFor } from './data.js';
import { lineSegs, lineEn, orderOptSegs, customerSegs } from './orders.js';
import { mapView, route, travelMinutes } from './cutscene.js';
import { state, changed, clockText, licenseInfo, LICENSES, ORDERS_PER_DAY, TEST_FEE, isPassed } from './state.js';
import { appIcon } from './deliver.js';
import { renderShop, currentVehicle } from './shop.js';
import { tierProgress, licenseCard } from './test.js';
import * as L from './log.js';

const APPS = [
  { id: 'orders', zh: '飯到了', en: 'Orders' },
  { id: 'map', zh: '地圖', en: 'Map' },
  { id: 'wallet', zh: '錢包', en: 'Wallet' },
  { id: 'chars', zh: '漢字', en: 'Characters' },
  { id: 'license', zh: '執照', en: 'License' },
  { id: 'shop', zh: '購物', en: 'Shop' },
  { id: 'settings', zh: '設定', en: 'Settings' },
];

const PHASE = {
  accepted: ['Head to the restaurant', 'Tap Go to ride there.'],
  toRestaurant: ['On the way to the restaurant', ''],
  atRestaurant: ['At the restaurant', 'Walk to the counter and press E to pick up.'],
  pickedUp: ['Picked up — deliver it', 'Tap Go to ride to the customer.'],
  toCustomer: ['On the way to the customer', ''],
  atAddress: ['Find the door', 'Read the address: walk to the right door number and press E.'],
};

function appGlyph(id) {
  if (id === 'orders') return appIcon(46);
  const s = svg('svg', { viewBox: '0 0 48 48', width: 46, height: 46, class: `tg-glyph tg-glyph-${id}`, 'aria-hidden': 'true' });
  const st = { fill: 'none', stroke: '#fff', 'stroke-width': 3, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' };
  if (id === 'map') s.append(svg('path', { d: 'M8 13l10-4 12 4 10-4v26l-10 4-12-4-10 4z', ...st }), svg('path', { d: 'M18 9v26M30 13v26', ...st, 'stroke-width': 2 }));
  else if (id === 'wallet') s.append(svg('rect', { x: 7, y: 13, width: 34, height: 24, rx: 5, ...st }), svg('path', { d: 'M30 22h11v8H30a4 4 0 0 1 0-8z', ...st }), svg('path', { d: 'M11 13l18-6 3 6', ...st, 'stroke-width': 2 }));
  else if (id === 'chars') s.append(svg('text', { x: 24, y: 33, 'text-anchor': 'middle', 'font-size': 24, 'font-weight': 700, fill: '#fff', 'font-family': '"Noto Sans TC","PingFang TC","Microsoft JhengHei",sans-serif' }, document.createTextNode('字')));
  else if (id === 'license') s.append(svg('rect', { x: 7, y: 11, width: 34, height: 26, rx: 4, ...st }), svg('circle', { cx: 17, cy: 22, r: 4, ...st, 'stroke-width': 2.4 }), svg('path', { d: 'M11 32c1.5-3 3.5-4 6-4s4.5 1 6 4M27 20h9M27 26h7', ...st, 'stroke-width': 2.4 }));
  else if (id === 'shop') s.append(svg('path', { d: 'M10 17h28l-2 21H12z', ...st }), svg('path', { d: 'M18 17v-3a6 6 0 0 1 12 0v3', ...st }));
  else if (id === 'settings') s.append(svg('circle', { cx: 24, cy: 24, r: 6, ...st }), svg('path', { d: 'M24 7v5M24 36v5M7 24h5M36 24h5M12 12l3.5 3.5M32.5 32.5 36 36M12 36l3.5-3.5M32.5 15.5 36 12', ...st }));
  return s;
}

export function initPhone(app) {
  let open = false;
  let current = 'home';
  let ctx = newView('phone');
  let releaseInput = null;
  let flash = null;

  const statusClock = h('span', { class: 'tg-ph-time' });
  const statusMoney = h('span', { class: 'tg-ph-money' });
  const screen = h('div', { class: 'tg-ph-screen' });
  const closeBtn = h('button', { type: 'button', class: 'tg-ph-close', 'aria-label': 'Close phone (Esc)', title: 'Close (Esc / P)', onclick: () => close() }, '×');
  const homeBar = h('button', { type: 'button', class: 'tg-ph-homebar', 'aria-label': 'Home screen', onclick: () => show('home') });
  const frame = h('div', { class: 'tg-phone', role: 'dialog', 'aria-label': 'Phone', 'aria-modal': 'false', hidden: true },
    h('div', { class: 'tg-ph-bezel' },
      h('div', { class: 'tg-ph-status' }, statusClock, h('span', { class: 'tg-ph-notch', 'aria-hidden': 'true' }), statusMoney, closeBtn),
      screen,
      homeBar));
  app.root.appendChild(frame);

  frame.addEventListener('keydown', e => {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); if (current !== 'home') show('home'); else close(); }
  });

  function statusBar() {
    statusClock.textContent = clockText();
    statusMoney.textContent = `NT$${state.money.toLocaleString('en-US')}`;
  }

  function show(id, opts = {}) {
    hideCard();
    if (id !== current || opts.fresh) ctx = newView(`phone:${id}`);
    current = id;
    draw();
  }

  function draw() {
    statusBar();
    const keep = screen.querySelector('.tg-app-body');
    const top = keep ? keep.scrollTop : 0;
    screen.textContent = '';
    if (current === 'home') return drawHome();
    const a = APPS.find(x => x.id === current);
    const body = h('div', { class: 'tg-app-body' });
    const head = h('header', { class: `tg-app-head is-${current}` },
      h('button', { type: 'button', class: 'tg-app-back', 'aria-label': 'Back to home', onclick: () => show('home') }, '‹'),
      h('div', { class: 'tg-app-title' }, render([S(a.zh)], { ctx, ruby: false }), h('span', { class: 'tg-app-title-en' }, a.en)));
    screen.append(head, body);
    ({ orders: drawOrders, map: drawMap, wallet: drawWallet, chars: drawChars, license: drawLicense, shop: drawShop, settings: drawSettings })[current](body);
    if (keep) body.scrollTop = top;
  }

  function drawHome() {
    const lic = licenseInfo();
    const hasOffer = !state.order && state.offers.length && !(state.deliveriesToday >= ORDERS_PER_DAY);
    const grid = h('div', { class: 'tg-ph-grid' });
    for (const a of APPS) {
      const b = h('button', { type: 'button', class: `tg-ph-app is-${a.id}`, 'aria-label': `${a.zh} ${a.en}` },
        h('span', { class: 'tg-ph-icon' }, appGlyph(a.id),
          a.id === 'orders' && (hasOffer || state.order) ? h('span', { class: 'tg-ph-badge' }, state.order ? '1' : String(state.offers.length)) : null),
        h('span', { class: 'tg-ph-label' }, render([S(a.zh)], { ctx, ruby: false, focusable: false })),
        h('span', { class: 'tg-ph-label-en' }, a.en));
      b.dataset.app = a.id;
      b.addEventListener('click', () => show(a.id));
      grid.appendChild(b);
    }
    const widget = h('div', { class: 'tg-ph-widget' },
      h('div', { class: 'tg-ph-w-day' }, h('span', null, render([S('第'), P(String(state.day)), S('天')], { ctx, ruby: false })), h('span', { class: 'tg-ph-w-clock' }, clockText())),
      h('div', { class: 'tg-ph-w-row' },
        h('span', null, `★ ${state.rating.toFixed(1)}`),
        h('span', null, `${state.deliveriesToday}/${ORDERS_PER_DAY} today`),
        h('span', { class: `tg-lic-badge lv${lic.level}` }, render([S(lic.zh)], { ctx, ruby: false }))),
      objective());
    screen.append(h('div', { class: 'tg-ph-home' }, widget, grid));
  }

  function objective() {
    const o = state.order;
    let txt;
    if (o) txt = PHASE[o.phase] ? PHASE[o.phase][0] : 'Order in progress';
    else if (state.deliveriesToday >= ORDERS_PER_DAY) txt = 'Day done — go home and sleep';
    else txt = 'Take an order in the Orders app';
    return h('div', { class: 'tg-ph-w-obj' }, txt);
  }

  // ----- 飯到了 -----
  function orderCard(o, kind) {
    const r = restaurant(o.restaurantId);
    const a = address(o.addressId);
    const n = o.noteId ? note(o.noteId) : null;
    const lic = licenseInfo();
    const km = (o.dist / 1000 * 1.6).toFixed(1);
    const card = h('article', { class: `tg-oc is-${kind}` },
      h('div', { class: 'tg-oc-head' },
        h('div', { class: 'tg-oc-rest' }, render(r.name, { ctx })),
        h('div', { class: 'tg-oc-pay' }, `NT$${Math.round(o.base * lic.mult)}`, h('small', null, lic.mult !== 1 ? ` (${o.base}×${lic.mult})` : ''),
          h('div', { class: 'tg-zh-amt' }, render([MONEY(Math.round(o.base * lic.mult))], { ctx })))),
      h('div', { class: 'tg-oc-meta' }, h('span', { class: 'tg-oc-no' }, o.number), h('span', null, `${km} km`), kind === 'current' && PHASE[o.phase] ? h('span', { class: 'tg-oc-phase' }, PHASE[o.phase][0]) : null),
      h('div', { class: 'tg-oc-lines' }, ...o.lines.map(l => h('div', { class: 'tg-oc-line' }, render(lineSegs(l, r), { ctx }))),
        orderOptSegs(o, r) ? h('div', { class: 'tg-oc-line is-opts' }, render(orderOptSegs(o, r), { ctx })) : null),
      h('div', { class: 'tg-oc-field' }, h('span', { class: 'tg-oc-k' }, render([S('地址')], { ctx, ruby: false })), h('div', { class: 'tg-oc-addr' }, render(a.segs, { ctx }))),
      h('div', { class: 'tg-oc-field' }, h('span', { class: 'tg-oc-k' }, render([S('客人')], { ctx, ruby: false })), h('div', null, render(customerSegs(a), { ctx }))),
      n ? h('div', { class: 'tg-oc-field tg-oc-note' }, h('span', { class: 'tg-oc-k' }, render([S('備註')], { ctx, ruby: false })), h('div', null, render(n.segs, { ctx }))) : null);
    return card;
  }

  function drawOrders(body) {
    const o = state.order;
    if (o) {
      body.appendChild(h('div', { class: 'tg-app-h3' }, render([S('訂單')], { ctx }), h('span', { class: 'tg-en' }, ' Current order')));
      const card = orderCard(o, 'current');
      const hint = PHASE[o.phase] && PHASE[o.phase][1];
      if (hint) card.appendChild(h('p', { class: 'tg-oc-hint' }, hint));
      if (o.phase === 'accepted' || o.phase === 'pickedUp') {
        const go = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide tg-go' }, render([S('出發')], { ctx, focusable: false }),
          o.phase === 'accepted' ? ' Go to restaurant' : ' Deliver to customer');
        go.addEventListener('click', () => app.depart());
        card.appendChild(go);
      }
      body.appendChild(card);
      return;
    }
    if (state.deliveriesToday >= ORDERS_PER_DAY) {
      body.appendChild(h('div', { class: 'tg-empty' },
        h('div', { class: 'tg-empty-zh' }, render([S('今天'), S('辛苦了'), P('！')], { ctx })),
        h('p', null, `You've done ${ORDERS_PER_DAY} deliveries today. Go home and sleep (rent NT$150 is paid at night).`),
        h('button', { type: 'button', class: 'tg-btn tg-btn-primary', onclick: () => app.travel('apartment') }, render([S('回家')], { ctx, focusable: false }), ' Go home')));
      return;
    }
    if (!state.offers.length) app.refreshOffers(false);
    body.appendChild(h('div', { class: 'tg-app-h3 tg-row-between' },
      h('span', null, render([S('新訂單')], { ctx }), h('span', { class: 'tg-en' }, ' New orders')),
      h('button', { type: 'button', class: 'tg-btn tg-btn-sm tg-btn-ghost', onclick: () => { app.refreshOffers(true); ctx = newView('phone:orders'); draw(); } }, render([S('換一批')], { ctx, focusable: false }), ' +5 min')));
    if (!state.offers.length) body.appendChild(h('p', { class: 'tg-muted' }, 'No orders right now.'));
    for (const off of state.offers) {
      const card = orderCard(off, 'offer');
      const acc = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide' }, render([S('接單')], { ctx, focusable: false }), ' Accept');
      acc.dataset.offer = off.id;
      acc.addEventListener('click', () => app.accept(off.id));
      card.appendChild(acc);
      body.appendChild(card);
    }
    const locked = D.restaurants.filter(r => r.licenseRequired > state.license);
    for (const r of locked) {
      body.appendChild(h('div', { class: 'tg-oc is-locked' },
        h('div', { class: 'tg-oc-rest' }, render(r.name, { ctx })),
        h('p', { class: 'tg-muted' }, `Needs a ${licenseInfo(r.licenseRequired).en} license (pass tier ${r.licenseRequired} at the learning center).`)));
    }
  }

  // ----- 地圖 -----
  function destination() {
    const o = state.order;
    if (!o) return null;
    if (['accepted', 'toRestaurant', 'atRestaurant'].includes(o.phase)) return { loc: `shop:${o.restaurantId}`, label: restaurant(o.restaurantId).name };
    return { loc: `alley:${o.addressId}`, label: [S('客人')] };
  }
  function drawMap(body) {
    const dest = destination();
    const r = dest ? route(state.location, dest.loc) : null;
    const mv = mapView({ route: r, from: state.location, to: dest && dest.loc, toLabel: dest && dest.label, ctx, small: true });
    body.appendChild(mv);
    if (dest && r) {
      const mins = travelMinutes(r.length, currentVehicle().speed);
      body.appendChild(h('div', { class: 'tg-map-info' }, render([S('目的地')], { ctx }), ' ', render(dest.label, { ctx }), h('span', { class: 'tg-muted' }, ` · ~${mins} min`)));
      if (state.order.phase === 'accepted' || state.order.phase === 'pickedUp')
        body.appendChild(h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide tg-go', onclick: () => app.depart() }, render([S('出發')], { ctx, focusable: false }), ' Go'));
    }
    const legend = h('div', { class: 'tg-map-legend' },
      h('span', null, h('i', { class: 'tg-dot is-home' }), 'Home'),
      h('span', null, h('i', { class: 'tg-dot is-food' }), 'Restaurants'),
      h('span', null, h('i', { class: 'tg-dot is-school' }), 'Learning center'));
    body.appendChild(legend);
    const travel = h('div', { class: 'tg-map-travel' });
    const busy = state.order && !['accepted', 'pickedUp'].includes(state.order.phase) && state.order.phase !== 'atRestaurant';
    const tb = (loc, segs, en) => {
      const here = state.location === loc;
      const b = h('button', { type: 'button', class: 'tg-btn tg-btn-sm', disabled: here || (state.order && state.order.phase === 'atAddress') ? true : null }, render(segs, { ctx, focusable: false }), ` ${en}`);
      b.dataset.travel = loc;
      b.addEventListener('click', () => app.travel(loc));
      return b;
    };
    travel.append(tb('apartment', [S('回家')], 'Home'), tb('learning-center', [S('城南華語中心')], 'Learning center'));
    if (!busy) body.appendChild(travel);
  }

  // ----- 錢包 -----
  function drawWallet(body) {
    body.appendChild(h('div', { class: 'tg-wallet-card' },
      h('div', { class: 'tg-muted' }, 'Balance'),
      h('div', { class: 'tg-wallet-bal' }, `NT$${state.money.toLocaleString('en-US')}`),
      h('div', { class: 'tg-zh-amt' }, render([MONEY(state.money)], { ctx })),
      h('div', { class: 'tg-wallet-row' },
        h('span', null, render([S('今天'), S('收入')], { ctx, ruby: false }), ` NT$${state.earnedToday || 0}`),
        h('span', null, render([S('評分')], { ctx, ruby: false }), ` ★${state.rating.toFixed(2)}`))));
    body.appendChild(h('div', { class: 'tg-app-h3' }, 'Transactions'));
    if (!state.tx.length) body.appendChild(h('p', { class: 'tg-muted' }, 'Nothing yet.'));
    const list = h('div', { class: 'tg-tx-list' });
    for (const t of state.tx.slice(0, 60)) {
      list.appendChild(h('div', { class: 'tg-tx' },
        h('div', { class: 'tg-tx-l' }, h('div', { class: 'tg-tx-label' }, render([S(t.label || '—')], { ctx, ruby: false })), h('div', { class: 'tg-tx-en' }, `${t.en || ''} · Day ${t.day} ${clockText(t.clock)}`)),
        h('div', { class: 'tg-tx-amt ' + (t.amount >= 0 ? 'is-in' : 'is-out') }, `${t.amount >= 0 ? '+' : '−'}NT$${Math.abs(t.amount).toLocaleString('en-US')}`)));
    }
    body.appendChild(list);
  }

  // ----- 漢字 -----
  function drawChars(body) {
    const totals = { seen: 0, passed: 0, looked: 0 };
    for (const s of Object.values(state.chars)) { if (s.seen) totals.seen++; if (s.passedAt) totals.passed++; totals.looked += s.lookups || 0; }
    body.appendChild(h('div', { class: 'tg-chars-sum' },
      h('div', null, h('b', null, String(totals.seen)), h('span', null, 'seen')),
      h('div', null, h('b', null, String(totals.looked)), h('span', null, 'lookups')),
      h('div', null, h('b', null, String(totals.passed)), h('span', null, 'passed'))));
    body.appendChild(h('div', { class: 'tg-chars-legend' },
      h('span', null, h('i', { class: 'tg-cc is-unseen' }), 'new'), h('span', null, h('i', { class: 'tg-cc is-seen' }), 'seen 1–2×'),
      h('span', null, h('i', { class: 'tg-cc is-ready' }), 'seen 3×+'), h('span', null, h('i', { class: 'tg-cc is-passed' }), 'passed')));
    for (const t of D.chars.tiers) {
      const p = tierProgress(t);
      const grid = h('div', { class: 'tg-cgrid' });
      for (const c of t.chars) {
        const st = state.chars[c];
        const cls = isPassed(c) ? 'is-passed' : !st || !st.seen ? 'is-unseen' : st.seen >= 2 ? 'is-ready' : 'is-seen';
        const d = dictEntry(c) || {};
        const tile = h('div', { class: `tg-cc ${cls}`, title: `${c} · seen ${st ? st.seen : 0}×` },
          render([{ w: c, py: d.py, zy: d.zy, en: d.en, chars: [{ c, py: d.py, zy: d.zy, tone: d.tone, en: d.en }] }], { ctx, count: false, ruby: false }),
          h('span', { class: 'tg-cc-n' }, st && st.seen ? String(Math.min(99, st.seen)) : ''));
        grid.appendChild(tile);
      }
      body.appendChild(h('section', { class: 'tg-tier' + (p.passed ? ' is-passed' : p.eligible ? ' is-ready' : '') },
        h('div', { class: 'tg-tier-h' },
          h('span', { class: 'tg-tier-no' }, `T${t.id}`),
          h('span', { class: 'tg-tier-name' }, render(t.name, { ctx, ruby: false }), h('span', { class: 'tg-en' }, ` ${t.nameEn}`)),
          h('span', { class: 'tg-tier-st' }, p.passed ? '已通過' : p.eligible ? 'Test ready' : `${Math.round(p.pct * 100)}%`)),
        h('div', { class: 'tg-progress' }, h('div', { class: 'tg-progress-fill', style: { width: `${Math.round(p.pct * 100)}%` } }), h('div', { class: 'tg-progress-mark' })),
        grid));
    }
  }

  // ----- 執照 -----
  function drawLicense(body) {
    const lic = licenseInfo();
    body.appendChild(licenseCard(lic, ctx));
    body.appendChild(h('div', { class: 'tg-app-h3' }, 'Levels'));
    const ladder = h('div', { class: 'tg-ladder' });
    for (const l of LICENSES) ladder.appendChild(h('div', { class: 'tg-ladder-step' + (l.level === lic.level ? ' is-cur' : l.level < lic.level ? ' is-done' : '') },
      h('span', { class: `tg-lic-badge lv${l.level}` }, render([S(l.zh)], { ctx, ruby: false })), h('span', { class: 'tg-ladder-m' }, `×${l.mult}`), h('span', { class: 'tg-ladder-p' }, l.perk)));
    body.appendChild(ladder);
    body.appendChild(h('div', { class: 'tg-app-h3' }, 'Next test'));
    const nextTier = D.chars.tiers.find(t => !state.passedTiers.includes(t.id));
    if (!nextTier) body.appendChild(h('p', { class: 'tg-muted' }, 'All tiers passed!'));
    else {
      const p = tierProgress(nextTier);
      body.appendChild(h('div', { class: 'tg-next' },
        h('div', null, `T${nextTier.id} `, render(nextTier.name, { ctx, ruby: false }), h('span', { class: 'tg-en' }, ` ${nextTier.nameEn}`)),
        h('div', { class: 'tg-progress' }, h('div', { class: 'tg-progress-fill', style: { width: `${Math.round(p.pct * 100)}%` } }), h('div', { class: 'tg-progress-mark' })),
        h('p', { class: 'tg-muted' }, p.eligible
          ? `Eligible! Take it at the learning center (Longquan St). Fee NT$${TEST_FEE}.`
          : `${p.ready}/${p.total} characters seen 2+ times — need 75% (${Math.ceil(p.total * 0.75)}).`)));
    }
  }

  function drawShop(body) { renderShop(body, ctx, app, () => draw()); }

  // ----- 設定 -----
  function drawSettings(body) {
    const st = state.settings;
    const seg = (key, opts) => {
      const g = h('div', { class: 'tg-seg', role: 'group' });
      for (const [val, label] of opts) {
        const b = h('button', { type: 'button', class: 'tg-seg-b', 'aria-pressed': String(st[key] === val) }, label);
        b.dataset.set = `${key}:${val}`;
        b.addEventListener('click', () => app.setSetting(key, val));
        g.appendChild(b);
      }
      return g;
    };
    const toggle = (key, label, en) => {
      const b = h('button', { type: 'button', class: 'tg-switch', role: 'switch', 'aria-checked': String(!!st[key]) }, h('span', { class: 'tg-switch-knob' }));
      b.dataset.set = key;
      b.addEventListener('click', () => app.setSetting(key, !st[key]));
      return h('div', { class: 'tg-set-row' }, h('div', null, h('div', null, label), h('div', { class: 'tg-set-en' }, en)), b);
    };
    body.append(
      h('div', { class: 'tg-app-h3' }, 'Reading aids'),
      h('div', { class: 'tg-set-row' }, h('div', null, render([S('拼音'), P(' / '), S('注音')], { ctx, ruby: false }), h('div', { class: 'tg-set-en' }, 'Reading shown on cards and above text')),
        seg('reading', [['py', 'Pinyin'], ['zy', '注音'], ['off', 'Off']])),
      toggle('ruby', 'Readings above text', 'Small pinyin / Zhuyin above every character'),
      toggle('tones', render([S('聲調'), S('顏色')], { ctx, ruby: false }), 'Tone colors: 1 red · 2 green · 3 blue · 4 purple'),
      h('div', { class: 'tg-tones-demo' }, render([S('媽'), S('麻'), S('馬'), S('罵')], { ctx, ruby: false, count: false })),
      h('div', { class: 'tg-app-h3' }, render([S('研究'), S('資料')], { ctx, ruby: false }), h('span', { class: 'tg-en' }, ' Research data')),
      h('div', { class: 'tg-set-row' },
        h('div', null, h('div', null, 'Share anonymous learning data'),
          h('div', { class: 'tg-set-en' }, 'Stays on this device. Records what you see, look up and answer — never your name. You can export it below.')),
        (() => { const b = h('button', { type: 'button', class: 'tg-switch', role: 'switch', 'aria-checked': String(st.consent === true) }, h('span', { class: 'tg-switch-knob' })); b.dataset.set = 'consent'; b.addEventListener('click', () => app.setConsent(!(st.consent === true), 'settings')); return b; })()),
      h('div', { class: 'tg-set-id' }, `Player ID ${L.getPlayerId().slice(0, 8)}… · session ${L.getSessionId().slice(0, 8)}…`),
      h('div', { class: 'tg-set-btns' },
        h('button', { type: 'button', class: 'tg-btn', 'data-act': 'export', onclick: () => app.exportData() }, render([S('匯出')], { ctx, focusable: false }), ' Export research data (JSON + CSV)'),
        h('button', { type: 'button', class: 'tg-btn tg-btn-ghost', 'data-act': 'clear-log', onclick: () => app.clearResearch() }, render([S('刪除'), S('資料')], { ctx, focusable: false }), ' Delete research data')),
      h('div', { class: 'tg-app-h3' }, 'Game'),
      h('div', { class: 'tg-set-btns' },
        h('button', { type: 'button', class: 'tg-btn tg-btn-danger', 'data-act': 'reset', onclick: () => app.resetGame() }, render([S('重新開始')], { ctx, focusable: false }), ' Reset game')),
      h('p', { class: 'tg-set-credit tg-muted' }, 'Fan Dao Le, the restaurants and the learning center are fictional. Street names are real Taipei streets.'));
  }

  // ----- open / close -----
  function openPhone(id) {
    if (!open) {
      open = true;
      releaseInput = app.holdInput();
      frame.hidden = false;
      requestAnimationFrame(() => frame.classList.add('is-in'));
      ctx = newView('phone');
    }
    show(id || current || 'home', { fresh: true });
    setTimeout(() => { const f = frame.querySelector('.tg-ph-screen button'); if (f) f.focus({ preventScroll: true }); }, 30);
  }
  function close() {
    if (!open) return;
    open = false;
    hideCard();
    frame.classList.remove('is-in');
    setTimeout(() => { if (!open) frame.hidden = true; }, 220);
    if (releaseInput) { releaseInput(); releaseInput = null; }
  }
  return {
    open: openPhone,
    close,
    toggle: () => (open ? close() : openPhone()),
    isOpen: () => open,
    refresh: () => { if (!open) return; if (peekedRecently()) statusBar(); else { hideCard(); draw(); } },
    current: () => current,
    el: frame,
  };
}
