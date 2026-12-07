// Milkshack 鮮奶小屋 — renderer, first-person controls, order prompt.
import * as THREE from 'three';
import { buildWorld } from './scene-world.js';

const EYE = 1.6, RADIUS = 0.28, SPEED = 3.2, ORDER_DIST = 2.0;
const isTouch = matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window;

/* ---------------- renderer / scene ---------------- */
const container = document.getElementById('game');
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
container.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x0c1120);
scene.fog = new THREE.Fog(0x0c1120, 14, 42);
const camera = new THREE.PerspectiveCamera(70, window.innerWidth / window.innerHeight, 0.05, 80);
camera.rotation.order = 'YXZ';

const { colliders, animated } = buildWorld(scene);

/* ---------------- player ---------------- */
const player = { x: -0.6, z: 6.2, yaw: 0, pitch: 0.2 };
function applyCamera() {
  camera.position.set(player.x, EYE, player.z);
  camera.rotation.set(player.pitch, player.yaw, 0);
}
function blocked(x, z) {
  for (const b of colliders) {
    if (x > b.minX - RADIUS && x < b.maxX + RADIUS && z > b.minZ - RADIUS && z < b.maxZ + RADIUS) return true;
  }
  return false;
}
function move(dx, dz) {
  if (dx && !blocked(player.x + dx, player.z)) player.x += dx;
  if (dz && !blocked(player.x, player.z + dz)) player.z += dz;
}

/* order points: distance to the outside window counter, or the inside counter */
function distToSeg(px, pz, ax, az, bx, bz) {
  const vx = bx - ax, vz = bz - az;
  const t = Math.max(0, Math.min(1, ((px - ax) * vx + (pz - az) * vz) / (vx * vx + vz * vz)));
  return Math.hypot(px - (ax + t * vx), pz - (az + t * vz));
}
function nearCounter() {
  const outside = player.z > 0 && distToSeg(player.x, player.z, -3.0, 0.0, 0.4, 0.0) < ORDER_DIST;
  const inside = player.z < 0 && player.x > 0.7 && distToSeg(player.x, player.z, 0.7, -0.45, 0.7, -3.2) < ORDER_DIST;
  return outside || inside;
}

/* ---------------- UI (HUD, prompt, credits, joystick) ---------------- */
const $ = (id) => document.getElementById(id);
const hint = $('hud-hint');
const prompt = $('order-prompt');
const crosshair = $('crosshair');
hint.textContent = isTouch ? '左下搖桿走路 · 右邊滑動看 · 點按鈕點餐' : 'WASD 走路 · 滑鼠看 · E 點餐';
setTimeout(() => hint.classList.add('fade'), 8000);
$('credits-btn').addEventListener('click', (e) => { e.stopPropagation(); $('credits').classList.toggle('open'); });

let menuOpen = false;
function openMenu() {
  if (menuOpen) return;
  window.dispatchEvent(new CustomEvent('milkshack:open-menu'));
}
prompt.addEventListener('click', (e) => { e.stopPropagation(); openMenu(); });
window.addEventListener('milkshack:menu-state', (e) => {
  menuOpen = !!(e.detail && e.detail.open);
  if (menuOpen) {
    if (document.pointerLockElement) document.exitPointerLock();
    keys.clear(); joy.active = false; joy.x = joy.y = 0; joyKnob.style.transform = '';
    look.id = null;
  }
  document.body.classList.toggle('menu-open', menuOpen);
});

/* ---------------- keyboard + mouse ---------------- */
const keys = new Set();
window.addEventListener('keydown', (e) => {
  if (menuOpen) return;
  const t = e.target;
  if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.isContentEditable)) return;
  if (e.code === 'KeyE' && !e.repeat) { if (nearCounter()) openMenu(); return; }
  keys.add(e.code);
  if (e.code.startsWith('Arrow')) e.preventDefault();
});
window.addEventListener('keyup', (e) => keys.delete(e.code));
window.addEventListener('blur', () => keys.clear());

const canvas = renderer.domElement;
canvas.addEventListener('click', () => {
  if (menuOpen || isTouch) return;
  if (!document.pointerLockElement && canvas.requestPointerLock) {
    try { const p = canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (_) { /* ignore */ }
  }
});
document.addEventListener('pointerlockchange', () => {
  document.body.classList.toggle('locked', document.pointerLockElement === canvas);
});
const LOOK = 0.0024;
function turn(dx, dy) {
  player.yaw -= dx * LOOK;
  player.pitch = Math.max(-1.3, Math.min(1.3, player.pitch - dy * LOOK));
}
document.addEventListener('mousemove', (e) => {
  if (menuOpen) return;
  if (document.pointerLockElement === canvas) turn(e.movementX, e.movementY);
  else if (mouseDrag && (e.buttons & 1)) turn(e.movementX, e.movementY); // fallback when pointer lock is unavailable
});
let mouseDrag = false;
canvas.addEventListener('mousedown', () => { mouseDrag = !document.pointerLockElement; });
window.addEventListener('mouseup', () => { mouseDrag = false; });

/* ---------------- touch: left joystick + right drag-look ---------------- */
const joyBase = $('joystick'), joyKnob = joyBase.querySelector('.knob');
const joy = { id: null, active: false, cx: 0, cy: 0, x: 0, y: 0 };
const look = { id: null, lx: 0, ly: 0 };
if (isTouch) document.body.classList.add('touch');
const JOY_R = 50;
canvas.addEventListener('pointerdown', (e) => {
  if (e.pointerType === 'mouse' || menuOpen) return;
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
  if (menuOpen) return;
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

let last = performance.now(), promptShown = null, t = 0;
function frame(now) {
  const dt = Math.min(0.05, (now - last) / 1000); last = now; t += dt;
  if (!menuOpen) {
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
      const step = SPEED * (keys.has('ShiftLeft') ? 1.6 : 1) * dt;
      move((-sin * f + cos * s) * step, (-cos * f - sin * s) * step);
    }
  }
  applyCamera();
  const near = nearCounter() && !menuOpen;
  if (near !== promptShown) { prompt.classList.toggle('show', near); promptShown = near; }
  if (animated.halo) animated.halo.material.opacity = 0.32 + Math.sin(t * 2.1) * 0.03 + (Math.random() < 0.004 ? -0.15 : 0);
  renderer.render(scene, camera);
  requestAnimationFrame(frame);
}
applyCamera();
requestAnimationFrame(frame);

/* ---------------- test hook ---------------- */
window.__milkshack = {
  camera, scene, renderer,
  setPlayer(x, z, yaw = player.yaw, pitch = 0) { player.x = x; player.z = z; player.yaw = yaw; player.pitch = pitch; applyCamera(); },
  get player() { return { ...player }; },
  nearCounter,
  isMenuOpen: () => menuOpen,
};
