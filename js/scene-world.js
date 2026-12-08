// Milkshack 鮮奶小屋 — static world geometry for the standalone slice (milkshack.html).
// The storefront itself lives in js/world/milkshack-front.js and is shared with the Taipei Order street.
// Coordinates: +x = right along the street, +z = toward the street/viewer, y up. Shop facade at z = 0.
import * as THREE from 'three';
import * as T from './scene-textures.js';
import { makeBuilder, glassMat } from './world/builder.js';
import { buildMilkshack } from './world/milkshack-front.js';
import { person as personP, scooter } from './world/props.js';

export function buildWorld(scene) {
  const colliders = [];
  const b = makeBuilder(scene, colliders);
  const { add, M, boxMM, box, cyl, sphere, group, solid, sign } = b;
  const glass = glassMat();

  /* ---------------- colours ---------------- */
  const C = {
    green: 0x8fae2b, greenDark: 0x5d7419, steel: 0xb8bcc0, steelDark: 0x6c7075, black: 0x141414,
    rail: 0x161718, plasterWarm: 0xe2e2df, concrete: 0x5a5c60, white: 0xf3f2ee, brown: 0x6b4a2c,
  };

  /* ================= STREET ================= */
  // sidewalk (y=0) from facade to curb, plus strip in front of neighbours
  boxMM('paving', 0xffffff, -16, -0.1, 0, 16, 0, 7.9);
  // curb (red-painted edge like Taipei no-parking curbs)
  boxMM('vc', 0x9a9a98, -16, -0.15, 7.9, 16, 0.02, 8.15);
  boxMM('vc', 0xb03a30, -16, -0.15, 8.12, 16, 0.0, 8.16);
  // road
  boxMM('asphalt', 0xffffff, -16, -0.3, 8.15, 16, -0.15, 18.2);
  for (let x = -15; x < 16; x += 4) boxMM('vc', 0xd8d4c4, x, -0.149, 12.9, x + 2, -0.145, 13.05);
  boxMM('vc', 0xd8c35a, -16, -0.149, 8.5, 16, -0.145, 8.6); // yellow edge line
  // storm drain grate near curb (seen in the photos)
  boxMM('vc', 0x1c1d1f, -2.6, -0.149, 8.25, -1.4, -0.14, 8.6);
  // far sidewalk + buildings across the street
  boxMM('paving', 0xbbbbbb, -16, -0.3, 18.2, 16, 0, 21);
  boxMM('vc', 0x9a9a98, -16, -0.3, 18.15, 16, 0.02, 18.35);
  const city = new THREE.MeshBasicMaterial({ map: T.cityWindowsTex(), fog: true, color: 0x9a9a9a });
  for (const [x0, w, h] of [[-16, 9, 14], [-7, 7, 10], [0, 8, 16], [8, 8, 12]]) {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), city);
    m.position.set(x0 + w / 2, h / 2, 21); m.rotation.y = Math.PI; scene.add(m);
    boxMM('vc', 0x2a2d33, x0, 0, 21, x0 + w, 3.2, 21.3); // dark ground floor shutters
  }

  // black pedestrian railing along the curb, with a gap in front of the shop
  const railY = [0.32, 0.92];
  function railRun(x0, x1) {
    const n = Math.max(1, Math.round((x1 - x0) / 2.4));
    const seg = (x1 - x0) / n;
    for (let i = 0; i <= n; i++) cyl('vc', C.rail, 0.035, 0.035, 1.05, x0 + i * seg, 0.52, 7.6, 6);
    for (const y of railY) box('vc', C.rail, x1 - x0, 0.04, 0.04, (x0 + x1) / 2, y, 7.6);
    for (let i = 0; i < n; i++) { // inner rounded-rectangle loop of each panel
      const a = x0 + i * seg + 0.25, b = x0 + (i + 1) * seg - 0.25;
      box('vc', C.rail, b - a, 0.03, 0.03, (a + b) / 2, 0.47, 7.6);
      box('vc', C.rail, b - a, 0.03, 0.03, (a + b) / 2, 0.78, 7.6);
      box('vc', C.rail, 0.03, 0.31, 0.03, a, 0.625, 7.6);
      box('vc', C.rail, 0.03, 0.31, 0.03, b, 0.625, 7.6);
    }
    solid(x0 - 0.05, 7.55, x1 + 0.05, 7.65);
  }
  railRun(-15.5, -1.2);
  railRun(1.2, 15.5);

  // street lamps
  for (const lx of [-9, 10]) {
    cyl('vc', 0x3a3d42, 0.08, 0.11, 7, lx, 3.5, 7.95, 8);
    box('vc', 0x3a3d42, 0.08, 0.08, 1.6, lx, 6.95, 8.7);
    box('glow', 0xfff0cc, 0.45, 0.08, 0.25, lx, 6.88, 9.4);
    solid(lx - 0.12, 7.83, lx + 0.12, 8.07);
  }

  const animated = buildMilkshack(b);

  /* ================= NEIGHBOUR LEFT: 鹽水雞 (x -9.5..-3.5) ================= */
  boxMM('vc', 0xeeeeea, -9.5, 0, -3.2, -3.55, 3.2, -3.0); // lit back wall
  boxMM('vc', 0xdedbd2, -9.5, 3.0, -3.2, -3.55, 3.1, 0); // ceiling
  boxMM('stone', 0xbbbbbb, -9.5, -0.05, -3.2, -3.55, 0.005, 0);
  boxMM('plaster', 0xcfcfcc, -9.5, 0, -3.2, -9.1, 3.2, 0.05, true);
  boxMM('plaster', 0xcfcfcc, -4.1, 0, -3.2, -3.5, 3.2, 0.06, true);
  // stall cart: steel + glass display with bowls of ingredients
  boxMM('vc', C.steel, -8.4, 0, 0.05, -4.6, 0.95, 0.75, true);
  boxMM('vc', 0xdfe2e4, -8.45, 0.95, 0.0, -4.55, 1.0, 0.8);
  const dispGlass = new THREE.Mesh(new THREE.BoxGeometry(3.7, 0.4, 0.7), glass);
  dispGlass.position.set(-6.5, 1.2, 0.4); scene.add(dispGlass);
  for (let i = 0; i < 12; i++) {
    const cols = [0xf0c27a, 0x7bbf4a, 0xe8e0c8, 0xd9583a, 0x9b6b3a, 0xf3e6a0];
    cyl('vc', cols[i % 6], 0.13, 0.1, 0.08, -8.1 + (i % 6) * 0.6, 1.05, 0.2 + Math.floor(i / 6) * 0.35, 10);
  }
  solid(-9.5, -3.2, -3.5, 0.05);
  // price boards on the pier facing the street
  sign(T.priceBoardTex(), 0.5, 1.25, -3.82, 1.6, 0.07);
  sign(T.priceBoardTex(), 0.45, 1.15, -8.95, 1.6, 0.06, 0, { tint: 0xdddddd });
  // red sign + awning + lantern
  boxMM('vc', 0x9a1016, -9.4, 3.2, -0.2, -3.6, 4.35, 0.35);
  sign(T.saltChickenSignTex(), 5.7, 1.05, -6.5, 3.78, 0.356);
  boxMM('vc', 0x284b6e, -9.5, 4.45, -0.2, -3.55, 4.55, 1.2);
  boxMM('vc', 0x1c3550, -9.5, 4.35, 1.15, -3.55, 4.5, 1.25);
  const lantern = new THREE.Mesh(new THREE.SphereGeometry(0.26, 14, 10), new THREE.MeshBasicMaterial({ map: T.lanternTex(), fog: true }));
  lantern.scale.set(1, 1.3, 1); lantern.position.set(-4.5, 2.55, 0.55); scene.add(lantern);
  cyl('vc', 0x111111, 0.27, 0.27, 0.06, -4.5, 2.92, 0.55, 12);
  cyl('vc', 0x111111, 0.27, 0.27, 0.06, -4.5, 2.2, 0.55, 12);
  cyl('vc', 0x111111, 0.008, 0.008, 0.3, -4.5, 3.08, 0.55, 4);
  // upper facade
  boxMM('plaster', 0x77736d, -9.5, 4.35, -0.5, -3.5, 11.0, -0.3);
  for (const y of [6.3, 9.0]) for (const x of [-8.5, -6.0]) {
    boxMM('vc', 0x1d2026, x, y, -0.31, x + 1.8, y + 1.4, -0.29);
    boxMM('glow', 0xffc98a, x + 0.1, y + 0.1, -0.29, x + 0.8, y + 1.3, -0.28);
    boxMM('vc', 0xd8d8d4, x + 1.0, y - 0.5, -0.3, x + 1.7, y - 0.05, 0.15); // AC unit
  }

  /* ================= NEIGHBOUR RIGHT: 豆花 dessert shop (x 3.5..9.5) ================= */
  boxMM('wood', 0xf3ead6, 3.5, 0, -1.5, 4.0, 4.3, 0.05, true); // cream wood-strip pillar
  boxMM('wood', 0xf3ead6, 9.1, 0, -1.5, 9.5, 4.3, 0.05, true);
  boxMM('vc', 0xf0ede4, 4.0, 3.25, -1.5, 9.1, 3.35, 0.05); // arcade ceiling
  for (const x of [4.8, 6.3, 7.8]) cyl('glow', 0xfff6e6, 0.08, 0.08, 0.02, x, 3.24, -0.6, 10);
  // dark tiled eave + glowing sign
  boxMM('vc', 0x2b2c2e, 3.5, 4.3, -0.2, 9.5, 4.55, 0.45);
  for (let x = 3.6; x < 9.5; x += 0.25) cyl('vc', 0x3a3b3e, 0.06, 0.06, 0.62, x, 4.32, 0.14, 6, Math.PI / 2);
  boxMM('vc', 0xd8e4a8, 3.5, 4.55, -0.2, 9.5, 6.0, 0.3);
  sign(T.douhuaSignTex(), 5.9, 1.4, 6.5, 5.275, 0.306, 0, { tint: 0xf0f0f0 });
  // glass storefront set back, bright interior
  boxMM('vc', 0xf6f4ef, 4.0, 0, -5.0, 9.1, 3.25, -4.9);
  boxMM('stone', 0xdddddd, 4.0, -0.05, -5.0, 9.1, 0.005, -1.5);
  boxMM('vc', 0xffffff, 4.0, 0, -5.0, 4.1, 3.25, -1.5);
  boxMM('vc', 0xffffff, 9.0, 0, -5.0, 9.1, 3.25, -1.5);
  boxMM('vc', 0xf6f4ef, 4.0, 3.25, -5.0, 9.1, 3.3, -1.5);
  boxMM('vc', 0xe9e6dc, 5.0, 0, -4.2, 8.5, 1.0, -3.6); // dessert counter
  boxMM('vc', 0xbfc3c6, 5.0, 1.0, -4.25, 8.5, 1.05, -3.55);
  for (let i = 0; i < 6; i++) cyl('vc', [0xe8d8a8, 0x3b2a20, 0xf2e6d0][i % 3], 0.16, 0.12, 0.1, 5.4 + i * 0.55, 1.1, -3.9, 10);
  boxMM('vc', 0xf5f5f5, 6.2, 2.5, -4.9, 7.4, 2.85, -4.6); // wall AC
  boxMM('glow', 0xfffbf0, 4.6, 3.24, -4.2, 8.6, 3.25, -2.2); // ceiling light panel
  const df = new THREE.Mesh(new THREE.PlaneGeometry(5.1, 3.1), glass); df.position.set(6.55, 1.6, -1.5); scene.add(df);
  boxMM('vc', 0x9fa3a6, 6.5, 0, -1.55, 6.56, 3.25, -1.45);
  solid(4.0, -5.0, 9.1, -1.45);
  boxMM('glow', 0xff2a1a, 4.1, 2.9, -1.46, 4.55, 3.05, -1.44); // red LED counter
  // upper facade
  boxMM('plaster', 0x9a9890, 3.5, 6.0, -0.5, 9.5, 11.5, -0.3);
  for (const y of [7.0, 9.6]) for (const x of [4.3, 7.0]) {
    boxMM('vc', 0x1b1e24, x, y, -0.31, x + 1.9, y + 1.3, -0.29);
    if ((x + y) % 2 > 0.6) boxMM('glow', 0x6b80a8, x + 0.1, y + 0.1, -0.29, x + 1.8, y + 1.2, -0.28);
  }

  /* ================= FAR NEIGHBOURS (shuttered) ================= */
  for (const [x0, x1, col] of [[-16, -9.5, 0x6a6660], [9.5, 16, 0x7a756e]]) {
    boxMM('plaster', col, x0, 0, -1.0, x1, 10, -0.5, true);
    boxMM('shutter', 0xffffff, x0 + 0.4, 0, -0.5, x1 - 0.4, 2.8, -0.4);
    boxMM('vc', 0x2a2c30, x0, 2.9, -0.5, x1, 3.6, 0.3);
    for (const y of [5, 7.6]) boxMM('vc', 0x1b1e24, x0 + 1, y, -0.5, x1 - 1, y + 1.4, -0.45);
  }
  solid(-16, -1.0, -9.5, -0.4);
  solid(9.5, -1.0, 16, -0.4);

  /* ================= PEOPLE + SCOOTER ================= */
  const person = (...a) => personP(b, ...a);
  person(-2.55, 1.05, Math.PI, 0xd9d3c6, 0x3b3f4a, 0x1a1410, { bag: 0x3a3a3a });
  person(-2.95, 2.0, Math.PI + 0.3, 0x7c8c99, 0x22252b, 0x2a1d14, { scale: 0.95 });
  scooter(b, 4.9, 6.4, 0.25);
  solid(4.5, 5.6, 5.3, 7.2);

  // world bounds
  solid(-16, -6, -15.6, 18); solid(15.6, -6, 16, 18); solid(-16, 17.6, 16, 18);

  const drawMeshes = b.finish();

  /* ---------------- lights ---------------- */
  scene.add(new THREE.HemisphereLight(0x7f8db8, 0x2a2622, 1.1));
  const pl = (c, i, x, y, z, d = 0) => { const l = new THREE.PointLight(c, i, d, 2); l.position.set(x, y, z); scene.add(l); return l; };
  pl(0xff4a3a, 6, -6.5, 3.2, 1.6);        // red neighbour
  pl(0xfff4dc, 7, 6.5, 3.0, 0.6);         // dessert shop
  pl(0xffd9a0, 45, -9, 6.6, 9.2);         // street lamp L
  pl(0xffd9a0, 45, 10, 6.6, 9.2);         // street lamp R

  return { colliders, animated, mergedMeshes: drawMeshes };
}
