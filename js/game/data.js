// Taipei Order — data loading + normalization (tolerant of small schema variations).

import { asSegs, S } from './gloss.js';

export const D = {
  chars: { tiers: [], chars: {} },
  restaurants: [],
  addresses: [],
  map: { nodes: [], edges: [], places: {} },
  notes: [],
  choices: [],
  places: {},
  floorLabels: {},
  orders: {},
  shop: { vehicles: [], furniture: [] },
  menu: null,
};

let base = 'data/';
export function setBase(b) { base = b; }

async function getJson(name, optional) {
  try {
    const r = await fetch(base + name, { cache: 'no-cache' });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    return await r.json();
  } catch (e) {
    if (!optional) console.error(`[data] could not load ${name}:`, e);
    return null;
  }
}
const arr = (j, key) => Array.isArray(j) ? j : (j && Array.isArray(j[key]) ? j[key] : (j && j[key] && typeof j[key] === 'object' ? Object.entries(j[key]).map(([id, v]) => ({ id, ...v })) : []));

export async function loadAll() {
  const [chars, rest, addr, notes, orders, shop] = await Promise.all(
    ['chars.json', 'restaurants.json', 'addresses.json', 'notes.json', 'orders.json', 'shop.json'].map(n => getJson(n)));
  D.chars = normChars(chars);
  D.restaurants = arr(rest, 'restaurants').map(normRestaurant);
  if (D.restaurants.some(r => r.items.some(i => !i.name.length))) {
    const ref = (D.restaurants.find(r => r.menuRef) || {}).menuRef || 'data/menu.json';
    D.menu = await getJson(ref.replace(/^data\//, ''), true);
    if (D.menu) resolveMenuItems();
  }
  D.addresses = arr(addr, 'addresses').map(normAddress);
  D.map = normMap(addr && (addr.map || addr.graph));
  D.places = (addr && addr.places && typeof addr.places === 'object') ? addr.places : {};
  for (const [k, v] of Object.entries(D.places)) if (v && typeof v === 'object' && v.mapNode && !D.map.places[k]) D.map.places[k] = v.mapNode;
  D.floorLabels = (addr && addr.floorLabels) || {};
  D.choices = arr(notes, 'choices').map(c => ({ ...c, label: asSegs(c.label), en: c.en || '' }));
  D.notes = arr(notes, 'notes').map(normNote);
  D.orders = (orders && typeof orders === 'object' && !Array.isArray(orders)) ? orders : {};
  D.shop = normShop(shop);
  const missing = [];
  if (!D.chars.tiers.length) missing.push('chars.json');
  if (!D.restaurants.length) missing.push('restaurants.json');
  if (!D.addresses.length) missing.push('addresses.json');
  return { missing };
}

function normChars(j) {
  const out = { tiers: [], chars: {}, words: {} };
  if (!j) return out;
  out.words = j.words && typeof j.words === 'object' ? j.words : {};
  out.chars = j.chars && typeof j.chars === 'object' ? j.chars : {};
  out.tiers = arr(j, 'tiers').map((t, i) => ({
    id: t.id != null ? t.id : i + 1,
    name: asSegs(t.name),
    nameEn: t.nameEn || t.en || `Tier ${t.id != null ? t.id : i + 1}`,
    chars: Array.isArray(t.chars) ? t.chars.flatMap(c => [...String(c)]).filter((c, k, a) => a.indexOf(c) === k) : [],
  }));
  out.tiers.sort((a, b) => a.id - b.id);
  return out;
}

function normItem(it) {
  return {
    ...it,
    id: it.id || it.menuId || it.ref,
    name: asSegs(it.name),
    nameEn: it.nameEn || it.en || '',
    price: Number(it.price) || 0,
  };
}
function normRestaurant(r) {
  let items = arr(r, 'items').map(i => typeof i === 'string' ? { id: i } : i);
  if (Array.isArray(r.menuItems)) items = items.concat(r.menuItems.map(id => (typeof id === 'string' ? { id } : id)));
  return {
    ...r,
    name: asSegs(r.name),
    nameEn: r.nameEn || r.en || r.id,
    street: asSegs(r.street),
    licenseRequired: Number(r.licenseRequired) || 0,
    payBase: Number(r.payBase) || 70,
    items: items.map(normItem),
  };
}
function resolveMenuItems() {
  const byId = {};
  for (const sec of (D.menu.sections || [])) for (const it of (sec.items || [])) byId[it.id] = { it, sec };
  for (const r of D.restaurants) {
    for (const item of r.items) {
      const ref = byId[item.menuRef && item.menuRef !== 'data/menu.json' ? item.menuRef : item.id];
      if (!ref) continue;
      if (!item.name.length) item.name = asSegs(ref.it.name);
      if (!item.nameEn) item.nameEn = ref.it.nameEn || '';
      const prices = ref.it.prices || {};
      if (!item.price) item.price = Number(prices.M || prices.L || Object.values(prices)[0]) || 50;
      if (!item.sizes) item.sizes = Object.keys(prices).filter(k => ['M', 'L'].includes(k));
      if (!item.options) item.options = ['sugar', 'ice'];
      item.measure = item.measure || '杯';
    }
    r.items = r.items.filter(i => i.name.length);
  }
}

function normAddress(a) {
  const doors = Array.isArray(a.doorsInAlley) ? a.doorsInAlley.map(Number).filter(n => !isNaN(n)) : [];
  const number = Number(a.number);
  if (!isNaN(number) && !doors.includes(number)) doors.push(number);
  const cust = a.customer || {};
  return {
    ...a,
    segs: asSegs(a.segs || a.address),
    street: asSegs(a.streetSegs && a.streetSegs.length ? a.streetSegs : a.street),
    number,
    floor: a.floor,
    doorsInAlley: doors.sort((x, y) => x - y),
    customer: { surname: asSegs(cust.surname), title: cust.title || '先生', titleSegs: asSegs(cust.titleSegs), name: asSegs(cust.name) },
  };
}

function normMap(m) {
  const out = { nodes: [], edges: [], places: {} };
  if (!m) return out;
  const nodes = Array.isArray(m.nodes) ? m.nodes : Object.entries(m.nodes || {}).map(([id, v]) => ({ id, ...v }));
  out.nodes = nodes.map(n => ({ ...n, id: String(n.id), x: Number(n.x), y: Number(n.y) })).filter(n => !isNaN(n.x) && !isNaN(n.y));
  const edges = Array.isArray(m.edges) ? m.edges : [];
  for (const e of edges) {
    let a, b, st;
    if (Array.isArray(e)) { a = e[0]; b = e[1]; st = e[2]; }
    else { a = e.a ?? e.from ?? e.source ?? (e.nodes && e.nodes[0]); b = e.b ?? e.to ?? e.target ?? (e.nodes && e.nodes[1]); st = e.street ?? e.name ?? e.segs ?? e.label; }
    if (a == null || b == null) continue;
    out.edges.push({ a: String(a), b: String(b), street: asSegs(st), streetId: e.streetId || e.id || null });
  }
  out.places = {};
  if (m.places && typeof m.places === 'object') for (const [k, v] of Object.entries(m.places)) out.places[k] = typeof v === 'string' ? v : (v && v.mapNode);
  out.labels = (Array.isArray(m.streetLabels) ? m.streetLabels : []).map(l => ({ street: asSegs(l.street), x: Number(l.x), y: Number(l.y), vertical: !!l.vertical })).filter(l => l.street.length && !isNaN(l.x));
  return out;
}

function normNote(n) {
  const raw = typeof n.correctChoice === 'string' ? n.correctChoice : null;
  const known = raw && D.choices.some(c => c.id === raw);
  return { ...n, segs: asSegs(n.segs || n.text), en: n.en || '', action: n.action || 'none', correctChoice: known ? raw : choiceId(n.correctChoice, n.action) };
}
/** Map a note's correctChoice/action to a handoff choice id (data ids when notes.json lists choices) */
export function choiceId(cc, action) {
  const id = choiceIdBase(cc, action);
  if (!D.choices.length) return id;
  const alias = { hand: ['ring_bell', 'hand'], guard: ['leave_with_guard', 'guard'], call: ['call'], leave_at_door: ['leave_at_door'] }[id] || [id];
  const hit = D.choices.find(c => alias.includes(c.id));
  return hit ? hit.id : id;
}
function choiceIdBase(cc, action) {
  const t = (typeof cc === 'string' ? cc : Array.isArray(cc) ? cc.map(s => s && s.w).join('') : cc && cc.w) || '';
  const k = t.toLowerCase();
  if (/leave|door|門口/.test(k)) return 'leave_at_door';
  if (/call|phone|電話/.test(k)) return 'call';
  if (/guard|manager|管理/.test(k)) return 'guard';
  if (/hand|bell|ring|電鈴|交給客人|knock/.test(k)) return 'hand';
  const a = String(action || '');
  if (a === 'leave_at_door') return 'leave_at_door';
  if (a === 'call' || a === 'no_bell') return 'call';
  if (a === 'guard' || a === 'give_to_guard') return 'guard';
  return 'hand';
}

function normShop(j) {
  const out = { vehicles: [], furniture: [] };
  if (!j) return out;
  out.startingMoney = Number(j.startingMoney) || null;
  out.dailyRent = Number(j.dailyRent) || null;
  out.rentLabel = asSegs(j.rentLabel);
  out.vehicles = arr(j, 'vehicles').map(v => ({ ...v, name: asSegs(v.name), nameEn: v.nameEn || v.en || v.id, price: Number(v.price) || 0, speed: Number(v.speed || v.speedMult || v.multiplier) || 1, rideSeconds: Number(v.rideSeconds) || null, costPerRide: Number(v.costPerRide) || 0 }));
  out.furniture = arr(j, 'furniture').map(f => ({ ...f, name: asSegs(f.name), nameEn: f.nameEn || f.en || f.id, price: Number(f.price) || 0 }));
  if (!out.vehicles.length) out.vehicles = [{ id: 'bike', name: [S('腳踏車')], nameEn: 'Bicycle', price: 0, speed: 1, start: true }];
  return out;
}

// ---------- lookups ----------
export const restaurant = id => D.restaurants.find(r => r.id === id);
export const address = id => D.addresses.find(a => a.id === id);
export const note = id => D.notes.find(n => n.id === id);
export const vehicle = id => D.shop.vehicles.find(v => v.id === id) || D.shop.vehicles[0];

const nodeById = id => D.map.nodes.find(n => n.id === id);
function findNode(keys) {
  for (const k of keys) {
    if (!k) continue;
    if (D.map.places[k] && nodeById(String(D.map.places[k]))) return nodeById(String(D.map.places[k]));
    const n = nodeById(k);
    if (n) return n;
  }
  for (const k of keys) {
    if (!k) continue;
    const n = D.map.nodes.find(n => n.place === k || n.kind === k || n.restaurant === k || n.ref === k || n.poi === k);
    if (n) return n;
  }
  for (const k of keys) {
    if (!k || k.length < 3) continue;
    const n = D.map.nodes.find(n => n.id.includes(k));
    if (n) return n;
  }
  return null;
}
/** Map node for a location id like 'apartment', 'learning-center', 'shop:<rid>', 'alley:<aid>', or a restaurant/address id. */
export function nodeFor(loc) {
  if (!loc) return D.map.nodes[0] || null;
  let n = null;
  if (loc === 'apartment') n = findNode(['apartment', 'home', 'apt']);
  else if (loc === 'learning-center') n = findNode(['learning-center', 'learningCenter', 'learning_center', 'school', 'lc']);
  else if (loc.startsWith('shop:')) { const r = restaurant(loc.slice(5)); n = findNode([r && r.mapNode, loc.slice(5), 'r-' + loc.slice(5), loc]); }
  else if (loc.startsWith('alley:')) { const a = address(loc.slice(6)); n = findNode([a && a.mapNode, loc.slice(6), loc]); }
  else n = findNode([loc]);
  return n || D.map.nodes[0] || null;
}
