// Taipei Order 台北外送 — WORLD (3D): renderer, first-person controls, locations, window.World API.
// See CONTRACT-DELIVERY.md. SYSTEMS drives this through window.World and listens for game:interact / game:phone.
import * as THREE from 'three';
import { buildApartment, FURNITURE_SLOTS } from './loc-apartment.js';
import { buildStreet } from './loc-street.js';
import { buildClassroom } from './loc-classroom.js';
import { buildAlley } from './loc-alley.js';
import { buildVehicles, vehicleKind } from './vehicles.js';
import { disposeTree } from './builder.js';

const EYE = 1.6, RADIUS = 0.28, SPEED = 3.2, LOOK = 0.0024, FADE_MS = 260;
const isTouch = matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window;
const $ = (id) => document.getElementById(id);

/* ---------------- optional data (restaurant + shop ids) ---------------- */
const RESTAURANT_SLOTS = ['milkshack', 'luroufan', 'yansuji'];
const restToSlot = new Map(RESTAURANT_SLOTS.map((s) => [s, s]));
const slotToRest = new Map(RESTAURANT_SLOTS.map((s) => [s, s]));
const furnToSlot = new Map(FURNITURE_SLOTS.map((s) => [s, s]));
const vehicleInfo = new Map();
const segText = (v) => (Array.isArray(v) ? v.map((s) => s.w || '').join('') : (v && v.w) || (typeof v === 'string' ? v : ''));

async function loadJSON(url) {
  try { const r = await fetch(url, { cache: 'no-cache' }); if (!r.ok) return null; return await r.json(); } catch (_) { return null; }
}
async function loadData() {
  const [rest, shop] = await Promise.all([loadJSON('data/restaurants.json'), loadJSON('data/shop.json')]);
  const rlist = rest && (Array.isArray(rest) ? rest : rest.restaurants);
  if (Array.isArray(rlist)) {
    for (const r of rlist) {
      const txt = `${r.id} ${segText(r.name)} ${r.nameEn || ''}`.toLowerCase();
      const slot = /milk|鮮奶/.test(txt) ? 'milkshack' : /滷肉|braised|lurou|ama|a-ma/.test(txt) ? 'luroufan' : /鹽酥|popcorn|yansu|chicken/.test(txt) ? 'yansuji' : null;
      if (slot) { restToSlot.set(r.id, slot); slotToRest.set(slot, r.id); }
    }
  }
  const furnList = shop && (shop.furniture || (Array.isArray(shop.items) ? shop.items.filter((i) => i.type === 'furniture') : null));
  if (Array.isArray(furnList)) {
    const rules = [['bedframe', /床|bed/], ['desk', /書桌|桌|desk/], ['tv', /電視|tv/], ['plant', /盆栽|植|plant/], ['rug', /地毯|rug|carpet/], ['fridge', /冰箱|fridge/], ['aircon', /冷氣|air|ac\b|aircon/]];
    for (const f of furnList) {
      const txt = `${f.id} ${segText(f.name)} ${f.nameEn || ''}`.toLowerCase();
      const hit = rules.find(([, re]) => re.test(txt));
      if (hit) furnToSlot.set(f.id, hit[0]);
    }
  }
  const vehList = shop && (shop.vehicles || (Array.isArray(shop.items) ? shop.items.filter((i) => i.type === 'vehicle') : null));
  if (Array.isArray(vehList)) for (const v of vehList) vehicleInfo.set(v.id, `${v.id} ${segText(v.name)} ${v.nameEn || ''}`);
}

/* ---------------- renderer ---------------- */
const container = $('world');
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
container.appendChild(renderer.domElement);
const canvas = renderer.domElement;
const camera = new THREE.PerspectiveCamera(70, window.innerWidth / window.innerHeight, 0.05, 90);
camera.rotation.order = 'YXZ';
const emptyScene = new THREE.Scene(); emptyScene.background = new THREE.Color(0x05070d);

/* ---------------- state ---------------- */
const player = { x: 0, z: 0, yaw: 0, pitch: 0 };
let loc = null, locId = null, locParams = null;
let inputEnabled = true, fading = false;
let ownedFurniture = new Set();
let vehicleId = null;
const cache = { apartment: null, street: null, classroom: null, alley: null, alleyKey: null };
let vehicles = null;
let staleAlley = null;

function applyCamera() {
  camera.position.set(player.x, EYE, player.z);
  camera.rotation.set(player.pitch, player.yaw, 0);
}
function blocked(x, z) {
  if (!loc) return false;
  for (const b of loc.colliders) {
    if (b.off) continue;
    if (x > b.minX - RADIUS && x < b.maxX + RADIUS && z > b.minZ - RADIUS && z < b.maxZ + RADIUS) return true;
  }
  return false;
}
function move(dx, dz) {
  if (dx && !blocked(player.x + dx, player.z)) player.x += dx;
  if (dz && !blocked(player.x, player.z + dz)) player.z += dz;
}

/* ---------------- locations ---------------- */
function resolve(id, params = {}) {
  if (id === 'apartment') return cache.apartment ||= buildApartment();
  if (id === 'learning-center') return cache.classroom ||= buildClassroom();
  if (id.startsWith('shop:')) return cache.street ||= buildStreet();
  if (id.startsWith('alley:')) {
    const address = params.address || { id: id.slice(6) };
    const key = id + '|' + JSON.stringify(address.doorsInAlley || []);
    if (cache.alleyKey !== key) {
      if (cache.alley) staleAlley = cache.alley;
      cache.alley = buildAlley(address); cache.alleyKey = key;
    }
    return cache.alley;
  }
  return null;
}
function placeVehicle() {
  if (!vehicles) vehicles = buildVehicles();
  const kind = vehicleId ? vehicleKind(vehicleId, vehicleInfo.get(vehicleId)) : null;
  for (const [k, g] of Object.entries(vehicles)) {
    g.removeFromParent();
    g.visible = false;
    if (k === kind && loc && loc.vehicleSpot) {
      const s = loc.vehicleSpot;
      g.position.set(s.x, 0, s.z); g.rotation.y = s.ry || 0; g.visible = true;
      loc.scene.add(g);
    }
  }
}

const fadeEl = $('world-fade');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function fadeTo(on) {
  fadeEl.classList.toggle('on', on);
  await sleep(FADE_MS);
}
let gotoChain = Promise.resolve();
function goto(id, params = {}) {
  gotoChain = gotoChain.then(() => doGoto(id, params)).catch((e) => { console.error('[World] goto failed', e); });
  return gotoChain;
}
async function doGoto(id, params) {
  id = String(id || '');
  fading = true; hidePrompt();
  if (loc) await fadeTo(true); else fadeEl.classList.add('on');
  const next = resolve(id, params);
  if (!next) { console.warn('[World] unknown location', id); fading = false; await fadeTo(false); return; }
  loc = next; locId = id; locParams = params;
  if (staleAlley && staleAlley !== loc) {
    for (const g of Object.values(vehicles || {})) g.removeFromParent(); // vehicles are shared, never disposed
    disposeTree(staleAlley.scene); staleAlley = null;
  }
  const sp = id.startsWith('shop:') ? loc.spawnFor(restToSlot.get(id.slice(5)) || id.slice(5)) : loc.spawn;
  Object.assign(player, { x: sp.x, z: sp.z, yaw: sp.yaw || 0, pitch: sp.pitch || 0 });
  if (loc.setFurniture) loc.setFurniture(ownedFurniture);
  if (loc.onEnter) loc.onEnter(params);
  placeVehicle();
  keys.clear();
  applyCamera();
  renderer.render(loc.scene, camera); // compile before fading in
  showToast(id.startsWith('shop:') ? loc.titleFor(restToSlot.get(id.slice(5)) || id.slice(5)) : loc.title);
  await sleep(60);
  await fadeTo(false);
  fading = false;
}

/* map world interactable ids (slot names) to data ids */
function interactId(it) {
  if (it.id.startsWith('counter:')) return 'counter:' + (slotToRest.get(it.id.slice(8)) || it.id.slice(8));
  return it.id;
}
function interactablesNow() {
  if (!loc) return [];
  const fx = -Math.sin(player.yaw), fz = -Math.cos(player.yaw);
  return loc.interactables.map((it) => {
    let tx = it.x, tz = it.z;
    if (it.ax !== undefined) {
      const vx = it.bx - it.ax, vz = it.bz - it.az;
      const t = Math.max(0, Math.min(1, ((player.x - it.ax) * vx + (player.z - it.az) * vz) / (vx * vx + vz * vz)));
      tx = it.ax + t * vx; tz = it.az + t * vz;
    }
    const dx = tx - player.x, dz = tz - player.z, d = Math.hypot(dx, dz);
    const facing = d < 1e-3 ? 1 : (dx * fx + dz * fz) / d; // 1 = straight ahead, -1 = behind
    const near = d < it.r && (d < 0.55 || facing > -0.15);
    return { id: interactId(it), label: it.label, dist: d, r: it.r, facing, near, score: d / it.r + (1 - facing) * 0.6 };
  });
}
function nearest() {
  let best = null;
  for (const it of interactablesNow()) if (it.near && (!best || it.score < best.score)) best = it;
  return best;
}

/* ---------------- HUD: prompt, phone, toast, hint ---------------- */
const prompt = $('world-prompt');
const promptLabel = prompt.querySelector('.label');
const promptKey = prompt.querySelector('.key');
promptKey.textContent = isTouch ? '點 Tap' : 'E';
let current = null;
function showPrompt(it) {
  if (current && it && current.id === it.id) return;
  current = it;
  if (it) { promptLabel.textContent = it.label; prompt.classList.add('show'); }
  else prompt.classList.remove('show');
}
function hidePrompt() { current = null; prompt.classList.remove('show'); }
function interact() {
  if (!inputEnabled || fading || !current) return;
  window.dispatchEvent(new CustomEvent('game:interact', { detail: { id: current.id } }));
}
prompt.addEventListener('click', (e) => { e.stopPropagation(); interact(); });
const phoneBtn = $('phone-btn');
const phone = () => window.dispatchEvent(new CustomEvent('game:phone'));
phoneBtn.addEventListener('click', (e) => { e.stopPropagation(); phone(); });

const toast = $('world-toast');
let toastTimer = 0;
function showToast(text) {
  if (!text) return;
  toast.textContent = text; toast.classList.add('show');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => toast.classList.remove('show'), 2600);
}
const hint = $('world-hint');
hint.textContent = isTouch ? '左邊搖桿走路 · 右邊滑動看' : '點一下畫面 · WASD 走路 · 滑鼠看 · E 互動 · P 手機';
setTimeout(() => hint.classList.add('fade'), 9000);
if (isTouch) document.body.classList.add('touch');

/* ---------------- keyboard + mouse ---------------- */
const keys = new Set();
const typing = (t) => t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT' || t.isContentEditable);
window.addEventListener('keydown', (e) => {
  if (typing(e.target)) return;
  if (e.code === 'KeyP' && !e.repeat) { phone(); return; }
  if (!inputEnabled) return;
  if (e.code === 'KeyE' && !e.repeat) { interact(); return; }
  keys.add(e.code);
  if (e.code.startsWith('Arrow') || e.code === 'Space') e.preventDefault();
});
window.addEventListener('keyup', (e) => keys.delete(e.code));
window.addEventListener('blur', () => keys.clear());

canvas.addEventListener('click', () => {
  if (!inputEnabled || isTouch) return;
  if (!document.pointerLockElement && canvas.requestPointerLock) {
    try { const p = canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (_) { /* ignore */ }
  }
});
document.addEventListener('pointerlockchange', () => {
  document.body.classList.toggle('world-locked', document.pointerLockElement === canvas);
});
function turn(dx, dy) {
  player.yaw -= dx * LOOK;
  player.pitch = Math.max(-1.3, Math.min(1.3, player.pitch - dy * LOOK));
}
let mouseDrag = false;
document.addEventListener('mousemove', (e) => {
  if (!inputEnabled) return;
  if (document.pointerLockElement === canvas) turn(e.movementX, e.movementY);
  else if (mouseDrag && (e.buttons & 1)) turn(e.movementX, e.movementY);
});
canvas.addEventListener('mousedown', () => { mouseDrag = !document.pointerLockElement; });
window.addEventListener('mouseup', () => { mouseDrag = false; });

/* ---------------- touch: left joystick + right drag-look ---------------- */
const joyBase = $('world-joystick'), joyKnob = joyBase.querySelector('.knob');
const joy = { id: null, active: false, cx: 0, cy: 0, x: 0, y: 0 };
const look = { id: null, lx: 0, ly: 0 };
const JOY_R = 50;
function resetTouch() {
  joy.id = null; joy.active = false; joy.x = joy.y = 0;
  joyKnob.style.transform = ''; joyBase.classList.remove('active');
  joyBase.style.left = ''; joyBase.style.top = '';
  look.id = null;
}
canvas.addEventListener('pointerdown', (e) => {
  if (e.pointerType === 'mouse' || !inputEnabled) return;
  if (e.clientX < window.innerWidth / 2 && joy.id === null) {
    joy.id = e.pointerId; joy.active = true; joy.cx = e.clientX; joy.cy = e.clientY;
    joyBase.style.left = (e.clientX - 60) + 'px'; joyBase.style.top = (e.clientY - 60) + 'px';
    joyBase.classList.add('active');
  } else if (look.id === null) {
    look.id = e.pointerId; look.lx = e.clientX; look.ly = e.clientY;
  }
  canvas.setPointerCapture?.(e.pointerId);
});
canvas.addEventListener('pointermove', (e) => {
  if (!inputEnabled) return;
  if (e.pointerId === joy.id) {
    let dx = e.clientX - joy.cx, dy = e.clientY - joy.cy;
    const l = Math.hypot(dx, dy); if (l > JOY_R) { dx *= JOY_R / l; dy *= JOY_R / l; }
    joy.x = dx / JOY_R; joy.y = dy / JOY_R;
    joyKnob.style.transform = `translate(${dx}px, ${dy}px)`;
  } else if (e.pointerId === look.id) {
    turn((e.clientX - look.lx) * 1.6, (e.clientY - look.ly) * 1.6);
    look.lx = e.clientX; look.ly = e.clientY;
  }
});
function endPointer(e) {
  if (e.pointerId === joy.id) {
    joy.id = null; joy.active = false; joy.x = joy.y = 0;
    joyKnob.style.transform = ''; joyBase.classList.remove('active');
    joyBase.style.left = ''; joyBase.style.top = '';
  }
  if (e.pointerId === look.id) look.id = null;
}
canvas.addEventListener('pointerup', endPointer);
canvas.addEventListener('pointercancel', endPointer);

/* ---------------- loop ---------------- */
window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
});
let last = performance.now(), t = 0;
function frame(now) {
  const dt = Math.min(0.05, (now - last) / 1000); last = now; t += dt;
  if (loc && inputEnabled && !fading) {
    let f = 0, s = 0;
    if (keys.has('KeyW') || keys.has('ArrowUp')) f += 1;
    if (keys.has('KeyS') || keys.has('ArrowDown')) f -= 1;
    if (keys.has('KeyD') || keys.has('ArrowRight')) s += 1;
    if (keys.has('KeyA') || keys.has('ArrowLeft')) s -= 1;
    if (joy.active) { f -= joy.y; s += joy.x; }
    const l = Math.hypot(f, s);
    if (l > 1) { f /= l; s /= l; }
    if (l > 0.01) {
      const sin = Math.sin(player.yaw), cos = Math.cos(player.yaw);
      const step = SPEED * (keys.has('ShiftLeft') || keys.has('ShiftRight') ? 1.6 : 1) * dt;
      move((-sin * f + cos * s) * step, (-cos * f - sin * s) * step);
    }
  }
  applyCamera();
  showPrompt(loc && inputEnabled && !fading ? nearest() : null);
  if (loc && loc.update) loc.update(dt, t);
  renderer.render(loc ? loc.scene : emptyScene, camera);
  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);

/* ---------------- public API ---------------- */
const ready = loadData().then(() => undefined);
const World = {
  ready,
  goto(id, params) { return ready.then(() => goto(id, params)); },
  setInputEnabled(on) {
    inputEnabled = !!on;
    document.body.classList.toggle('world-input-off', !inputEnabled);
    if (!inputEnabled) {
      if (document.pointerLockElement) document.exitPointerLock();
      keys.clear(); resetTouch(); mouseDrag = false; hidePrompt();
    }
  },
  setFurniture(ids) {
    ownedFurniture = new Set((ids || []).map((id) => furnToSlot.get(id) || id).filter((s) => FURNITURE_SLOTS.includes(s)));
    if (cache.apartment) cache.apartment.setFurniture(ownedFurniture);
  },
  setVehicle(id) { vehicleId = id || null; if (loc) placeVehicle(); },
};
window.World = World;

/* ---------------- test hook ---------------- */
window.__world = {
  setPlayer(x, z, yaw = player.yaw, pitch = 0) { Object.assign(player, { x, z, yaw, pitch }); applyCamera(); },
  current: () => ({ id: locId, params: locParams, player: { ...player }, inputEnabled, nearest: nearest() }),
  interactables: () => interactablesNow(),
  scene: () => loc && loc.scene, camera, renderer,
  render: () => { applyCamera(); renderer.render(loc ? loc.scene : emptyScene, camera); },
};

/* dev convenience: index.html?loc=apartment (or shop:milkshack, learning-center) jumps straight in */
const qs = new URLSearchParams(location.search).get('loc');
if (qs) World.goto(qs);
