// Taipei Order — game state + save/load (localStorage 'taipeiorder.save.v1').

export const SAVE_KEY = 'taipeiorder.save.v1';
export const START_MONEY = 300;
export const DAY_START = 17 * 60;     // 17:00 — the dinner rush
export const RENT = 150;
export const ORDERS_PER_DAY = 8;
export const PEEK_COST = 5;
export const TEST_FEE = 100;

export const LICENSES = [
  { level: 0, zh: '新手', en: 'Rookie', mult: 1.0, perk: 'Milkshack + Popcorn Chicken orders' },
  { level: 1, zh: '銅牌', en: 'Bronze', mult: 1.2, perk: 'Unlocks A-Ma Braised Pork Rice orders (higher pay)' },
  { level: 2, zh: '銀牌', en: 'Silver', mult: 1.5, perk: 'Night bonus after 21:00' },
  { level: 3, zh: '金牌', en: 'Gold', mult: 1.8, perk: 'Higher multiplier' },
  { level: 4, zh: '鑽石', en: 'Diamond', mult: 2.2, perk: 'Top multiplier' },
];

function fresh() {
  return {
    v: 1,
    money: START_MONEY,
    day: 1,
    clock: DAY_START,
    rating: 5,
    ratingCount: 0,
    deliveriesToday: 0,
    totalDeliveries: 0,
    earnedToday: 0,
    license: 0,
    passedTiers: [],
    vehicle: 'bike',
    ownedVehicles: ['bike'],
    furniture: [],
    chars: {},
    tx: [],
    order: null,       // current order (see orders.js), with .phase
    offers: [],
    offersBatch: 0,
    location: 'apartment',
    started: false,
    settings: { reading: 'py', ruby: true, tones: true, consent: null },
  };
}

export let state = fresh();
let saveTimer = 0;
let listeners = [];

export function onChange(fn) { listeners.push(fn); }
export function changed() {
  for (const fn of listeners) { try { fn(state); } catch (e) { console.error(e); } }
  scheduleSave();
}

export function load() {
  try {
    const raw = localStorage.getItem(SAVE_KEY);
    if (raw) {
      const s = JSON.parse(raw);
      if (s && s.v === 1) {
        const base = fresh();
        state = Object.assign(base, s);
        state.settings = Object.assign(fresh().settings, s.settings || {});
        if (!Array.isArray(state.ownedVehicles) || !state.ownedVehicles.length) state.ownedVehicles = ['bike'];
        if (!Array.isArray(state.furniture)) state.furniture = [];
        if (!state.chars || typeof state.chars !== 'object') state.chars = {};
        if (!Array.isArray(state.tx)) state.tx = [];
        if (!Array.isArray(state.passedTiers)) state.passedTiers = [];
        return true;
      }
    }
  } catch (e) { console.warn('[state] could not load save', e); }
  state = fresh();
  return false;
}

export function save() {
  clearTimeout(saveTimer);
  try { localStorage.setItem(SAVE_KEY, JSON.stringify(state)); } catch (e) { console.warn('[state] could not save', e); }
}
export function scheduleSave() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(save, 400);
}

export function reset() {
  const keepSettings = { ...state.settings };
  state = fresh();
  state.settings = keepSettings;
  try { localStorage.removeItem(SAVE_KEY); } catch (e) { /* ignore */ }
  save();
}

// ---------- money ----------
export function addMoney(amount, label, labelEn) {
  state.money = Math.round(state.money + amount);
  state.tx.unshift({ day: state.day, clock: Math.round(state.clock), amount: Math.round(amount), label: label || '', en: labelEn || '' });
  if (state.tx.length > 200) state.tx.length = 200;
  changed();
}
export function canAfford(n) { return state.money >= n; }

// ---------- clock ----------
export function advance(minutes) {
  state.clock += Math.max(0, minutes);
  changed();
}
export function clockText(m = state.clock) {
  const mm = Math.floor(m) % (24 * 60);
  return `${String(Math.floor(mm / 60)).padStart(2, '0')}:${String(mm % 60).padStart(2, '0')}`;
}
export function isNight() { const m = state.clock % (24 * 60); return m >= 21 * 60 || m < 5 * 60; }
export function dayOver() { return state.deliveriesToday >= ORDERS_PER_DAY; }

export function sleep(rentAmount) {
  const rent = rentAmount || RENT;
  state.day += 1;
  state.clock = DAY_START;
  state.deliveriesToday = 0;
  state.earnedToday = 0;
  addMoney(-rent, '房租', 'Rent');
  return rent;
}

// ---------- characters ----------
export function charStat(c) {
  let s = state.chars[c];
  if (!s) s = state.chars[c] = { seen: 0, lookups: 0, peeks: 0, testCorrect: 0, testTotal: 0, firstSeen: null, passedAt: null };
  return s;
}
export function isPassed(c) { const s = state.chars[c]; return !!(s && s.passedAt); }

// ---------- license ----------
export function licenseInfo(level = state.license) { return LICENSES[Math.max(0, Math.min(LICENSES.length - 1, level))]; }

// ---------- rating ----------
export function addRating(stars) {
  const n = state.ratingCount;
  state.rating = Math.round(((state.rating * Math.max(n, 1) + stars) / (Math.max(n, 1) + 1)) * 100) / 100;
  state.ratingCount = n + 1;
  changed();
}
export function nudgeRating(delta) {
  state.rating = Math.max(1, Math.min(5, Math.round((state.rating + delta) * 100) / 100));
  changed();
}
