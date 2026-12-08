// Taipei Order — at the customer's alley: door check, intercom floors, handoff choice, payout.

import { h, render, S, P, NU, newView, segsText, MONEY } from './gloss.js';
import { D, restaurant, address, note } from './data.js';
import { computePay, customerSegs } from './orders.js';
import { log } from './log.js';
import { state, advance, nudgeRating, addMoney, addRating, licenseInfo, clockText } from './state.js';

const FALLBACK_CHOICES = [
  { id: 'hand', segs: () => [S('按電鈴')], sub: () => [S('交給客人')], en: 'Ring the bell, hand it over' },
  { id: 'leave_at_door', segs: () => [S('放門口')], en: 'Leave it at the door' },
  { id: 'call', segs: () => [S('打電話')], en: 'Call the customer' },
  { id: 'guard', segs: () => [S('交給管理員')], en: 'Give it to the building guard' },
];

export function choices() {
  if (D.choices.length) return D.choices.map(c => ({ id: c.id, segs: () => c.label, en: c.en }));
  return FALLBACK_CHOICES;
}
const defaultChoice = () => (D.choices.some(c => c.id === 'ring_bell') ? 'ring_bell' : 'hand');

/** Normalize a floor value to { id, segs, n } (id 'B1' = basement). Labels come from addresses.json floorLabels (一樓, 二樓 …). */
export function floorOf(f) {
  const lab = id => (D.floorLabels && Array.isArray(D.floorLabels[id]) && D.floorLabels[id].length ? D.floorLabels[id] : null);
  if (f == null) f = 1;
  const s = String(f).trim();
  if (/^(b1|-1|0|地下室|basement)$/i.test(s)) return { id: 'B1', n: 0, segs: lab('B1') || [S('地下室')] };
  const n = parseInt(s, 10);
  if (!isNaN(n)) return { id: String(n), n, segs: lab(String(n)) || [NU(n, '樓', `floor ${n}`)] };
  return { id: s, n: 1, segs: [S(s)] };
}

/** Door check. Returns true when it's the right door. */
export function checkDoor(order, number, app) {
  const a = address(order.addressId);
  const ok = Number(number) === Number(a.number);
  log('door_attempt', { orderId: order.id, correct: ok, number: Number(number), expected: Number(a.number) });
  if (!ok) {
    order.errors++; order.errorKinds.push('door');
    advance(1);
    app.toast([S('不是這裡')], `Not here — that's No. ${number}. (+1 min)`, 'bad');
  }
  return ok;
}

/** Intercom → floor → handoff choice. Resolves { noteOk, choice, floorErrors } */
export function openIntercom(order, app) {
  return new Promise(resolve => {
    const a = address(order.addressId);
    const n = order.noteId ? note(order.noteId) : null;
    const ctx = newView(`intercom:${order.id}`);
    const right = floorOf(a.floor);
    const top = Math.max(6, right.n + 1);
    const floors = [];
    for (let i = top; i >= 1; i--) floors.push(floorOf(i));
    const hasBasement = right.id === 'B1' || (a.basement === true) || Math.random() < 0.35;
    if (hasBasement) floors.push(floorOf('B1'));
    let floorErrors = 0;
    let tPrev = performance.now();

    const speaker = h('div', { class: 'tg-ic-speaker', 'aria-live': 'polite' }, h('span', { class: 'tg-ic-led' }), h('span', { class: 'tg-ic-say' }, '…'));
    const say = (segs, en, cls) => {
      const s = speaker.querySelector('.tg-ic-say');
      s.textContent = '';
      s.appendChild(render(segs, { ctx }));
      if (en) s.appendChild(h('span', { class: 'tg-en' }, ` ${en}`));
      speaker.className = 'tg-ic-speaker ' + (cls || '');
    };
    const grid = h('div', { class: 'tg-ic-grid' });
    for (const f of floors) {
      const b = h('button', { type: 'button', class: 'tg-ic-btn' + (f.id === 'B1' ? ' is-b' : '') }, render(f.segs, { ctx, focusable: false, ruby: false }));
      b.dataset.floor = f.id;
      b.addEventListener('click', () => {
        if (b.disabled) return;
        const ok = f.id === right.id;
        const now = performance.now();
        log('floor_attempt', { orderId: order.id, correct: ok, floor: f.id, expected: right.id, ms: Math.round(now - tPrev) });
        tPrev = now;
        if (!ok) {
          floorErrors++; order.errors++; order.errorKinds.push('floor');
          advance(1);
          b.disabled = true; b.classList.add('is-wrong');
          say([S('喂'), P('？'), S('不是我喔'), P('。')], '"Hello? Not me." (+1 min)', 'is-bad');
          return;
        }
        b.classList.add('is-right');
        for (const x of grid.querySelectorAll('button')) x.disabled = true;
        say([S('喂'), P('？'), S('來了'), P('！')], '"Hello? Coming!"', 'is-ok');
        setTimeout(() => showHandoff(), 650);
      });
      grid.appendChild(b);
    }

    const plate = h('div', { class: 'tg-ic-plate' },
      h('div', { class: 'tg-ic-plate-no' }, `${a.number}`, render([S('號')], { ctx, ruby: false })),
      h('div', { class: 'tg-ic-plate-st' }, render(a.street.length ? a.street : a.segs.slice(0, 2), { ctx, ruby: false })));
    const addr = h('div', { class: 'tg-ic-addr' }, h('div', { class: 'tg-kicker' }, render([S('地址')], { ctx }), h('span', { class: 'tg-en' }, ' Address')), render(a.segs, { ctx }));
    const body = h('div', { class: 'tg-ic-body' });
    const panel = h('div', { class: 'tg-panel tg-ic-panel' },
      h('header', { class: 'tg-ic-head' },
        h('div', { class: 'tg-kicker' }, render([S('對講機')], { ctx }), h('span', { class: 'tg-en' }, ' Intercom')),
        h('h2', { class: 'tg-h2' }, render([S('幾樓'), P('？')], { ctx }), h('span', { class: 'tg-en tg-en-lg' }, ' Which floor?'))),
      addr, body);
    const unit = h('div', { class: 'tg-ic-unit' }, plate, speaker, grid, h('div', { class: 'tg-ic-mic', 'aria-hidden': 'true' }));
    body.appendChild(unit);
    const el = h('div', { class: 'tg-screen tg-intercom', role: 'dialog', 'aria-label': 'Intercom' }, panel);
    const close = app.overlay(el);

    function showHandoff() {
      body.textContent = '';
      panel.querySelector('.tg-h2').textContent = '';
      panel.querySelector('.tg-h2').append(render([S('送達'), P('！')], { ctx }), h('span', { class: 'tg-en tg-en-lg' }, ' How do you hand it over?'));
      const noteBox = n
        ? h('div', { class: 'tg-note' }, h('div', { class: 'tg-kicker' }, render([S('備註')], { ctx }), h('span', { class: 'tg-en' }, ' Customer note')), h('div', { class: 'tg-note-text' }, render(n.segs, { ctx })))
        : h('div', { class: 'tg-note is-empty' }, h('div', { class: 'tg-kicker' }, render([S('備註')], { ctx }), h('span', { class: 'tg-en' }, ' No note')));
      const correct = n ? n.correctChoice : defaultChoice();
      const ch = h('div', { class: 'tg-choices' });
      const t1 = performance.now();
      for (const c of choices()) {
        const b = h('button', { type: 'button', class: 'tg-choice' },
          h('span', { class: 'tg-choice-zh' }, render(c.segs(), { ctx, focusable: false })),
          c.sub ? h('span', { class: 'tg-choice-sub' }, render(c.sub(), { ctx, focusable: false })) : null);
        b.dataset.choice = c.id;
        b.setAttribute('aria-label', segsText(c.segs()));
        b.addEventListener('click', () => {
          const ok = c.id === correct;
          log('note_action', { orderId: order.id, noteId: n ? n.id : null, action: n ? n.action : 'none', choice: c.id, expected: correct, correct: ok, ms: Math.round(performance.now() - t1) });
          for (const x of ch.querySelectorAll('button')) x.disabled = true;
          b.classList.add(ok ? 'is-right' : 'is-wrong');
          if (!ok) { const rb = ch.querySelector(`[data-choice="${correct}"]`); if (rb) rb.classList.add('is-answer'); }
          setTimeout(() => { close(); resolve({ noteOk: ok, choice: c.id, floorErrors }); }, ok ? 650 : 1300);
        });
        ch.appendChild(b);
      }
      body.append(noteBox, ch);
      ch.querySelector('button').focus({ preventScroll: true });
    }
  });
}

/** Pay out, update state and show the payout screen. Resolves on OK. */
export function payout(order, result, app) {
  return new Promise(resolve => {
    const r = restaurant(order.restaurantId);
    const pay = computePay(order, { noteOk: result.noteOk, deliveredAt: state.clock });
    const lic = licenseInfo();
    addMoney(pay.total, segsText(r.name), `Delivery ${order.number}`);
    addRating(pay.stars);
    state.deliveriesToday++; state.totalDeliveries++; state.earnedToday = (state.earnedToday || 0) + pay.total;
    log('delivery_complete', { orderId: order.id, restaurantId: order.restaurantId, addressId: order.addressId, noteId: order.noteId,
      pay: pay.total, base: pay.basePay, tip: pay.tip, night: pay.night, mult: pay.mult, stars: pay.stars,
      durationMs: Math.round(performance.now() - (order.acceptedMs || performance.now())), gameMinutes: pay.took, errors: order.errors, errorKinds: order.errorKinds, noteOk: result.noteOk });
    const ctx = newView(`payout:${order.id}`);
    const row = (segs, en, val, cls) => h('div', { class: 'tg-pay-row ' + (cls || '') },
      h('span', { class: 'tg-pay-k' }, render(segs, { ctx }), h('span', { class: 'tg-en' }, ` ${en}`)), h('span', { class: 'tg-pay-v' }, val));
    const stars = h('div', { class: 'tg-stars', 'aria-label': `${pay.stars} of 5 stars` });
    for (let i = 1; i <= 5; i++) stars.appendChild(h('span', { class: 'tg-star' + (i <= pay.stars ? ' is-on' : ''), style: { animationDelay: `${i * 90}ms` } }));
    const ok = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide' }, render([S('好')], { ctx, focusable: false }), ' OK');
    const el = h('div', { class: 'tg-screen tg-payout', role: 'dialog', 'aria-label': 'Payout' },
      h('div', { class: 'tg-panel tg-pay-panel' },
        h('div', { class: 'tg-pay-badge' }, appIcon(54)),
        h('h2', { class: 'tg-h2 tg-center' }, render([S('送達'), P('！')], { ctx }), h('span', { class: 'tg-en tg-en-lg' }, ' Delivered')),
        h('div', { class: 'tg-pay-sub' }, render(r.name, { ctx }), h('span', { class: 'tg-muted' }, ` ${order.number} · ${pay.took} min`)),
        stars,
        h('div', { class: 'tg-pay-table' },
          row([S('基本')], 'Base pay', `NT$${pay.base}`),
          row([S(lic.zh), P(' ×'), P(String(lic.mult))], `${lic.en} license`, `NT$${pay.basePay}`, 'is-sub'),
          row([S('速度')], 'Speed tip', `+${pay.speedTip}`),
          row([S('備註')], result.noteOk ? 'Note followed' : 'Note missed', `+${pay.noteTip}`, result.noteOk ? '' : 'is-bad'),
          order.errors ? row([S('錯誤')], `${order.errors} mistake${order.errors > 1 ? 's' : ''}`, `−${pay.errPenalty}`, 'is-bad') : null,
          pay.night ? row([S('夜間獎金')], 'Night bonus', `+${pay.night}`) : null,
          row([S('總共')], 'Total', `NT$${pay.total}`, 'is-total'),
          h('div', { class: 'tg-zh-amt tg-pay-zh' }, render([MONEY(pay.total)], { ctx }))),
        ok));
    const close = app.overlay(el);
    ok.addEventListener('click', () => { close(); resolve(pay); });
    ok.focus({ preventScroll: true });
  });
}

// Original 飯到了 mark: a rice bowl riding on two wheels, with speed lines.
export function appIcon(size = 48) {
  const NS = 'http://www.w3.org/2000/svg';
  const mk = (t, a) => { const e = document.createElementNS(NS, t); for (const [k, v] of Object.entries(a)) e.setAttribute(k, String(v)); return e; };
  const s = mk('svg', { viewBox: '0 0 64 64', width: size, height: size, class: 'tg-appicon', 'aria-hidden': 'true' });
  s.appendChild(mk('rect', { x: 0, y: 0, width: 64, height: 64, rx: 15, fill: 'url(#tg-ai-g)' }));
  const defs = mk('defs', {});
  const g = mk('linearGradient', { id: 'tg-ai-g', x1: 0, y1: 0, x2: 0, y2: 1 });
  g.append(mk('stop', { offset: 0, 'stop-color': '#ff7a2f' }), mk('stop', { offset: 1, 'stop-color': '#e2361a' }));
  defs.appendChild(g); s.insertBefore(defs, s.firstChild);
  s.appendChild(mk('path', { d: 'M17 22c2-7 9-11 15-11s13 4 15 11z', fill: '#fff8ec' }));                  // rice dome
  s.appendChild(mk('path', { d: 'M12 24h40c-1 10-8 16-20 16S13 34 12 24z', fill: '#fff' }));                // bowl
  s.appendChild(mk('path', { d: 'M16 29h32', stroke: '#e2361a', 'stroke-width': 2.4, 'stroke-linecap': 'round' }));
  s.appendChild(mk('circle', { cx: 21, cy: 47, r: 6, fill: '#2a1208', stroke: '#fff', 'stroke-width': 2.6 }));
  s.appendChild(mk('circle', { cx: 43, cy: 47, r: 6, fill: '#2a1208', stroke: '#fff', 'stroke-width': 2.6 }));
  s.appendChild(mk('path', { d: 'M3 20h6M2 27h5M4 34h5', stroke: '#fff', 'stroke-width': 2.4, 'stroke-linecap': 'round', opacity: .8 }));
  s.appendChild(mk('path', { d: 'M27 16l2-3M33 15l1-3M38 17l2-3', stroke: '#e2361a', 'stroke-width': 1.6, 'stroke-linecap': 'round', opacity: .55 }));
  return s;
}
