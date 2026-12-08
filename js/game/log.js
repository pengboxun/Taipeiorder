// Taipei Order — research logging. Anonymous, on-device only, exportable by the player.
// IndexedDB (db 'taipeiorder-log', store 'events') with a localStorage fallback. Batched writes, capped size.

export const SCHEMA_VERSION = 1;
const PLAYER_KEY = 'taipeiorder.player.v1';
const LS_KEY = 'taipeiorder.log.v1';
const DB_NAME = 'taipeiorder-log';
const STORE = 'events';
export const CAP = 50000;
const FLUSH_MS = 2500;
const FLUSH_N = 60;

let enabled = false;
let playerId = null;
const sessionId = uuid();
const t0 = performance.now();
let buffer = [];
let flushTimer = 0;
let dbPromise = null;
let useLS = false;
let flushing = Promise.resolve();
let sessionStarted = false;
let getSummary = () => [];

function uuid() {
  try { if (crypto && crypto.randomUUID) return crypto.randomUUID(); } catch (e) { /* ignore */ }
  const b = new Uint8Array(16);
  try { crypto.getRandomValues(b); } catch (e) { for (let i = 0; i < 16; i++) b[i] = Math.floor(Math.random() * 256); }
  b[6] = (b[6] & 0x0f) | 0x40; b[8] = (b[8] & 0x3f) | 0x80;
  const x = [...b].map(v => v.toString(16).padStart(2, '0')).join('');
  return `${x.slice(0, 8)}-${x.slice(8, 12)}-${x.slice(12, 16)}-${x.slice(16, 20)}-${x.slice(20)}`;
}

export function getPlayerId() {
  if (playerId) return playerId;
  try {
    playerId = localStorage.getItem(PLAYER_KEY);
    if (!playerId) { playerId = uuid(); localStorage.setItem(PLAYER_KEY, playerId); }
  } catch (e) { playerId = playerId || uuid(); }
  return playerId;
}
export const getSessionId = () => sessionId;
export const isEnabled = () => enabled;
export function setSummaryProvider(fn) { getSummary = fn; }

function openDb() {
  if (dbPromise) return dbPromise;
  dbPromise = new Promise((resolve) => {
    try {
      if (!('indexedDB' in window) || !window.indexedDB) { useLS = true; resolve(null); return; }
      const req = indexedDB.open(DB_NAME, 1);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: 'seq', autoIncrement: true });
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => { useLS = true; resolve(null); };
      req.onblocked = () => { useLS = true; resolve(null); };
    } catch (e) { useLS = true; resolve(null); }
  });
  return dbPromise;
}

/** Turn logging on/off (consent). Turning on logs a consent event and session_start. */
export function setEnabled(on, ctx = {}) {
  const was = enabled;
  enabled = !!on;
  if (enabled && !was) {
    getPlayerId();
    openDb();
    log('consent', { granted: true, source: ctx.source || 'unknown' });
    if (!sessionStarted) startSession(ctx);
  }
  if (!enabled && was) { buffer = []; }
}

export function startSession(ctx = {}) {
  if (!enabled || sessionStarted) return;
  sessionStarted = true;
  log('session_start', {
    ua: navigator.userAgent,
    viewport: { w: window.innerWidth, h: window.innerHeight, dpr: window.devicePixelRatio || 1 },
    readingMode: ctx.readingMode || null,
    touch: ('ontouchstart' in window) || (navigator.maxTouchPoints || 0) > 0,
  });
}

/** Log one event. Payload is a plain object; nothing is recorded unless consent was given. */
export function log(type, payload = {}) {
  if (!enabled) return;
  const ev = {
    t: new Date().toISOString(),
    ms: Math.round(performance.now() - t0),
    type,
    playerId: getPlayerId(),
    sessionId,
    v: SCHEMA_VERSION,
    ...payload,
  };
  ev.type = type; // payload can never override the event type
  buffer.push(ev);
  if (buffer.length >= FLUSH_N) flush();
  else if (!flushTimer) flushTimer = setTimeout(flush, FLUSH_MS);
}

export function flush() {
  clearTimeout(flushTimer); flushTimer = 0;
  if (!buffer.length) return flushing;
  const batch = buffer; buffer = [];
  flushing = flushing.then(() => writeBatch(batch)).catch(e => console.warn('[log] flush failed', e));
  return flushing;
}

async function writeBatch(batch) {
  const db = await openDb();
  if (db && !useLS) {
    try {
      await new Promise((resolve, reject) => {
        const tx = db.transaction(STORE, 'readwrite');
        const st = tx.objectStore(STORE);
        for (const ev of batch) st.add(ev);
        tx.oncomplete = resolve; tx.onerror = () => reject(tx.error); tx.onabort = () => reject(tx.error);
      });
      await trimDb(db);
      return;
    } catch (e) { console.warn('[log] IndexedDB write failed; using localStorage', e); useLS = true; }
  }
  writeLS(batch);
}

async function trimDb(db) {
  const count = await new Promise((res) => {
    const r = db.transaction(STORE).objectStore(STORE).count();
    r.onsuccess = () => res(r.result); r.onerror = () => res(0);
  });
  if (count <= CAP) return;
  let drop = count - CAP;
  await new Promise((res) => {
    const tx = db.transaction(STORE, 'readwrite');
    const req = tx.objectStore(STORE).openCursor();
    req.onsuccess = () => { const c = req.result; if (c && drop > 0) { c.delete(); drop--; c.continue(); } };
    tx.oncomplete = res; tx.onerror = res;
  });
}

function readLS() {
  try { const a = JSON.parse(localStorage.getItem(LS_KEY) || '[]'); return Array.isArray(a) ? a : []; } catch (e) { return []; }
}
function writeLS(batch) {
  let all = readLS().concat(batch);
  if (all.length > CAP) all = all.slice(all.length - CAP);
  for (let i = 0; i < 6; i++) {
    try { localStorage.setItem(LS_KEY, JSON.stringify(all)); return; } catch (e) { all = all.slice(Math.floor(all.length / 4)); }
  }
}

export async function allEvents() {
  await flush();
  await flushing;
  const db = await openDb();
  let out = [];
  if (db && !useLS) {
    out = await new Promise((res) => {
      try {
        const r = db.transaction(STORE).objectStore(STORE).getAll();
        r.onsuccess = () => res(r.result || []); r.onerror = () => res([]);
      } catch (e) { res([]); }
    });
  }
  return out.concat(readLS());
}

export async function clearAll() {
  buffer = [];
  try { localStorage.removeItem(LS_KEY); } catch (e) { /* ignore */ }
  const db = await openDb();
  if (db) await new Promise(res => { try { const tx = db.transaction(STORE, 'readwrite'); tx.objectStore(STORE).clear(); tx.oncomplete = res; tx.onerror = res; } catch (e) { res(); } });
}

// ---------- export ----------
const CSV_COLS = ['char', 'tier', 'firstSeen', 'seenCount', 'lookupCount', 'peekCount', 'testCorrect', 'testTotal', 'passedAt'];
function csvCell(v) {
  if (v == null) return '';
  const s = String(v);
  return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}
export function summaryCsv(rows) {
  return '﻿' + [CSV_COLS.join(','), ...rows.map(r => CSV_COLS.map(k => csvCell(r[k])).join(','))].join('\n') + '\n';
}
function download(name, text, type) {
  const blob = new Blob([text], { type });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = name; a.rel = 'noopener'; a.style.display = 'none';
  document.body.appendChild(a); a.click();
  setTimeout(() => { URL.revokeObjectURL(url); a.remove(); }, 1500);
}
export async function buildExport() {
  const events = await allEvents();
  const charSummary = getSummary();
  return {
    schemaVersion: SCHEMA_VERSION,
    game: 'Taipei Order 台北外送',
    playerId: getPlayerId(),
    exportedAt: new Date().toISOString(),
    sessionId,
    eventCount: events.length,
    events,
    charSummary,
  };
}
export async function exportAll() {
  const data = await buildExport();
  const stamp = new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-');
  const id = data.playerId.slice(0, 8);
  download(`taipeiorder-research-${id}-${stamp}.json`, JSON.stringify(data, null, 1), 'application/json');
  setTimeout(() => download(`taipeiorder-chars-${id}-${stamp}.csv`, summaryCsv(data.charSummary), 'text/csv;charset=utf-8'), 400);
  return data;
}

// session_end when the page is hidden
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'hidden') { log('session_end', { reason: 'hidden' }); flush(); }
});
window.addEventListener('pagehide', () => { if (enabled) { log('session_end', { reason: 'pagehide' }); flush(); } });
