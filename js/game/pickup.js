// Taipei Order — pickup counter: several bagged orders with printed slips; read and pick yours.

import { h, render, S, P, newView, segsText } from './gloss.js';
import { restaurant, address, note } from './data.js';
import { makeBags, lineSegs, orderOptSegs, customerSegs } from './orders.js';
import { log } from './log.js';
import { advance, nudgeRating } from './state.js';

export function slipEl(slip, r, ctx, opts = {}) {
  const el = h('div', { class: 'tg-slip' + (opts.big ? ' is-big' : '') },
    h('div', { class: 'tg-slip-head' },
      h('span', { class: 'tg-slip-brand' }, render(r.name, { ctx, ruby: opts.ruby })),
      h('span', { class: 'tg-slip-no' }, slip.number)),
    h('div', { class: 'tg-slip-rule' }));
  for (const l of slip.lines) el.appendChild(h('div', { class: 'tg-slip-line' }, render(lineSegs(l, r, slip.qtyStyle), { ctx, ruby: opts.ruby, bare: opts.bare })));
  const oo = orderOptSegs(slip, r);
  if (oo) el.appendChild(h('div', { class: 'tg-slip-line is-opts' }, render(oo, { ctx, ruby: opts.ruby, bare: opts.bare })));
  if (slip.customer) el.appendChild(h('div', { class: 'tg-slip-cust' }, render(slip.customer, { ctx, ruby: opts.ruby, bare: opts.bare })));
  el.appendChild(h('div', { class: 'tg-slip-foot' },
    h('span', null, render([S('飯到了'), P(' '), S('外送')], { ctx, ruby: false, bare: opts.bare })),
    h('span', { class: 'tg-slip-barcode', 'aria-hidden': 'true' })));
  return el;
}

/**
 * Open the counter. Resolves when the right bag is picked: { attempts, ms }.
 * app: { overlay(el) → close fn, toast(segs,en,kind), clock }
 */
export function openPickup(order, app) {
  return new Promise(resolve => {
    const r = restaurant(order.restaurantId);
    const a = address(order.addressId);
    const ctx = newView(`pickup:${order.id}`);
    const bags = makeBags(order);
    if (window.__taipeiOrder) window.__taipeiOrder.lastBags = bags; // test hook
    const t0 = performance.now();
    let attempts = 0;
    let lastT = t0;

    const mine = h('div', { class: 'tg-pk-mine' },
      h('div', { class: 'tg-pk-mine-h' }, render([S('你的訂單')], { ctx }), h('span', { class: 'tg-en' }, ' Your order'), h('b', { class: 'tg-pk-no' }, order.number)),
      ...order.lines.map(l => h('div', { class: 'tg-pk-mine-line' }, render(lineSegs(l, r), { ctx }))),
      orderOptSegs(order, r) ? h('div', { class: 'tg-pk-mine-line' }, render(orderOptSegs(order, r), { ctx })) : null,
      h('div', { class: 'tg-pk-mine-cust' }, render(customerSegs(a), { ctx })));

    const grid = h('div', { class: 'tg-pk-grid' });
    const status = h('div', { class: 'tg-pk-status', 'aria-live': 'polite' });
    let done = false;
    bags.forEach((bag, i) => {
      const take = h('button', { type: 'button', class: 'tg-btn tg-pk-take' }, render([S('拿這袋')], { ctx, focusable: false }), h('span', { class: 'tg-en' }, ' Take'));
      const card = h('div', { 'data-bag': bag.id, class: 'tg-bag', style: { '--tilt': `${(i % 3 - 1) * 1.4}deg` } },
        h('div', { class: 'tg-bag-top', 'aria-hidden': 'true' }),
        slipEl(bag, r, ctx, { ruby: false }),
        take);
      take.addEventListener('click', () => {
        if (done || card.classList.contains('is-wrong')) return;
        attempts++;
        const now = performance.now();
        log('pickup_attempt', { orderId: order.id, correct: bag.correct, chosenId: bag.id, diff: bag.diff, ms: Math.round(now - lastT), attempt: attempts });
        lastT = now;
        if (bag.correct) {
          done = true;
          card.classList.add('is-right');
          status.textContent = '';
          status.appendChild(render([S('對了')], { ctx })); status.append(' That\'s your order!');
          status.className = 'tg-pk-status is-ok';
          setTimeout(() => { close(); resolve({ attempts, ms: Math.round(now - t0) }); }, 900);
        } else {
          order.errors++; order.errorKinds.push('pickup');
          card.classList.add('is-wrong');
          take.disabled = true;
          advance(2);
          nudgeRating(-0.1);
          status.textContent = '';
          status.appendChild(render([S('拿錯了')], { ctx })); status.append(` Not yours — the clerk sighs. (+2 min, rating −0.1)`);
          status.className = 'tg-pk-status is-bad';
        }
      });
      grid.appendChild(card);
    });

    const el = h('div', { class: 'tg-screen tg-pickup', role: 'dialog', 'aria-label': 'Pickup counter' },
      h('div', { class: 'tg-panel tg-pk-panel' },
        h('header', { class: 'tg-pk-head' },
          h('div', null,
            h('div', { class: 'tg-kicker' }, render([S('櫃台'), P(' · '), S('取餐')], { ctx }), h('span', { class: 'tg-en' }, ' Counter · pick up')),
            h('h2', { class: 'tg-h2' }, render(r.name, { ctx }))),
          mine),
        h('p', { class: 'tg-pk-hint' }, render([S('請選'), S('你的訂單')], { ctx }), h('span', { class: 'tg-en' }, ' — read the slips. Only one bag is yours.')),
        grid, status));
    const close = app.overlay(el);
  });
}
