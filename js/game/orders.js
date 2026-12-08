// Taipei Order — order offers (data/orders.json rules), printed slips + one-difference distractors, pay.

import { D, restaurant, address, note } from './data.js';
import { S, P, ZN, asSegs, segsText } from './gloss.js';
import { state, licenseInfo, isNight } from './state.js';
import { route } from './cutscene.js';

const rnd = n => Math.floor(Math.random() * n);
const pick = a => a[rnd(a.length)];
const shuffle = a => { for (let i = a.length - 1; i > 0; i--) { const j = rnd(i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };
/** weighted pick from {key: weight} restricted to allowed keys */
function wpick(weights, allowed) {
  const keys = (allowed || Object.keys(weights || {})).filter(k => (weights && weights[k] != null ? Number(weights[k]) : 1) > 0);
  if (!keys.length) return allowed && allowed.length ? pick(allowed) : null;
  const tot = keys.reduce((s, k) => s + (weights && weights[k] != null ? Number(weights[k]) : 1), 0);
  let x = Math.random() * tot;
  for (const k of keys) { x -= (weights && weights[k] != null ? Number(weights[k]) : 1); if (x <= 0) return k; }
  return keys[keys.length - 1];
}
const rules = r => (D.orders.rules && D.orders.rules[r.id]) || (D.orders.perRestaurant && D.orders.perRestaurant[r.id]) || {};

// ---------- options ----------
/** Option list of a kind for a restaurant ({id,label:[Seg],en}[]) */
export function optList(r, kind) {
  const src = (r.options && r.options[kind]) || (D.orders.options && D.orders.options[kind]) || [];
  return (Array.isArray(src) ? src : []).map((o, i) => ({ ...o, id: o.id || `o${i}`, label: asSegs(o.label), en: o.en || '' })).filter(o => o.label.length);
}
const optBy = (r, kind, id) => optList(r, kind).find(o => o.id === id);
const itemOf = (r, id) => r.items.find(i => i.id === id);
function sizesOf(item) { return Array.isArray(item.sizes) && item.sizes.length ? item.sizes : null; }
/** Per-line option kinds for an item: milkshack uses rules.perLine (size/sugar/ice) */
function lineKinds(r) {
  const rl = rules(r);
  if (Array.isArray(rl.perLine)) return rl.perLine.filter(k => optList(r, k).length);
  return ['size', 'sugar', 'ice'].filter(k => optList(r, k).length);
}
function iceAllowed(r, item) {
  const l = optList(r, 'ice').map(o => o.id);
  return item.coldOnly ? l.filter(id => id !== 'hot') : l;
}
function makeLine(r, item) {
  const rl = rules(r);
  const opts = {};
  for (const k of lineKinds(r)) {
    if (k === 'size') { const s = sizesOf(item); const all = optList(r, 'size').map(o => o.id); const ok = s ? all.filter(x => s.includes(x)) : all; if (ok.length) opts.size = pick(ok); }
    else if (k === 'sugar') opts.sugar = wpick(rl.sugarWeights, optList(r, 'sugar').map(o => o.id));
    else if (k === 'ice') opts.ice = wpick(rl.iceWeights, iceAllowed(r, item));
    else { const l = optList(r, k).map(o => o.id); if (l.length) opts[k] = pick(l); }
  }
  const lq = rl.lineQty;
  const qty = lq ? Number(wpick(lq)) || 1 : 1 + (Math.random() < 0.25 ? 1 : 0);
  return { itemId: item.id, qty, opts };
}

// ---------- generation ----------
let seq = 0;
function orderNumber() {
  const cfg = D.orders.orderNumber || {};
  const letters = Array.isArray(cfg.letters) && cfg.letters.length ? cfg.letters : ['A', 'B', 'C'];
  const min = Number(cfg.min) || 10, max = Number(cfg.max) || 99;
  return `#${pick(letters)}${min + rnd(max - min + 1)}`;
}

export function eligibleRestaurants() {
  return D.restaurants.filter(r => r.licenseRequired <= state.license && r.items.length);
}

export function customerSegs(a) {
  if (a.customer && Array.isArray(a.customer.name) && a.customer.name.length) return asSegs(a.customer.name);
  const sur = a.customer.surname.length ? a.customer.surname : [S('陳')];
  const title = a.customer.titleSegs && a.customer.titleSegs.length ? asSegs(a.customer.titleSegs) : [S(a.customer.title || '先生')];
  return [...sur, ...title];
}

function notesFor(r, a) {
  return D.notes.filter(n => (!Array.isArray(n.restaurants) || n.restaurants.includes(r.id)) && (n.floor == null || Number(n.floor) === Number(a.floor)));
}

export function payFor(r, lines, dist) {
  const p = D.orders.pay || {};
  const per = p.perMapUnits || { units: 100, ntd: 5 };
  let base = (r.payBase || 70) + (Number(p.perExtraLine) || 10) * Math.max(0, lines.length - 1) + Math.floor(dist / (Number(per.units) || 100)) * (Number(per.ntd) || 5);
  return Math.max(Number(p.min) || 60, Math.min(Number(p.max) || 120, Math.round(base)));
}

export function generateOrder(r, usedAddr = new Set()) {
  const rl = rules(r);
  const min = Number(rl.itemsMin) || 1, max = Math.min(Number(rl.itemsMax) || 2, r.items.length);
  const nLines = Math.max(min, Math.min(max, wpick({ 1: 5, 2: 3.5, 3: 1.5 }, ['1', '2', '3'].filter(k => k <= max)) | 0 || 1));
  const chosen = [];
  if (Array.isArray(rl.mustInclude) && rl.mustInclude.length) {
    const must = r.items.filter(i => rl.mustInclude.includes(i.id));
    if (must.length) chosen.push(pick(must));
  }
  for (const it of shuffle(r.items.slice())) { if (chosen.length >= nLines) break; if (!chosen.includes(it)) chosen.push(it); }
  const lines = chosen.map(it => makeLine(r, it));
  if (rl.maxCups) { let tot = lines.reduce((s, l) => s + l.qty, 0); for (const l of lines) while (tot > rl.maxCups && l.qty > 1) { l.qty--; tot--; } }
  const orderOpts = {};
  if (Array.isArray(rl.perOrder)) {
    for (const k of rl.perOrder) {
      if (k === 'spice') { const l = optList(r, 'spice').map(o => o.id); if (l.length) orderOpts.spice = wpick(rl.spiceWeights, l); }
      else if (k === 'addons') { orderOpts.addons = optList(r, 'addons').filter(o => Math.random() < ((rl.addonChance && rl.addonChance[o.id]) ?? 0.3)).map(o => o.id); }
    }
  }
  const addrs = D.addresses.filter(a => !usedAddr.has(a.id));
  const a = pick(addrs.length ? addrs : D.addresses);
  const chance = D.orders.noteChance != null ? Number(D.orders.noteChance) : 0.6;
  const ns = notesFor(r, a);
  const n = ns.length && Math.random() < chance ? pick(ns) : null;
  const slipCfg = D.orders.slip || {};
  const custChance = slipCfg.customerChance != null ? Number(slipCfg.customerChance) : 0.6;
  const qs = D.orders.quantityStyle || { zh: 0.6, x: 0.4 };
  const dist = route(`shop:${r.id}`, `alley:${a.id}`).length;
  return {
    id: `o${Date.now().toString(36)}${(++seq).toString(36)}`,
    number: orderNumber(),
    restaurantId: r.id,
    addressId: a.id,
    noteId: n ? n.id : null,
    lines,
    orderOpts,
    qtyStyle: Math.random() < (Number(qs.zh) || 0.6) / ((Number(qs.zh) || 0.6) + (Number(qs.x) || 0.4)) ? 'zh' : 'x',
    showCustomer: Math.random() < custChance,
    base: payFor(r, lines, dist),
    dist,
    phase: 'offer',
    errors: 0,
    errorKinds: [],
  };
}

export function makeOffers(count) {
  const n = count || Number(D.orders.offersPerRefresh) || 3;
  const rs = eligibleRestaurants();
  if (!rs.length || !D.addresses.length) return [];
  const used = new Set();
  const out = [];
  const w = D.orders.restaurantWeights || {};
  for (let i = 0; i < n; i++) {
    const id = wpick(w, rs.map(r => r.id));
    const r = rs.find(x => x.id === id) || pick(rs);
    const o = generateOrder(r, used);
    used.add(o.addressId);
    out.push(o);
  }
  return out;
}

// ---------- segs ----------
function qtySegs(item, qty, style) {
  if (style === 'x') return qty > 1 ? [P(`×${qty}`)] : [];
  const mw = item.mw || item.measure || '份';
  const qw = D.orders.quantityWords && D.orders.quantityWords[mw] && D.orders.quantityWords[mw][String(qty)];
  if (qw) return asSegs(qw);
  return [ZN(qty, mw)];
}
const join = parts => { const o = []; for (const p of parts) { if (!p || !p.length) continue; if (o.length) o.push(P(' ')); o.push(...p); } return o; };

/** One printed line for an order line. style: 'zh' (兩杯) or 'x' (×2) */
export function lineSegs(line, r, style = 'zh') {
  const item = itemOf(r, line.itemId);
  if (!item) return [P('?')];
  const fmt = (D.orders.slip && D.orders.slip.itemLine && D.orders.slip.itemLine[r.id]) || ['name', ...lineKinds(r), 'qty'];
  const parts = [];
  for (const f of fmt) {
    if (f === 'name') parts.push(item.name);
    else if (f === 'slipName') parts.push(item.slip && item.slip.length ? asSegs(item.slip) : item.name);
    else if (f === 'qty') parts.push(qtySegs(item, line.qty, style));
    else if (line.opts && line.opts[f] != null) { const o = optBy(r, f, line.opts[f]); if (o) parts.push(o.label); }
  }
  return join(parts);
}
/** The whole-order options line (e.g. 鹽酥雞: 小辣 加九層塔) or null */
export function orderOptSegs(order, r) {
  const fmt = D.orders.slip && D.orders.slip.orderOptionsLine && D.orders.slip.orderOptionsLine[r.id];
  if (!fmt || !order.orderOpts) return null;
  const parts = [];
  for (const f of fmt) {
    if (f === 'addons') for (const id of order.orderOpts.addons || []) { const o = optBy(r, 'addons', id); if (o) parts.push(o.label); }
    else if (order.orderOpts[f] != null) { const o = optBy(r, f, order.orderOpts[f]); if (o) parts.push(o.label); }
  }
  return parts.length ? join(parts) : null;
}

export function lineEn(line, r) {
  const item = itemOf(r, line.itemId);
  if (!item) return '';
  const o = Object.entries(line.opts || {}).map(([k, id]) => (optBy(r, k, id) || {}).en).filter(Boolean);
  return `${line.qty} × ${item.slipEn || item.nameEn || segsText(item.name)}${o.length ? ' (' + o.join(', ') + ')' : ''}`;
}

// ---------- distractor slips ----------
function slipOf(order) {
  return {
    number: order.number,
    lines: order.lines.map(l => ({ ...l, opts: { ...l.opts } })),
    orderOpts: { ...(order.orderOpts || {}), addons: [...((order.orderOpts && order.orderOpts.addons) || [])] },
    customer: order.showCustomer ? customerSegs(address(order.addressId)) : null,
    qtyStyle: order.qtyStyle,
  };
}
const sig = s => JSON.stringify([s.number, s.lines.map(l => [l.itemId, l.qty, Object.entries(l.opts).sort()]), s.orderOpts.spice || '', (s.orderOpts.addons || []).slice().sort(), s.customer ? segsText(s.customer) : '']);
const clone = s => ({ ...s, lines: s.lines.map(l => ({ ...l, opts: { ...l.opts } })), orderOpts: { ...s.orderOpts, addons: [...(s.orderOpts.addons || [])] } });

const DEFAULT_MUT = { item: 3, size: 2, sugar: 3, ice: 3, qty: 2, spice: 3, addon: 2, dropLine: 1, orderNumber: 1, customer: 1 };

export function makeBags(order) {
  const r = restaurant(order.restaurantId);
  const correct = { ...slipOf(order), id: 'bag-0', correct: true, diff: null };
  const cfg = D.orders.distractors || {};
  const cnt = Array.isArray(cfg.count) ? cfg.count : [3, 5];
  const n = Number(cnt[0]) + rnd(Number(cnt[1]) - Number(cnt[0]) + 1);
  const weights = { ...((cfg.mutations && cfg.mutations[r.id]) || DEFAULT_MUT) };
  if (!correct.customer) delete weights.customer;
  if (correct.lines.length < 2) delete weights.dropLine;
  const seen = new Set([sig(correct)]);
  const bags = [correct];
  const used = {};
  // Each wrong bag differs by 1-3 things, so some are obviously wrong and some are close calls.
  const DIFFS = shuffle([1, 2, 2, 3, 3, 2, 3]);
  let guard = 0;
  while (bags.length < n + 1 && guard++ < 400) {
    const want = DIFFS[(bags.length - 1) % DIFFS.length];
    let d = correct; const kinds = [];
    for (let k = 0; k < want; k++) {
      const w = { ...weights };
      for (const key of ['orderNumber', 'customer']) {
        if ((used[key] || 0) >= 3 || kinds.includes(key)) delete w[key];
        else if (key in w || (key === 'customer' && correct.customer) || key === 'orderNumber') w[key] = Math.max(w[key] || 0, 5);
      }
      for (const key of kinds) delete w[key];
      if (d.lines.length < 2) delete w.dropLine;
      const kind = wpick(w);
      if (!kind) break;
      const m = mutate(d, kind, r);
      if (m) { d = m; kinds.push(kind); }
    }
    if (!kinds.length) continue;
    const key = sig(d);
    if (seen.has(key)) continue;
    seen.add(key);
    for (const kd of kinds) used[kd] = (used[kd] || 0) + 1;
    d.id = `bag-${bags.length}`; d.correct = false; d.diff = kinds.join('+');
    bags.push(d);
  }
  return shuffle(bags);
}

function stepIn(list, cur) {
  const i = list.indexOf(cur);
  if (i < 0) return list.length ? pick(list) : null;
  const opts = [list[i - 1], list[i + 1]].filter(x => x != null);
  return opts.length ? pick(opts) : null;
}

function mutate(src, kind, r) {
  const d = clone(src);
  const li = rnd(d.lines.length);
  const line = d.lines[li];
  const item = itemOf(r, line.itemId);
  switch (kind) {
    case 'item': {
      const inOrder = new Set(d.lines.map(l => l.itemId));
      const conf = (item && Array.isArray(item.confusable) ? item.confusable : []).map(id => itemOf(r, id)).filter(x => x && !inOrder.has(x.id));
      const pool = shuffle(conf.length ? conf : r.items.filter(i => !inOrder.has(i.id)));
      for (const it of pool) {
        if (line.opts.size && sizesOf(it) && !sizesOf(it).includes(line.opts.size)) continue;
        if (line.opts.ice === 'hot' && it.coldOnly) continue;
        line.itemId = it.id;
        return d;
      }
      return null;
    }
    case 'size': {
      const s = item && sizesOf(item);
      if (!line.opts.size || !s || s.length < 2) { const j = d.lines.findIndex(l => { const it = itemOf(r, l.itemId); return l.opts.size && it && sizesOf(it) && sizesOf(it).length > 1; }); if (j < 0) return null; const l2 = d.lines[j]; l2.opts.size = sizesOf(itemOf(r, l2.itemId)).find(x => x !== l2.opts.size); return d; }
      line.opts.size = s.find(x => x !== line.opts.size);
      return d;
    }
    case 'sugar': {
      if (line.opts.sugar == null) return null;
      const v = stepIn(optList(r, 'sugar').map(o => o.id), line.opts.sugar);
      if (!v) return null; line.opts.sugar = v; return d;
    }
    case 'ice': {
      if (line.opts.ice == null) return null;
      if (line.opts.ice === 'hot') { line.opts.ice = 'none'; return d; }
      const cold = optList(r, 'ice').map(o => o.id).filter(id => id !== 'hot');
      const v = stepIn(cold, line.opts.ice);
      if (!v) return null; line.opts.ice = v; return d;
    }
    case 'qty': {
      const up = line.qty < 3 && (line.qty === 1 || Math.random() < 0.5);
      line.qty = up ? line.qty + 1 : line.qty - 1;
      if (line.qty < 1) return null;
      return d;
    }
    case 'spice': {
      if (d.orderOpts.spice == null) return null;
      const v = stepIn(optList(r, 'spice').map(o => o.id), d.orderOpts.spice);
      if (!v) return null; d.orderOpts.spice = v; return d;
    }
    case 'addon': {
      const l = optList(r, 'addons').map(o => o.id);
      if (!l.length) return null;
      const id = pick(l);
      const a = d.orderOpts.addons || [];
      d.orderOpts.addons = a.includes(id) ? a.filter(x => x !== id) : [...a, id];
      return d;
    }
    case 'dropLine': {
      if (d.lines.length < 2) return null;
      d.lines.splice(li, 1);
      return d;
    }
    case 'orderNumber': {
      const m = /^#([A-Z]+)(\d+)$/.exec(src.number);
      if (!m) { d.number = orderNumber(); return d; }
      const num = m[2];
      const letters = (D.orders.orderNumber && D.orders.orderNumber.letters) || ['A', 'B', 'C'];
      if (Math.random() < 0.35) { const other = letters.filter(x => x !== m[1]); if (other.length) { d.number = `#${pick(other)}${num}`; return d; } }
      if (num.length === 2 && num[0] !== num[1] && num[1] !== '0') d.number = `#${m[1]}${num[1]}${num[0]}`;
      else { const i = rnd(num.length); const digit = (Number(num[i]) + 1 + rnd(8)) % 10; const nn = num.slice(0, i) + digit + num.slice(i + 1); if (nn[0] === '0') return null; d.number = `#${m[1]}${nn}`; }
      return d;
    }
    case 'customer': {
      if (!src.customer) return null;
      const cur = segsText(src.customer.slice(0, 1));
      const sur = D.orders.surnames ? Object.entries(D.orders.surnames).filter(([k]) => k !== cur) : [];
      if (!sur.length) return null;
      const [, segs] = pick(sur);
      d.customer = [...asSegs(segs), ...src.customer.slice(1)];
      return d;
    }
    default: return null;
  }
}

// ---------- pay ----------
export function computePay(order, ctx) {
  const lic = licenseInfo();
  const mult = lic.mult;
  const base = order.base;
  const basePay = Math.round(base * mult);
  const expected = order.expectedMin || 20;
  const took = Math.max(0, (ctx.deliveredAt || state.clock) - (order.acceptedAt || state.clock));
  const speedTip = took <= expected ? 20 : took <= expected * 1.5 ? 10 : 0;
  const errPenalty = 5 * order.errors;
  const n = order.noteId ? note(order.noteId) : null;
  const special = n && n.correctChoice !== 'ring_bell' && n.correctChoice !== 'hand';
  const noteTip = ctx.noteOk ? (special ? 15 : 5) : 0;
  const tip = Math.max(0, speedTip + noteTip - errPenalty);
  const night = state.license >= 2 && isNight() ? 20 : 0;
  let stars = 5 - Math.min(3, order.errors) - (ctx.noteOk ? 0 : 1) - (took > expected * 1.5 ? 1 : 0);
  stars = Math.max(1, Math.min(5, stars));
  return { base, mult, basePay, speedTip, noteTip, errPenalty, tip, night, total: basePay + tip + night, stars, took: Math.round(took), expected: Math.round(expected) };
}
