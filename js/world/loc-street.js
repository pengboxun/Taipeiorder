// Shida street block at night: [generic][pharmacy][阿嬤滷肉飯][Milkshack][師大鹽酥雞][copy shop][城南華語中心][dumplings]
// Facades at z = 0, sidewalk z 0..7.9, road 8.15..18.2, far side z 21. +x runs along the street.
import * as THREE from 'three';
import * as T from '../scene-textures.js';
import * as W from './textures.js';
import { makeBuilder, seeded } from './builder.js';
import { buildMilkshack } from './milkshack-front.js';
import { person, scooter, facade, stool, pottedPlant } from './props.js';

const X0 = -21, X1 = 25;
const CENTERS = { luroufan: -6.5, milkshack: -0.6, yansuji: 6.5, 'learning-center': 16.85 };
const TITLES = {
  luroufan: '師大路 · 阿嬤滷肉飯', milkshack: '師大路 · Milkshack 鮮奶小屋', yansuji: '師大路 · 師大鹽酥雞', 'learning-center': '師大路 · 城南華語中心',
};

export function buildStreet() {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0c1120);
  scene.fog = new THREE.Fog(0x0c1120, 16, 46);
  const colliders = [];
  const b = makeBuilder(scene, colliders);
  const { boxMM, box, cyl, sign, solid } = b;
  const rng = seeded('shida-street');
  const animated = {};

  /* ================= STREET ================= */
  boxMM('paving', 0xffffff, X0, -0.1, 0, X1, 0, 7.9);
  boxMM('vc', 0x9a9a98, X0, -0.15, 7.9, X1, 0.02, 8.15);
  boxMM('vc', 0xb03a30, X0, -0.15, 8.12, X1, 0.0, 8.16);
  boxMM('asphalt', 0xffffff, X0, -0.3, 8.15, X1, -0.15, 18.2);
  for (let x = X0 + 1; x < X1; x += 4) boxMM('vc', 0xd8d4c4, x, -0.149, 12.9, x + 2, -0.145, 13.05);
  boxMM('vc', 0xd8c35a, X0, -0.149, 8.5, X1, -0.145, 8.6);
  // zebra crossing near the learning center
  for (let i = 0; i < 6; i++) boxMM('vc', 0xe8e6de, 21.2, -0.148, 8.7 + i * 1.6, 23.6, -0.144, 9.5 + i * 1.6);
  boxMM('vc', 0x1c1d1f, -2.6, -0.149, 8.25, -1.4, -0.14, 8.6);
  boxMM('paving', 0xbbbbbb, X0, -0.3, 18.2, X1, 0, 21);
  boxMM('vc', 0x9a9a98, X0, -0.3, 18.15, X1, 0.02, 18.35);
  const city = new THREE.MeshBasicMaterial({ map: T.cityWindowsTex(), fog: true, color: 0x9a9a9a });
  for (const [x0, w, h] of [[-21, 5, 12], [-16, 9, 14], [-7, 7, 10], [0, 8, 16], [8, 8, 12], [16, 9, 15]]) {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), city);
    m.position.set(x0 + w / 2, h / 2, 21); m.rotation.y = Math.PI; scene.add(m);
    boxMM('vc', 0x2a2d33, x0, 0, 21, x0 + w, 3.2, 21.3);
  }
  // a lit 7-day convenience-style shop across the road (generic, unbranded)
  boxMM('glow', 0xe8f4ff, 2.2, 0.2, 20.95, 6.2, 2.8, 20.97);
  sign(W.shopSignTex('便利商店', '24H', '#2a8a4a', '#ffffff'), 4, 0.7, 4.2, 3.3, 20.9, Math.PI);

  // pedestrian railing along the curb, with gaps in front of the shops
  const C = { rail: 0x161718 };
  function railRun(x0, x1) {
    const n = Math.max(1, Math.round((x1 - x0) / 2.4));
    const seg = (x1 - x0) / n;
    for (let i = 0; i <= n; i++) cyl('vc', C.rail, 0.035, 0.035, 1.05, x0 + i * seg, 0.52, 7.6, 6);
    for (const y of [0.32, 0.92]) box('vc', C.rail, x1 - x0, 0.04, 0.04, (x0 + x1) / 2, y, 7.6);
    solid(x0 - 0.05, 7.55, x1 + 0.05, 7.65);
  }
  railRun(-20.5, -10); railRun(-4.5, -1.2); railRun(1.2, 3.5); railRun(10.5, 14.2);

  // street lamps (tall, curb side)
  for (const lx of [-12, 4.2, 19.5]) {
    cyl('vc', 0x3a3d42, 0.08, 0.11, 7, lx, 3.5, 7.95, 8);
    box('vc', 0x3a3d42, 0.08, 0.08, 1.6, lx, 6.95, 8.7);
    box('glow', 0xfff0cc, 0.45, 0.08, 0.25, lx, 6.88, 9.4);
    solid(lx - 0.12, 7.83, lx + 0.12, 8.07);
  }
  // overhead cables crossing the street
  for (const [xa, xb, y] of [[-16, -12, 6.2], [8, 12, 6.6], [14, 22, 6.0]]) {
    const len = Math.hypot(xb - xa, 21);
    box('vc', 0x111111, 0.02, 0.02, len, (xa + xb) / 2, y, 10.5, 0, Math.atan2(xb - xa, 21), 0);
  }

  /* ================= MILKSHACK (x -3.5..3.5) ================= */
  Object.assign(animated, buildMilkshack(b));

  /* ================= 阿嬤滷肉飯 (x -9.5..-3.5) ================= */
  {
    const xa = -9.5, xb = -3.5;
    boxMM('vc', 0xf2f0ea, xa, 0, -5.0, xb, 3.2, -4.9);                    // back wall (white tiles)
    for (let y = 0.3; y < 3.2; y += 0.3) boxMM('vc', 0xd8d6cf, xa, y, -4.9, xb, y + 0.015, -4.89);
    boxMM('vc', 0xe4e2da, xa, 3.1, -5.0, xb, 3.2, 0);                     // ceiling
    boxMM('terrazzo', 0xffffff, xa, -0.05, -5.0, xb, 0.005, 0);
    boxMM('vc', 0xece9e0, xa, 0, -5.0, xa + 0.1, 3.2, 0, true);
    boxMM('vc', 0xece9e0, xb - 0.05, 0, -5.0, xb, 3.2, -0.25);
    boxMM('plaster', 0xd8d4c8, xa, 0, -0.25, xa + 0.45, 3.2, 0.05, true);  // piers
    boxMM('plaster', 0xd8d4c8, xb - 0.5, 0, -0.25, xb, 3.2, 0.05, true);
    for (let x = xa + 0.8; x < xb - 0.5; x += 1.2) boxMM('glow', 0xf4fbff, x, 3.08, -4.0, x + 0.9, 3.1, -3.92); // fluorescent tubes
    for (let x = xa + 0.8; x < xb - 0.5; x += 1.2) boxMM('glow', 0xf4fbff, x, 3.08, -1.6, x + 0.9, 3.1, -1.52);
    // steam counter on the sidewalk side (stainless, with pots and a glass sneeze guard)
    boxMM('vc', 0xb8bcc0, -9.0, 0, -0.1, -6.1, 0.95, 0.75, true);
    boxMM('vc', 0x8a8e92, -9.05, 0.95, -0.15, -6.05, 1.0, 0.8);
    for (let i = 0; i < 3; i++) { // big braising pots
      const px = -8.55 + i * 0.95;
      cyl('vc', 0xc9ccd0, 0.34, 0.3, 0.42, px, 1.2, 0.25, 16);
      cyl('vc', 0x4a2a14, 0.32, 0.32, 0.02, px, 1.4, 0.25, 16);
      cyl('vc', 0x9a9ea2, 0.36, 0.36, 0.03, px + 0.08, 1.43, 0.0, 16, 0.35); // lid propped
      animated['steam' + i] = sign(W.steamTex(), 0.9, 1.5, px, 2.15, 0.3, 0, { transparent: true, opacity: 0.45, order: 3 });
    }
    // side-dish tray under glass
    boxMM('vc', 0xe8e8e4, -9.0, 0.95, 0.55, -6.1, 1.02, 0.75);
    const g2 = new THREE.Mesh(new THREE.BoxGeometry(2.9, 0.35, 0.25), new THREE.MeshBasicMaterial({ color: 0xcfe8ef, transparent: true, opacity: 0.18, depthWrite: false, fog: true }));
    g2.position.set(-7.55, 1.2, 0.65); scene.add(g2);
    for (let i = 0; i < 8; i++) boxMM('vc', [0x6a8a3a, 0xc8a050, 0x8a3a1a, 0xe8d8b0][i % 4], -8.9 + i * 0.35, 1.02, 0.58, -8.65 + i * 0.35, 1.07, 0.72);
    // red & white old-style sign + small menu boards
    boxMM('vc', 0xb5171c, xa, 3.2, -0.2, xb, 4.55, 0.3);
    sign(W.luroufanSignTex(), 5.8, 1.25, -6.5, 3.875, 0.31);
    sign(W.luroufanMenuTex(), 1.6, 1.2, -5.2, 1.95, -4.88);
    // tables + stools inside
    for (const [tx, tz] of [[-8.2, -2.6], [-6.2, -2.6], [-4.8, -1.5]]) {
      boxMM('vc', 0xe8e0cc, tx - 0.45, 0.72, tz - 0.4, tx + 0.45, 0.76, tz + 0.4);
      boxMM('vc', 0x777777, tx - 0.03, 0, tz - 0.03, tx + 0.03, 0.72, tz + 0.03);
      for (const [dx, dz] of [[-0.55, 0], [0.55, 0], [0, 0.55]]) stool(b, tx + dx, tz + dz, 0xc8352a, 0.45);
      cyl('vc', 0xd8d8d8, 0.06, 0.06, 0.12, tx + 0.2, 0.82, tz, 8); // chopstick canister
      solid(tx - 0.5, tz - 0.45, tx + 0.5, tz + 0.45);
    }
    solid(xa, -5.0, xb, -4.85);
    person(b, -7.4, -0.75, 0, 0xf2f2f2, 0x2a2a2a, 0x3a3a3a, { apron: 0x6a2a1a, scale: 0.92 }); // A-ma behind the pots
    person(b, -5.2, 1.4, Math.PI, 0x3a5a7a, 0x2a2a30, 0x1a1410, { solid: true });            // customer waiting
    b.light(0xf4f8ff, 9, -6.5, 2.7, -2.0);
    // upper floors
    b.group(xa, -0.05, 0, () => facade(b, 6, 4.55, 13.6, rng, { mat: 'wallTile', color: 0xe8e4dc, litChance: 0.5 }));
  }

  /* ================= 師大鹽酥雞 (x 3.5..9.5) ================= */
  {
    const xa = 3.5, xb = 9.5;
    boxMM('vc', 0xd8d2c0, xa, 0, -3.6, xb, 3.2, -3.5);
    boxMM('vc', 0x3a3530, xa, 3.1, -3.6, xb, 3.2, 0);
    boxMM('stone', 0x999999, xa, -0.05, -3.6, xb, 0.005, 0);
    boxMM('plaster', 0xbdb6a8, xa, 0, -3.6, xa + 0.4, 3.2, 0.05, true);
    boxMM('plaster', 0xbdb6a8, xb - 0.4, 0, -3.6, xb, 3.2, 0.05, true);
    solid(xa, -3.6, xb, -3.45);
    // fryers + steel bench at the back
    boxMM('vc', 0x8a8e92, 4.2, 0, -3.5, 8.8, 0.9, -2.8, true);
    for (const fx of [4.6, 5.6, 6.6]) { boxMM('vc', 0x2a2420, fx, 0.9, -3.4, fx + 0.8, 0.95, -2.9); boxMM('glow', 0xe0a040, fx + 0.05, 0.951, -3.35, fx + 0.75, 0.955, -2.95); }
    sign(W.yansujiMenuTex(), 0.9, 1.4, 8.2, 1.9, -3.49);
    for (let x = 4.0; x < 9; x += 1.5) boxMM('glow', 0xfff8e8, x, 3.08, -1.8, x + 1.0, 3.1, -1.7);
    // the stall cart on the sidewalk: glass display case full of skewers
    boxMM('vc', 0xb8bcc0, 4.4, 0, 0.2, 8.6, 0.9, 1.0, true);
    boxMM('vc', 0xd8dadc, 4.35, 0.9, 0.15, 8.65, 0.95, 1.05);
    const dg = new THREE.Mesh(new THREE.BoxGeometry(4.2, 0.6, 0.8), new THREE.MeshBasicMaterial({ color: 0xdff4ff, transparent: true, opacity: 0.16, depthWrite: false, fog: true }));
    dg.position.set(6.5, 1.25, 0.6); scene.add(dg);
    boxMM('vc', 0x9a9ea2, 4.4, 1.54, 0.2, 8.6, 1.57, 1.0);
    boxMM('glow', 0xfff6d8, 4.5, 1.52, 0.3, 8.5, 1.53, 0.9);
    const foods = [0xe8c070, 0xc88a3a, 0x7a9a3a, 0xf0e0b0, 0x8a3a2a, 0xd8a060, 0x4a7a2a, 0xe0d0a0, 0xa05030, 0xf2d080];
    for (let i = 0; i < 20; i++) { // trays
      const tx = 4.55 + (i % 10) * 0.4, tz = 0.35 + Math.floor(i / 10) * 0.35;
      boxMM('vc', 0xe8e8e8, tx, 0.95, tz, tx + 0.36, 0.98, tz + 0.3);
      const col = foods[(i * 7) % foods.length];
      for (let k = 0; k < 4; k++) { // skewers lying in the tray
        box('vc', col, 0.06, 0.05, 0.22, tx + 0.06 + k * 0.08, 1.01, tz + 0.15);
        box('vc', 0xe8d8b0, 0.012, 0.012, 0.3, tx + 0.06 + k * 0.08, 1.0, tz + 0.15);
      }
    }
    // red plastic baskets + tongs for customers
    for (let i = 0; i < 4; i++) boxMM('vc', 0xd8231b, 8.0, 0.95 + i * 0.05, 1.05, 8.45, 1.0 + i * 0.05, 1.35);
    boxMM('vc', 0xc0c0c0, 4.6, 0.95, 1.05, 4.62, 0.97, 1.3);
    // price strip on the cart front
    sign(W.shopSignTex('自己夾 · 秤重計價', null, '#d8231b', '#fff8d8'), 4.2, 0.4, 6.5, 0.6, 1.005);
    // yellow sign
    boxMM('vc', 0xe8a80c, xa, 3.2, -0.2, xb, 4.5, 0.3);
    sign(W.yansujiSignTex(), 5.8, 1.22, 6.5, 3.85, 0.31);
    person(b, 6.3, -1.9, 0, 0xf2e0a0, 0x2a2a30, 0x1a1a1a, { cap: true, capColor: 0xd8231b, apron: 0x2a2a2a });
    person(b, 7.6, 1.9, Math.PI + 0.2, 0xc86a8a, 0x2a2a40, 0x2a1d14, { bag: 0x2a2a2a });
    b.light(0xffe6b0, 10, 6.5, 2.6, 1.0);
    b.group(xa, -0.05, 0, () => facade(b, 6, 4.5, 12.5, rng, { mat: 'wallTile', color: 0xc8c0b0, litChance: 0.45, roofShed: true }));
  }

  /* ================= copy shop, closed (x 9.5..14) ================= */
  {
    const xa = 9.5, xb = 14;
    boxMM('plaster', 0x8a8478, xa, 0, -1.0, xb, 3.4, -0.5, true);
    boxMM('shutter', 0xffffff, xa + 0.4, 0, -0.5, xb - 0.4, 2.9, -0.4);
    boxMM('vc', 0x2a2c30, xa, 3.0, -0.5, xb, 3.9, 0.2);
    sign(W.shopSignTex('影印 · 文具', 'COPY · STATIONERY', '#e8e8e2', '#1d3a6a'), 4.2, 0.82, 11.75, 3.45, 0.21, 0, { tint: 0x8a8a8a });
    scooter(b, 10.6, 6.3, 0.15, 0xc23b2a, { lit: false });
    scooter(b, 11.6, 6.4, 0.1, 0x2a2a2a, { lit: false, helmet: 0xe8e8e8 });
    scooter(b, 12.6, 6.3, 0.2, 0xd8d0b0, { lit: false });
    solid(10.2, 5.6, 13.0, 7.2);
    b.group(xa, -0.5, 0, () => facade(b, 4.5, 3.9, 12.9, rng, { mat: 'grime', color: 0xbbbbbb, litChance: 0.3 }));
  }

  /* ================= 城南華語中心 entrance (x 14..19.5) ================= */
  {
    const xa = 14, xb = 19.5;
    boxMM('vc', 0xf4f6f8, xa, 0, -4.0, xb, 3.3, -3.9);
    boxMM('vc', 0xf8f8f8, xa, 3.2, -4.0, xb, 3.3, 0);
    boxMM('lino', 0xffffff, xa, -0.05, -4.0, xb, 0.005, 0);
    boxMM('plaster', 0xdfe3e6, xa, 0, -4.0, xa + 0.4, 3.3, 0.05, true);
    boxMM('plaster', 0xdfe3e6, xb - 0.4, 0, -4.0, xb, 3.3, 0.05, true);
    solid(xa, -4.0, xb, -3.85);
    boxMM('glow', 0xffffff, xa + 1, 3.18, -3.0, xb - 1, 3.2, -1.0);
    // glass front with a door in the middle
    b.glass(1.9, 3.0, 15.35, 1.55, -0.1); b.glass(1.9, 3.0, 18.35, 1.55, -0.1);
    boxMM('vc', 0x5a6068, 14.38, 0, -0.14, 19.12, 0.08, -0.06);
    for (const x of [14.4, 16.3, 17.4, 19.1]) boxMM('vc', 0x5a6068, x - 0.03, 0, -0.14, x + 0.03, 3.1, -0.06);
    boxMM('vc', 0x5a6068, 14.4, 3.05, -0.14, 19.1, 3.12, -0.06);
    solid(14.4, -0.15, 16.3, -0.05); solid(17.4, -0.15, 19.1, -0.05);
    b.glass(1.06, 2.5, 16.85, 1.3, -0.1);
    boxMM('vc', 0xb8bcc0, 17.15, 1.0, -0.05, 17.18, 1.6, -0.02);                 // door pull
    sign(W.lcDoorTex(), 0.95, 0.95, 16.85, 1.75, -0.08, 0, { transparent: true, order: 3 });
    solid(16.3, -0.15, 17.4, -0.05);
    // lobby: reception desk, stairs, plant
    boxMM('vc', 0xf0f0f0, 14.8, 0, -3.0, 16.2, 1.05, -2.4);
    boxMM('vc', 0x2a6fa8, 14.8, 0.95, -2.41, 16.2, 1.05, -2.39);
    for (let i = 0; i < 8; i++) boxMM('vc', 0xd8dade, 17.6, 0, -3.9 + i * 0.0, 19.0, 0.18 * (i + 1), -3.9 + (8 - i) * 0.35);
    pottedPlant(b, 18.9, -0.6, 1.3, 0xf0f0f0, 0x3a7a3a);
    // calm blue sign
    boxMM('vc', 0x1d5788, xa, 3.3, -0.2, xb, 4.5, 0.25);
    sign(W.learningCenterSignTex(), 5.4, 1.06, 16.75, 3.9, 0.26);
    // A-frame board on the sidewalk
    b.group(15.0, 1.0, 0.3, () => {
      box('vc', 0x2b2d30, 0.62, 1.05, 0.04, 0, 0.55, 0.12, -0.18);
      box('vc', 0x2b2d30, 0.62, 1.05, 0.04, 0, 0.55, -0.12, 0.18);
    });
    sign(W.lcBoardTex(), 0.56, 0.84, 15.0 + Math.sin(0.3) * 0.15, 0.6, 1.0 + Math.cos(0.3) * 0.15, 0.3, { rx: -0.18 });
    solid(14.6, 0.7, 15.4, 1.3);
    b.light(0xeef6ff, 8, 16.8, 2.8, -1.5);
    b.group(xa, -0.05, 0, () => facade(b, 5.5, 4.5, 14.5, rng, { mat: 'plaster', color: 0xdcdcd8, litChance: 0.6, grille: false }));
  }

  /* ================= dumpling shop (x 19.5..25) ================= */
  {
    const xa = 19.5, xb = 25;
    boxMM('vc', 0xe8e0d0, xa, 0, -3.0, xb, 3.2, -2.9);
    boxMM('vc', 0xd8d0c0, xa, 3.1, -3.0, xb, 3.2, 0);
    boxMM('terrazzo', 0xbbbbbb, xa, -0.05, -3.0, xb, 0.005, 0);
    boxMM('plaster', 0xa8a090, xa, 0, -3.0, xa + 0.4, 3.2, 0.05, true);
    boxMM('plaster', 0xa8a090, xb - 0.4, 0, -3.0, xb, 3.2, 0.05, true);
    solid(xa, -3.0, xb, -2.85);
    boxMM('glow', 0xfff4dc, xa + 1, 3.08, -2.0, xb - 1, 3.1, -1.8);
    boxMM('vc', 0xb8bcc0, 20.2, 0, -1.2, 22.4, 0.9, -0.5, true);
    for (let i = 0; i < 3; i++) for (let k = 0; k < 4; k++) { cyl('vc', k % 2 ? 0xb89868 : 0xc8a878, 0.2, 0.2, 0.1, 20.6 + i * 0.7, 0.96 + k * 0.11, -0.85, 14); cyl('vc', 0x8a7048, 0.205, 0.205, 0.012, 20.6 + i * 0.7, 1.01 + k * 0.11, -0.85, 14); } // bamboo steamer stacks
    boxMM('vc', 0x2a4a2a, xa, 3.2, -0.2, xb, 4.3, 0.3);
    sign(W.shopSignTex('水餃 · 酸辣湯', '手工現包', '#2a4a2a', '#f2e6c0', { serif: true }), 5.3, 1.0, 22.25, 3.75, 0.31);
    for (const [tx, tz] of [[23.4, -1.6]]) { boxMM('vc', 0xe8e0cc, tx - 0.4, 0.72, tz - 0.4, tx + 0.4, 0.76, tz + 0.4); stool(b, tx - 0.55, tz); stool(b, tx + 0.55, tz); solid(tx - 0.5, tz - 0.45, tx + 0.5, tz + 0.45); }
    b.group(xa, -0.05, 0, () => facade(b, 5.5, 4.3, 13.3, rng, { mat: 'wallTile', color: 0xd8c8b0, litChance: 0.4 }));
  }

  /* ================= pharmacy (x -15.5..-9.5) + shuttered (x -21..-15.5) ================= */
  {
    const xa = -15.5, xb = -9.5;
    boxMM('vc', 0xf4f4f2, xa, 0, -3.0, xb, 3.2, -2.9);
    boxMM('vc', 0xf0f0f0, xa, 3.1, -3.0, xb, 3.2, 0);
    boxMM('lino', 0xdddddd, xa, -0.05, -3.0, xb, 0.005, 0);
    boxMM('plaster', 0xc8c8c4, xa, 0, -3.0, xa + 0.4, 3.2, 0.05, true);
    boxMM('plaster', 0xc8c8c4, xb - 0.4, 0, -3.0, xb, 3.2, 0.05, true);
    solid(xa, -3.0, xb, -2.85);
    b.glass(5.2, 3.0, -12.5, 1.55, -0.05); solid(xa, -0.1, xb, 0.0);
    for (let s = 0; s < 4; s++) for (let i = 0; i < 9; i++) boxMM('vc', [0xe8e8e8, 0x3a8ad8, 0xe84a3a, 0x4ab86a, 0xf2c84a][(i + s) % 5], -15 + i * 0.6, 0.4 + s * 0.6, -2.85, -14.6 + i * 0.6, 0.7 + s * 0.6, -2.6);
    boxMM('glow', 0xffffff, xa + 1, 3.08, -2.0, xb - 1, 3.1, -1.6);
    boxMM('vc', 0x1a8a4a, xa, 3.2, -0.2, xb, 4.3, 0.3);
    sign(W.shopSignTex('健康藥局', '藥師在店 · 健保特約', '#1a8a4a', '#ffffff'), 5.6, 1.0, -12.5, 3.75, 0.31);
    b.group(xa, -0.05, 0, () => facade(b, 6, 4.3, 13.3, rng, { mat: 'wallTile', color: 0xbab2a6, litChance: 0.35 }));

    boxMM('plaster', 0x6a6660, X0, 0, -1.0, xa, 3.6, -0.5, true);
    boxMM('shutter', 0xffffff, X0 + 0.4, 0, -0.5, xa - 0.4, 2.8, -0.4);
    boxMM('vc', 0x2a2c30, X0, 2.9, -0.5, xa, 3.6, 0.3);
    b.group(X0, -0.5, 0, () => facade(b, xa - X0, 3.6, 12.6, rng, { mat: 'grime', color: 0x999999, litChance: 0.3 }));
    scooter(b, -18.5, 6.3, -0.2, 0x5a7a3a, { lit: false });
    scooter(b, -17.5, 6.4, -0.1, 0xe8e8e8, { lit: false });
    solid(-19.0, 5.6, -17.0, 7.2);
  }

  // a few more parked scooters in front of Milkshack's neighbour + people
  scooter(b, 4.0, 6.4, 0.25, 0x8fb7c9, { lit: false });
  solid(3.6, 5.6, 4.4, 7.2);
  person(b, -2.55, 1.05, Math.PI, 0xd9d3c6, 0x3b3f4a, 0x1a1410, { bag: 0x3a3a3a });
  person(b, 13.2, 3.0, -1.3, 0x4a4a5a, 0x2a2a2a, 0x111111, { scale: 0.97 });

  // world bounds
  solid(X0 - 0.4, -6, X0, 18); solid(X1, -6, X1 + 0.4, 18); solid(X0, 17.6, X1, 18);

  b.finish();

  /* ---------------- lights (Milkshack's 4 come from buildMilkshack) ---------------- */
  scene.add(new THREE.HemisphereLight(0x7f8db8, 0x2a2622, 1.1));
  for (const lx of [-12, 19.5]) b.light(0xffd9a0, 40, lx, 6.6, 9.2);

  const api = {
    scene, colliders,
    title: '師大路',
    spawn: { x: CENTERS.milkshack, z: 6.2, yaw: 0, pitch: 0.2 },
    vehicleSpot: { x: 1.6, z: 6.5, ry: 0.25 },
    interactables: [
      { id: 'counter:milkshack', label: '櫃台 Counter', ax: -3.0, az: 0.2, bx: 0.4, bz: 0.2, r: 2.0 },
      { id: 'counter:luroufan', label: '櫃台 Counter', ax: -9.0, az: 1.0, bx: -6.1, bz: 1.0, r: 1.7 },
      { id: 'counter:yansuji', label: '櫃台 Counter', ax: 4.4, az: 1.2, bx: 8.6, bz: 1.2, r: 1.6 },
      { id: 'learning-center', label: '城南華語中心 Enter', x: 16.85, z: 0.4, r: 1.5 },
    ],
    spawnFor(slot) {
      const cx = CENTERS[slot] ?? CENTERS.milkshack;
      api.vehicleSpot = { x: cx + (slot === 'yansuji' ? -2.6 : 2.3), z: 6.55, ry: 0.25 };
      if (slot === 'milkshack') api.vehicleSpot = { x: 1.9, z: 6.5, ry: 0.25 };
      return { x: cx, z: 6.2, yaw: 0, pitch: 0.2 };
    },
    titleFor: (slot) => TITLES[slot] || '師大路',
    update(dt, t) {
      if (animated.halo) animated.halo.material.opacity = 0.32 + Math.sin(t * 2.1) * 0.03;
      for (let i = 0; i < 3; i++) {
        const s = animated['steam' + i];
        if (!s) continue;
        const k = (t * 0.35 + i * 0.33) % 1;
        s.position.y = 1.9 + k * 0.6;
        s.material.opacity = 0.5 * Math.sin(k * Math.PI);
        s.scale.x = 0.8 + k * 0.5;
      }
    },
  };
  return api;
}
