// Taipei Order 台北外送 — SYSTEMS/UI entry: boot, screens, event wiring, delivery state machine.
// offer → accepted → toRestaurant → atRestaurant → pickedUp → toCustomer → atAddress → delivered

import * as GL from './gloss.js';
import { h, render, S, P, newView, segsText } from './gloss.js';
import { D, loadAll, restaurant, address, vehicle } from './data.js';
import * as ST from './state.js';
import { state } from './state.js';
import * as L from './log.js';
import { makeOffers } from './orders.js';
import { play as playCutscene, route, travelMinutes } from './cutscene.js';
import { openPickup } from './pickup.js';
import { checkDoor, openIntercom, payout, appIcon } from './deliver.js';
import { openCenter, tierProgress } from './test.js';
import { applyWorld, currentVehicle } from './shop.js';
import { initPhone } from './phone.js';

// ---------- stylesheet (in case the page doesn't link it) ----------
(function injectCss() {
  try {
    const href = new URL('../../css/game-ui.css', import.meta.url).href;
    if (![...document.querySelectorAll('link[rel="stylesheet"]')].some(l => l.href === href)) {
      document.head.appendChild(Object.assign(document.createElement('link'), { rel: 'stylesheet', href }));
    }
  } catch (e) { /* ignore */ }
})();

// ---------- World access ----------
const NOOP_WORLD = { ready: Promise.resolve(), goto: () => Promise.resolve(), setInputEnabled() {}, setFurniture() {}, setVehicle() {} };
const W = () => window.World || NOOP_WORLD;
async function waitForWorld(ms = 8000) {
  const t0 = performance.now();
  while (!window.World && performance.now() - t0 < ms) await new Promise(r => setTimeout(r, 50));
  if (!window.World) console.warn('[game] window.World not found — running UI without the 3D world');
  try { await W().ready; } catch (e) { console.warn('[game] World.ready rejected', e); }
}
async function goto(loc, params) {
  state.location = loc;
  ST.changed();
  try { await W().goto(loc, params); } catch (e) { console.error('[game] World.goto failed', loc, e); }
  hud();
}

// ---------- root + input holds ----------
const root = document.getElementById('ui-root') || document.body.appendChild(Object.assign(document.createElement('div'), { id: 'ui-root' }));
root.classList.add('tg-root');
let holds = 0;
function holdInput() {
  let released = false;
  if (holds++ === 0) { try { W().setInputEnabled(false); } catch (e) { /* ignore */ } try { if (document.pointerLockElement) document.exitPointerLock(); } catch (e) { /* ignore */ } }
  document.documentElement.classList.add('tg-ui-open');
  return () => {
    if (released) return;
    released = true;
    if (--holds <= 0) {
      holds = 0;
      document.documentElement.classList.remove('tg-ui-open');
      try { W().setInputEnabled(true); } catch (e) { /* ignore */ }
    }
  };
}
let modalCount = 0;
/** Mount a full-screen overlay; returns close(). Calls World.setInputEnabled(false/true) around it. */
function overlay(el) {
  const release = holdInput();
  modalCount++;
  GL.hideCard();
  root.appendChild(el);
  requestAnimationFrame(() => el.classList.add('is-in'));
  let closed = false;
  return () => {
    if (closed) return;
    closed = true;
    modalCount--;
    GL.hideCard();
    el.classList.remove('is-in');
    el.classList.add('is-out');
    setTimeout(() => el.remove(), 180);
    release();
  };
}

// ---------- toasts ----------
const toastBox = h('div', { class: 'tg-toasts', 'aria-live': 'polite' });
root.appendChild(toastBox);
function toast(segs, en, kind = '') {
  const t = h('div', { class: `tg-toast ${kind ? 'is-' + kind : ''}` }, segs && segs.length ? h('span', { class: 'tg-toast-zh' }, render(segs, { ctx: newView('toast') })) : null, en ? h('span', { class: 'tg-toast-en' }, en) : null);
  toastBox.appendChild(t);
  requestAnimationFrame(() => t.classList.add('is-in'));
  setTimeout(() => { t.classList.remove('is-in'); setTimeout(() => t.remove(), 300); }, kind === 'bad' ? 3200 : 2800);
  while (toastBox.children.length > 3) toastBox.firstChild.remove();
}

// ---------- HUD ----------
const hudEl = h('div', { class: 'tg-hud', hidden: true });
root.appendChild(hudEl);
const OBJ = {
  none: 'Open your phone (P) and take an order',
  accepted: 'Ride to the restaurant — phone → Go, or leave by the door',
  toRestaurant: 'Riding…',
  atRestaurant: 'Go to the counter and pick up your bag (E)',
  pickedUp: 'Deliver it — phone → Go',
  toCustomer: 'Riding…',
  atAddress: 'Read the address and find the right door (E)',
  dayOver: 'Day done — go home and sleep in your bed',
};
function hud() {
  if (!state.started) { hudEl.hidden = true; return; }
  hudEl.hidden = false;
  hudEl.textContent = '';
  const lic = ST.licenseInfo();
  const o = state.order;
  const obj = o ? OBJ[o.phase] : (ST.dayOver() ? OBJ.dayOver : OBJ.none);
  hudEl.append(
    h('div', { class: 'tg-hud-main' },
      h('span', { class: 'tg-hud-icon' }, appIcon(26)),
      h('span', { class: 'tg-hud-day' }, render([S('第'), P(String(state.day)), S('天')], { ctx: 'hud', ruby: false, focusable: false })),
      h('span', { class: 'tg-hud-clock' }, ST.clockText()),
      h('span', { class: 'tg-hud-sep' }),
      h('span', { class: 'tg-hud-money' }, `NT$${state.money.toLocaleString('en-US')}`),
      h('span', { class: 'tg-hud-rating' }, `★${state.rating.toFixed(1)}`),
      h('span', { class: `tg-lic-badge lv${lic.level}` }, render([S(lic.zh)], { ctx: 'hud', ruby: false, focusable: false }))),
    h('div', { class: 'tg-hud-obj' + (o ? ' is-active' : '') }, o ? h('b', null, o.number + ' ') : null, obj));
}

// ---------- gloss hooks (seen / lookup / peek) ----------
function configureGloss() {
  GL.configure({
    chars: D.chars,
    settings: () => state.settings,
    hooks: {
      isPassed: c => ST.isPassed(c),
      onSeen: (c, ctx) => {
        const s = ST.charStat(c);
        s.seen++;
        if (!s.firstSeen) s.firstSeen = new Date().toISOString();
        L.log('char_seen', { char: c, ctx, tier: GL.tierOf(c) ?? null, n: s.seen });
        ST.scheduleSave();
      },
      onLookup: (c, word, ctx) => {
        const s = ST.charStat(c);
        s.lookups++;
        L.log('lookup', { char: c, word, ctx, tier: GL.tierOf(c) ?? null, passed: !!s.passedAt });
        ST.scheduleSave();
      },
      onPeek: (c, ctx) => {
        if (state.money < ST.PEEK_COST) { toast([S('錢'), S('不夠')], 'Not enough money to peek.', 'bad'); return false; }
        ST.addMoney(-ST.PEEK_COST, '偷看', 'Peek');
        ST.charStat(c).peeks++;
        L.log('peek', { char: c, cost: ST.PEEK_COST, ctx, moneyAfter: state.money });
        return true;
      },
      money: () => state.money,
      peekCost: ST.PEEK_COST,
    },
  });
  GL.wire();
}

function charSummary() {
  const set = new Set();
  for (const t of D.chars.tiers) for (const c of t.chars) set.add(c);
  for (const c of Object.keys(state.chars)) set.add(c);
  return [...set].map(c => {
    const s = state.chars[c] || {};
    return { char: c, tier: GL.tierOf(c) ?? '', firstSeen: s.firstSeen || '', seenCount: s.seen || 0, lookupCount: s.lookups || 0, peekCount: s.peeks || 0, testCorrect: s.testCorrect || 0, testTotal: s.testTotal || 0, passedAt: s.passedAt || '' };
  });
}

// ---------- offers / orders ----------
function refreshOffers(manual) {
  if (ST.dayOver()) { state.offers = []; ST.changed(); return; }
  if (manual) ST.advance(5);
  state.offers = makeOffers();
  state.offersBatch++;
  for (const o of state.offers) {
    L.log('order_offer', { orderId: o.id, batch: state.offersBatch, restaurantId: o.restaurantId, addressId: o.addressId, noteId: o.noteId, lines: o.lines.length, base: o.base, manual: !!manual });
  }
  ST.changed();
}

function expectedMinutes(o) {
  const sp = currentVehicle().speed || 1;
  return travelMinutes(route(state.location, `shop:${o.restaurantId}`).length, sp) + travelMinutes(route(`shop:${o.restaurantId}`, `alley:${o.addressId}`).length, sp) + 8;
}

function accept(offerId) {
  const o = state.offers.find(x => x.id === offerId);
  if (!o || state.order) return;
  o.phase = 'accepted';
  o.acceptedAt = state.clock;
  o.acceptedMs = performance.now();
  o.expectedMin = expectedMinutes(o);
  state.order = o;
  state.offers = [];
  L.log('order_accept', { orderId: o.id, restaurantId: o.restaurantId, addressId: o.addressId, noteId: o.noteId, base: o.base, number: o.number, expectedMin: o.expectedMin });
  ST.changed();
  toast([S('接單'), P('！')], `${o.number} accepted. Tap Go to ride to ${restaurant(o.restaurantId).nameEn}.`, 'ok');
  phone.refresh();
}

let riding = false;
async function ride(from, to, title, toLabel) {
  riding = true;
  const v = currentVehicle();
  const release = holdInput();
  modalCount++;
  try {
    const res = await playCutscene({ from, to, speed: v.speed || 1, vehicleKind: /scooter|機車/i.test(v.id + (v.nameEn || '')) ? 'scooter' : 'bike', title, toLabel, startClock: state.clock, layer: root, seconds: v.rideSeconds });
    ST.advance(res.minutes);
    if (v.costPerRide) ST.addMoney(-v.costPerRide, v.id === 'e-scooter' ? '換電' : '油錢', v.id === 'e-scooter' ? 'Battery swap' : 'Gas');
    return res;
  } finally {
    modalCount--;
    release();
    riding = false;
  }
}

async function depart() {
  const o = state.order;
  if (!o || riding) return;
  phone.close();
  if (o.phase === 'accepted' || o.phase === 'toRestaurant') {
    const r = restaurant(o.restaurantId);
    o.phase = 'toRestaurant'; ST.changed();
    if (state.location !== `shop:${r.id}`) await ride(state.location, `shop:${r.id}`, r.name, r.name);
    o.phase = 'atRestaurant'; ST.changed();
    await goto(`shop:${r.id}`);
    toast([S('櫃台')], 'Walk to the counter and press E to pick up.', '');
  } else if (o.phase === 'pickedUp' || o.phase === 'toCustomer') {
    const a = address(o.addressId);
    o.phase = 'toCustomer'; ST.changed();
    await ride(state.location, `alley:${a.id}`, a.laneSign && a.laneSign.length ? GL.asSegs(a.laneSign) : [S('客人')], [S('客人')]);
    o.phase = 'atAddress'; ST.changed();
    await goto(`alley:${a.id}`, { address: a });
    toast([S('地址')], 'Read the address on your phone and find the right door.', '');
  }
  hud();
}

async function travel(loc) {
  if (riding || state.location === loc) return;
  const o = state.order;
  if (o && (o.phase === 'atAddress' || o.phase === 'toCustomer' || o.phase === 'toRestaurant')) { toast(null, 'Finish this delivery first.', 'bad'); return; }
  phone.close();
  const label = loc === 'apartment' ? [S('回家')] : loc === 'learning-center' ? [S('城南華語中心')] : loc.startsWith('shop:') ? restaurant(loc.slice(5)).name : [S('目的地')];
  await ride(state.location, loc, label, label);
  if (o && o.phase === 'accepted' && loc === `shop:${o.restaurantId}`) o.phase = 'atRestaurant';
  await goto(loc);
}

async function doPickup(rid) {
  const o = state.order;
  if (!o) { toast([S('沒有'), S('訂單')], 'No order to pick up — check Orders on your phone.', 'bad'); return; }
  if (o.restaurantId !== rid) { toast([S('不是這家')], `Wrong shop — your order is from ${restaurant(o.restaurantId).nameEn}.`, 'bad'); return; }
  if (!['accepted', 'toRestaurant', 'atRestaurant'].includes(o.phase)) { toast(null, 'You already picked up this order.', ''); return; }
  o.phase = 'atRestaurant';
  await openPickup(o, appApi);
  o.phase = 'pickedUp';
  o.pickedAt = state.clock;
  ST.changed();
  toast([S('取餐'), P('！')], 'Got it. Phone → Go to deliver.', 'ok');
  setTimeout(() => phone.open('orders'), 500);
}

let doorBusy = false;
async function doDoor(n) {
  const o = state.order;
  if (!o || doorBusy) return;
  if (o.phase !== 'atAddress' || state.location !== `alley:${o.addressId}`) return;
  doorBusy = true;
  try {
    if (!checkDoor(o, n, appApi)) return;
    const res = await openIntercom(o, appApi);
    o.phase = 'delivered';
    const pay = await payout(o, res, appApi);
    state.order = null;
    ST.changed(); ST.save();
    refreshOffers(false);
    if (ST.dayOver()) toast([S('今天'), S('辛苦了')], 'That\'s 8 deliveries — head home and sleep.', 'ok');
    else toast([S('新訂單')], 'New orders in the app.', '');
    hud();
    return pay;
  } finally { doorBusy = false; }
}

// ---------- confirm ----------
function confirmDialog(segs, en, okLabel, cancelLabel = 'Cancel') {
  return new Promise(resolve => {
    const ctx = newView('confirm');
    const ok = h('button', { type: 'button', class: 'tg-btn tg-btn-primary' }, render([S('確定')], { ctx, focusable: false }), ` ${okLabel}`);
    const no = h('button', { type: 'button', class: 'tg-btn' }, render([S('取消')], { ctx, focusable: false }), ` ${cancelLabel}`);
    const el = h('div', { class: 'tg-screen tg-confirm', role: 'alertdialog', 'aria-modal': 'true' },
      h('div', { class: 'tg-panel tg-confirm-panel' }, h('div', { class: 'tg-confirm-zh' }, render(segs, { ctx })), h('p', null, en), h('div', { class: 'tg-row-end' }, no, ok)));
    const close = overlay(el);
    ok.addEventListener('click', () => { close(); resolve(true); });
    no.addEventListener('click', () => { close(); resolve(false); });
    el.addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); close(); resolve(false); } });
    ok.focus();
  });
}

async function sleep() {
  if (state.order) { toast(null, 'Finish your order before sleeping.', 'bad'); return; }
  const rent = D.shop.dailyRent || ST.RENT;
  const ok = await confirmDialog([S('睡覺'), P('？')], `End day ${state.day} and sleep. Rent NT$${rent} is paid tonight.`, 'Sleep');
  if (!ok) return;
  L.log('day_end', { day: state.day, deliveries: state.deliveriesToday, earned: state.earnedToday || 0, money: state.money });
  ST.sleep(rent);
  ST.save();
  await dayCard();
  refreshOffers(false);
  hud();
}

function dayCard() {
  return new Promise(resolve => {
    const ctx = newView('daycard');
    const el = h('div', { class: 'tg-screen tg-daycard' },
      h('div', { class: 'tg-daycard-in' },
        h('div', { class: 'tg-daycard-day' }, render([S('第'), P(String(state.day)), S('天')], { ctx })),
        h('div', { class: 'tg-daycard-sub' }, `Day ${state.day} · ${ST.clockText()} · NT$${state.money}`)));
    const close = overlay(el);
    setTimeout(() => { close(); resolve(); }, 1700);
  });
}

// ---------- settings / research ----------
function setSetting(key, val) {
  state.settings[key] = val;
  L.log('setting_change', { key, value: val });
  ST.changed(); ST.save();
  phone.refresh();
  hud();
}
async function setConsent(on, source) {
  if (!on && state.settings.consent === true) L.log('consent', { granted: false, source });
  state.settings.consent = !!on;
  L.setEnabled(!!on, { source, readingMode: state.settings.reading });
  if (!on) await L.flush();
  ST.changed(); ST.save();
  phone.refresh();
}
async function exportData() {
  const data = await L.exportAll();
  toast([S('匯出')], `Exported ${data.eventCount} events + ${data.charSummary.length}-row character table.`, 'ok');
  return data;
}
async function clearResearch() {
  const ok = await confirmDialog([S('刪除'), S('資料'), P('？')], 'Delete all research events stored on this device? Your game save is kept.', 'Delete');
  if (!ok) return;
  await L.clearAll();
  toast([S('刪除')], 'Research data deleted.', '');
}
async function resetGame() {
  const ok = await confirmDialog([S('重新開始'), P('？')], 'Reset the game? Money, furniture, license and character progress go back to the start.', 'Reset');
  if (!ok) return;
  L.log('setting_change', { key: 'reset', value: true });
  await L.flush();
  ST.reset();
  location.reload();
}

const appApi = {
  root, overlay, holdInput, toast,
  accept, depart, travel, refreshOffers, setSetting, setConsent, exportData, clearResearch, resetGame,
  leaveCenter: () => { if (state.location === 'learning-center') goto('shop:learning-center'); },
};
const phone = initPhone(appApi);

// ---------- intro screens ----------
function titleScreen(hasSave) {
  return new Promise(resolve => {
    const ctx = newView('title');
    const start = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-xl' }, render([S(hasSave ? '繼續' : '開始')], { ctx, focusable: false }), hasSave ? ' Continue' : ' Start');
    const el = h('div', { class: 'tg-screen tg-title' },
      h('div', { class: 'tg-title-bg', 'aria-hidden': 'true' }),
      h('div', { class: 'tg-title-in' },
        h('div', { class: 'tg-title-logo' }, appIcon(88)),
        h('h1', { class: 'tg-title-zh' }, render([S('台北外送', 'Taipei delivery')], { ctx })),
        h('div', { class: 'tg-title-en' }, 'Taipei Order'),
        h('p', { class: 'tg-title-tag' }, 'Read Chinese. Deliver food. Pay the rent.'),
        start,
        hasSave ? h('div', { class: 'tg-title-save' }, `Day ${state.day} · NT$${state.money.toLocaleString('en-US')} · ${ST.licenseInfo().en} license`) : null,
        h('p', { class: 'tg-title-help' }, 'Hover or tap any Chinese word for its reading and meaning.')));
    const close = overlay(el);
    start.addEventListener('click', () => { close(); resolve(); });
    start.focus();
  });
}

function storyScreen() {
  return new Promise(resolve => {
    const ctx = newView('story');
    const story = [
      [S('你'), S('剛'), S('搬到'), S('台北'), P('。')],
      [S('房租'), S('很'), S('貴'), P('，'), S('錢包'), S('很'), S('空'), P('。')],
      [S('你'), S('找到'), S('一份'), S('工作'), P('：'), S('飯到了'), S('外送員'), P('。')],
      [S('看懂'), S('中文'), P('，'), S('就'), S('能'), S('賺錢'), P('！')],
    ];
    const en = h('p', { class: 'tg-story-en', hidden: true }, 'You just moved to Taipei. Rent is expensive and your wallet is empty. You found a job: delivery rider for Fan Dao Le. If you can read Chinese, you can earn money!');
    const showEn = h('button', { type: 'button', class: 'tg-btn tg-btn-ghost tg-btn-sm' }, 'Show English');
    showEn.addEventListener('click', () => { en.hidden = !en.hidden; showEn.textContent = en.hidden ? 'Show English' : 'Hide English'; });
    const go = h('button', { type: 'button', class: 'tg-btn tg-btn-primary tg-btn-wide' }, render([S('好')], { ctx, focusable: false }), ' Let\'s go');
    const el = h('div', { class: 'tg-screen tg-story' },
      h('div', { class: 'tg-panel tg-story-panel' },
        h('div', { class: 'tg-kicker' }, render([S('故事')], { ctx }), h('span', { class: 'tg-en' }, ' Story')),
        ...story.map(line => h('p', { class: 'tg-story-line' }, render(line, { ctx }))),
        en,
        h('div', { class: 'tg-story-tips' },
          h('div', null, h('b', null, 'Hover / tap'), ' a word → reading, meaning, characters.'),
          h('div', null, h('b', null, 'P'), ' or the phone button → your phone. ', h('b', null, 'E'), ' → interact.'),
          h('div', null, 'Characters you see are counted. Pass tests at the learning center to lock them and earn more.')),
        h('div', { class: 'tg-row-between' }, showEn, go)));
    const close = overlay(el);
    go.addEventListener('click', () => { close(); resolve(); });
    go.focus();
  });
}

function consentScreen() {
  return new Promise(resolve => {
    const ctx = newView('consent');
    const allow = h('button', { type: 'button', class: 'tg-btn tg-btn-primary', 'data-consent': 'allow' }, 'Allow');
    const no = h('button', { type: 'button', class: 'tg-btn', 'data-consent': 'decline' }, 'No thanks');
    const el = h('div', { class: 'tg-screen tg-consent' },
      h('div', { class: 'tg-panel tg-consent-panel' },
        h('div', { class: 'tg-kicker' }, render([S('研究同意')], { ctx }), h('span', { class: 'tg-en' }, ' Research consent')),
        h('h2', { class: 'tg-h2' }, 'Help research on learning to read Chinese?'),
        h('ul', { class: 'tg-consent-list' },
          h('li', null, 'The game can record ', h('b', null, 'anonymous learning data'), ': which characters you see, look up, peek at, and how you answer tests and deliveries.'),
          h('li', null, 'It ', h('b', null, 'stays on this device'), ' (in your browser). Nothing is sent anywhere.'),
          h('li', null, 'No name, no account — just a random ID.'),
          h('li', null, 'You can ', h('b', null, 'export'), ' it yourself (phone → Settings) to share with a researcher, turn it off, or delete it at any time.'),
          h('li', null, 'The game works exactly the same either way.')),
        h('div', { class: 'tg-row-end' }, no, allow)));
    const close = overlay(el);
    allow.addEventListener('click', () => { close(); resolve(true); });
    no.addEventListener('click', () => { close(); resolve(false); });
    allow.focus();
  });
}

// ---------- events from WORLD ----------
window.addEventListener('game:interact', e => {
  const id = e.detail && e.detail.id;
  if (!id || !state.started || modalCount > 0 || riding) return;
  if (phone.isOpen()) phone.close();
  if (id === 'bed') sleep();
  else if (id === 'door') {
    const o = state.order;
    if (o && (o.phase === 'accepted' || o.phase === 'pickedUp')) depart();
    else phone.open(o ? 'orders' : (ST.dayOver() ? 'orders' : 'map'));
  } else if (id.startsWith('counter:')) doPickup(id.slice(8));
  else if (id === 'learning-center') goto('learning-center');
  else if (id === 'exit') goto('shop:learning-center');
  else if (id === 'test-desk') openCenter(appApi);
  else if (id.startsWith('door:')) doDoor(Number(id.slice(5)));
});
window.addEventListener('game:phone', () => {
  if (!state.started || riding) return;
  if (modalCount > 0 && !phone.isOpen()) return;
  phone.toggle();
});
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && phone.isOpen() && !e.defaultPrevented) { phone.close(); }
});

ST.onChange(() => { hud(); phone.refresh(); });

// ---------- boot ----------
async function boot() {
  const loading = h('div', { class: 'tg-screen tg-loading is-in' }, h('div', { class: 'tg-loading-in' }, appIcon(64), h('div', null, '載入中… Loading')));
  root.appendChild(loading);
  const hadSave = ST.load();
  const [{ missing }] = await Promise.all([loadAll(), waitForWorld()]);
  loading.remove();
  if (missing.length) console.error('[game] missing data:', missing.join(', '));
  if (!hadSave && D.shop.startingMoney) state.money = D.shop.startingMoney;
  configureGloss();
  L.setSummaryProvider(charSummary);
  if (state.settings.consent === true) L.setEnabled(true, { source: 'resume', readingMode: state.settings.reading });

  await titleScreen(hadSave && state.started);
  if (!state.started) await storyScreen();
  if (state.settings.consent == null) {
    const ok = await consentScreen();
    state.settings.consent = ok;
    if (ok) L.setEnabled(true, { source: 'first-run', readingMode: state.settings.reading });
  }
  const first = !state.started;
  state.started = true;
  // resume mid-ride phases safely
  const o = state.order;
  if (o) { if (o.phase === 'toRestaurant') o.phase = 'accepted'; if (o.phase === 'toCustomer') o.phase = 'pickedUp'; if (o.phase === 'delivered') state.order = null; }
  ST.changed(); ST.save();
  applyWorld();
  let loc = first ? 'apartment' : (state.location || 'apartment');
  let params;
  if (loc.startsWith('alley:')) { const a = address(loc.slice(6)); if (a) params = { address: a }; else loc = 'apartment'; }
  if (loc.startsWith('shop:') && !restaurant(loc.slice(5)) && loc !== 'shop:learning-center') loc = 'apartment';
  await goto(loc, params);
  if (!state.offers.length && !state.order) refreshOffers(false);
  hud();
  toast([S('飯到了')], first ? 'Press P (or tap the phone button) to see your first orders.' : 'Welcome back.', 'ok');
}

// Debug/test hook (read-only use in tests)
window.__taipeiOrder = { state: () => state, D, log: L, phone, app: appApi, tierProgress };

boot().catch(e => console.error('[game] boot failed', e));
