// Taipei Order — 購物 shop app: vehicles + apartment furniture (data/shop.json).

import { h, render, S, P, segsText } from './gloss.js';
import { D, vehicle } from './data.js';
import { log } from './log.js';
import { state, addMoney, changed } from './state.js';

export function applyWorld() {
  const W = window.World;
  if (!W) return;
  try { W.setFurniture && W.setFurniture(state.furniture.slice()); } catch (e) { console.warn('[shop] setFurniture failed', e); }
  try { W.setVehicle && W.setVehicle(state.vehicle || null); } catch (e) { console.warn('[shop] setVehicle failed', e); }
}

export function currentVehicle() { return vehicle(state.vehicle) || { id: 'bike', speed: 1 }; }

export function buy(kind, item, app) {
  if (state.money < item.price) { app.toast([S('錢'), P(' '), S('不夠')], `Not enough money — NT$${item.price} needed.`, 'bad'); return false; }
  addMoney(-item.price, segsText(item.name), item.nameEn);
  if (kind === 'vehicle') { if (!state.ownedVehicles.includes(item.id)) state.ownedVehicles.push(item.id); state.vehicle = item.id; }
  else if (!state.furniture.includes(item.id)) state.furniture.push(item.id);
  log('purchase', { kind, itemId: item.id, price: item.price, moneyAfter: state.money });
  changed();
  applyWorld();
  app.toast([S('買'), P(' '), ...item.name], `Bought: ${item.nameEn}`, 'ok');
  return true;
}

export function renderShop(body, ctx, app, rerender) {
  const sec = (segs, en, kind, list) => {
    const wrap = h('section', { class: 'tg-shop-sec' }, h('h3', { class: 'tg-app-h3' }, render(segs, { ctx }), h('span', { class: 'tg-en' }, ` ${en}`)));
    for (const it of list) {
      const owned = kind === 'vehicle' ? state.ownedVehicles.includes(it.id) || it.start : state.furniture.includes(it.id);
      const inUse = kind === 'vehicle' && state.vehicle === it.id;
      let btn;
      if (inUse) btn = h('span', { class: 'tg-pill is-on' }, render([S('使用中')], { ctx, focusable: false }), ' In use');
      else if (owned && kind === 'vehicle') btn = h('button', { type: 'button', class: 'tg-btn tg-btn-sm', onclick: () => { state.vehicle = it.id; changed(); applyWorld(); log('setting_change', { key: 'vehicle', value: it.id }); rerender(); } }, render([S('使用')], { ctx, focusable: false }), ' Use');
      else if (owned) btn = h('span', { class: 'tg-pill' }, render([S('已擁有')], { ctx, focusable: false }), ' Owned');
      else btn = h('button', { type: 'button', class: 'tg-btn tg-btn-sm tg-btn-primary', disabled: state.money < it.price ? true : null, onclick: () => { if (buy(kind, it, app)) rerender(); } },
        render([S('買')], { ctx, focusable: false }), ` NT$${it.price.toLocaleString('en-US')}`);
      btn.dataset && (btn.dataset.item = it.id);
      const speed = kind === 'vehicle' ? h('span', { class: 'tg-shop-speed' }, `${it.speed}× speed`) : null;
      wrap.appendChild(h('div', { class: 'tg-shop-item' + (owned ? ' is-owned' : '') },
        h('div', { class: `tg-shop-ic tg-ic-${kind}`, 'aria-hidden': 'true' }, shopGlyph(kind, it)),
        h('div', { class: 'tg-shop-txt' }, h('div', { class: 'tg-shop-name' }, render(it.name, { ctx })), h('div', { class: 'tg-shop-en' }, it.nameEn, speed ? ' · ' : '', speed)),
        btn));
    }
    return wrap;
  };
  body.append(
    h('div', { class: 'tg-shop-bal' }, h('span', { class: 'tg-muted' }, 'Balance'), h('b', null, `NT$${state.money.toLocaleString('en-US')}`)),
    sec([S('交通工具')], 'Vehicles — faster rides', 'vehicle', D.shop.vehicles),
    sec([S('家具')], 'Furniture for your apartment', 'furniture', D.shop.furniture));
}

function shopGlyph(kind, it) {
  // simple monogram tile: first Chinese char of the name
  const c = (segsText(it.name).match(/[㐀-鿿]/) || ['?'])[0];
  return h('span', { lang: 'zh-Hant-TW' }, c);
}
