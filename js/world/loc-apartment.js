// Apartment: a small run-down rooftop-addition room (頂樓加蓋) at night.
// Room x -2..2, z -2.5..2.5 (window wall at z = -2.5, door wall at z = +2.5), ceiling 2.6.
import * as THREE from 'three';
import { makeBuilder } from './builder.js';
import * as W from './textures.js';
import { stool, pottedPlant } from './props.js';

export const FURNITURE_SLOTS = ['bedframe', 'desk', 'tv', 'plant', 'rug', 'fridge', 'aircon'];

export function buildApartment() {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x06080f);
  const colliders = [];
  const b = makeBuilder(scene, colliders);
  const { boxMM, box, cyl, sphere, sign } = b;
  const H = 2.6;

  /* ---------- shell ---------- */
  boxMM('tile', 0xffffff, -2, -0.05, -2.5, 2, 0, 2.5);
  // walls (with a window hole in the back wall x -0.9..0.9, y 1.0..2.1)
  boxMM('peel', 0xffffff, -2.1, 0, -2.6, -0.9, H, -2.5);
  boxMM('peel', 0xffffff, 0.9, 0, -2.6, 2.1, H, -2.5);
  boxMM('peel', 0xffffff, -0.9, 0, -2.6, 0.9, 1.0, -2.5);
  boxMM('peel', 0xffffff, -0.9, 2.1, -2.6, 0.9, H, -2.5);
  boxMM('peel', 0xffffff, -2.1, 0, -2.6, -2.0, H, 2.6);
  boxMM('peel', 0xffffff, 2.0, 0, -2.6, 2.1, H, 2.6);
  boxMM('peel', 0xffffff, -2.1, 0, 2.5, 0.35, H, 2.6);
  boxMM('peel', 0xffffff, 1.35, 0, 2.5, 2.1, H, 2.6);
  boxMM('peel', 0xffffff, 0.35, 2.1, 2.5, 1.35, H, 2.6);
  b.solid(-2.1, -2.6, 2.1, -2.5); b.solid(-2.1, -2.6, -2.0, 2.6); b.solid(2.0, -2.6, 2.1, 2.6); b.solid(-2.1, 2.5, 2.1, 2.6);
  // skirting + grime band
  boxMM('vc', 0x5b5a4c, -2.0, 0, -2.5, 2.0, 0.08, -2.48);
  boxMM('vc', 0x5b5a4c, -2.0, 0, -2.5, -1.98, 0.08, 2.5);
  boxMM('vc', 0x5b5a4c, 1.98, 0, -2.5, 2.0, 0.08, 2.5);
  // corrugated metal ceiling with steel purlins (rooftop addition)
  boxMM('vc', 0xb8b9b4, -2.0, H, -2.5, 2.0, H + 0.05, 2.5);
  for (let x = -1.9; x < 2; x += 0.2) boxMM('vc', 0x8f908b, x, H - 0.03, -2.5, x + 0.06, H, 2.5);
  for (const z of [-1.2, 0.4, 1.8]) boxMM('vc', 0x4a4d50, -2.0, H - 0.16, z, 2.0, H - 0.03, z + 0.1);

  /* ---------- window + night view ---------- */
  const wy0 = 1.0, wy1 = 2.1;
  boxMM('vc', 0x9aa0a3, -0.92, wy0 - 0.03, -2.56, 0.92, wy0, -2.4);   // sill
  boxMM('vc', 0x9aa0a3, -0.92, wy1, -2.56, 0.92, wy1 + 0.03, -2.5);
  boxMM('vc', 0x9aa0a3, -0.92, wy0, -2.56, -0.89, wy1, -2.5);
  boxMM('vc', 0x9aa0a3, 0.89, wy0, -2.56, 0.92, wy1, -2.5);
  boxMM('vc', 0x9aa0a3, -0.02, wy0, -2.56, 0.02, wy1, -2.52);         // sliding frame meet
  // iron grille outside the window (鐵窗)
  for (let x = -0.85; x <= 0.86; x += 0.17) boxMM('vc', 0x2e3134, x - 0.012, wy0, -2.78, x + 0.012, wy1, -2.76);
  boxMM('vc', 0x2e3134, -0.9, 1.55, -2.79, 0.9, 1.58, -2.75);
  boxMM('vc', 0x2e3134, -0.9, wy0, -2.8, 0.9, wy0 + 0.03, -2.6);
  boxMM('vc', 0x2e3134, -0.9, wy1 - 0.03, -2.8, 0.9, wy1, -2.6);
  const glassW = new THREE.Mesh(new THREE.PlaneGeometry(1.8, 1.1), new THREE.MeshBasicMaterial({ color: 0x8fb0d0, transparent: true, opacity: 0.08, depthWrite: false }));
  glassW.position.set(0, 1.55, -2.54); scene.add(glassW);
  const sky = sign(W.skylineWideTex(3), 78, 6.5, 0.6, 0.9, -14);
  sky.material.fog = false;
  // half-open curtain (faded floral)
  boxMM('vc', 0x7a5a6a, -1.15, 0.95, -2.46, -0.62, 2.25, -2.4);
  for (let i = 0; i < 6; i++) boxMM('vc', i % 2 ? 0x6a4a5a : 0x8a6a7a, -1.15 + i * 0.09, 0.95, -2.4, -1.1 + i * 0.09, 2.25, -2.38);
  boxMM('vc', 0x888888, -1.3, 2.26, -2.46, 1.1, 2.28, -2.42);
  // laundry line under the ceiling with a shirt and towel
  boxMM('vc', 0x333333, -2.0, 2.2, -1.95, 2.0, 2.21, -1.94);
  boxMM('vc', 0x3f6fa8, 0.8, 1.6, -1.98, 1.3, 2.2, -1.92);
  boxMM('vc', 0xe0d8c8, 1.45, 1.7, -1.97, 1.75, 2.2, -1.93);

  /* ---------- old window-type AC (rusty, broken) high on the right wall ---------- */
  boxMM('vc', 0xc9bfa6, 1.62, 1.75, 1.1, 2.0, 2.3, 1.75);
  for (let y = 1.82; y < 2.25; y += 0.06) boxMM('vc', 0x8f866e, 1.61, y, 1.15, 1.62, y + 0.03, 1.7);
  boxMM('vc', 0x7a5530, 1.6, 1.75, 1.1, 1.63, 1.79, 1.75); // rust drip
  boxMM('vc', 0x6b5a3a, 1.95, 1.4, 1.4, 1.97, 1.75, 1.42);

  /* ---------- door (steel, with peephole), front wall ---------- */
  boxMM('vc', 0x6b6f6a, 0.3, 0, 2.47, 0.35, 2.15, 2.5);
  boxMM('vc', 0x6b6f6a, 1.35, 0, 2.47, 1.4, 2.15, 2.5);
  boxMM('vc', 0x6b6f6a, 0.3, 2.1, 2.47, 1.4, 2.15, 2.5);
  boxMM('vc', 0x8a3a2c, 0.35, 0.02, 2.46, 1.35, 2.1, 2.5);
  boxMM('vc', 0x7a3226, 0.45, 0.2, 2.455, 1.25, 1.0, 2.46);
  boxMM('vc', 0x7a3226, 0.45, 1.15, 2.455, 1.25, 1.95, 2.46);
  cyl('vc', 0xc8b070, 0.025, 0.025, 0.14, 0.5, 1.05, 2.42, 8, 0, 0, Math.PI / 2);
  cyl('vc', 0x111111, 0.015, 0.015, 0.02, 0.85, 1.6, 2.455, 8, Math.PI / 2);
  // shoes + delivery bag by the door
  boxMM('vc', 0xdedede, 0.5, 0, 2.05, 0.62, 0.08, 2.32); boxMM('vc', 0xdedede, 0.66, 0, 2.05, 0.78, 0.08, 2.32);
  boxMM('vc', 0x2a2a2a, 1.0, 0, 2.15, 1.25, 0.05, 2.25);
  boxMM('vc', 0xe2452a, -0.35, 0, 2.0, 0.15, 0.42, 2.42, true);             // thermal delivery backpack (飯到了 orange-red)
  boxMM('vc', 0xffffff, -0.25, 0.22, 1.995, 0.05, 0.3, 2.0);
  // calendar + a torn poster
  sign(W.calendarTex(), 0.3, 0.42, 1.99, 1.55, 0.1, -Math.PI / 2, { lit: true });
  sign(W.posterBandTex(), 0.55, 0.78, -1.99, 1.55, 0.6, Math.PI / 2, { lit: true });
  // light switch + exposed conduit
  boxMM('vc', 0xe8e4d8, 0.12, 1.25, 2.48, 0.2, 1.37, 2.5);
  boxMM('vc', 0xd8d4c8, 0.14, 1.37, 2.47, 0.18, H, 2.5);
  boxMM('vc', 0xd8d4c8, 0.14, H - 0.06, -0.02, 0.18, H - 0.02, 2.5);

  /* ---------- base stuff: mattress on floor, plastic stool, standing fan, bulb ---------- */
  const mattress = new THREE.Group(); scene.add(mattress);
  const mb = makeBuilder(mattress);
  mb.boxMM('vc', 0xd9d2bd, -1.95, 0, -2.45, -0.6, 0.18, -0.5);
  mb.boxMM('vc', 0xb9ae94, -1.95, 0.02, -2.45, -0.6, 0.05, -0.5);
  mb.boxMM('vc', 0x6f8fb0, -1.9, 0.18, -1.6, -0.65, 0.24, -0.55);   // crumpled blanket
  mb.box('vc', 0x6f8fb0, 0.5, 0.1, 0.4, -1.1, 0.25, -1.0, 0, 0.4, 0);
  mb.boxMM('vc', 0xeeeeea, -1.8, 0.18, -2.4, -1.2, 0.3, -2.05);       // pillow
  mb.finish();
  stool(b, 1.15, -0.95, 0x2f6fb8, 0.42);
  b.solid(0.95, -1.15, 1.35, -0.75);
  // instant noodle cup + phone charger on the stool, kettle on floor
  cyl('vc', 0xf0e6d0, 0.06, 0.05, 0.1, 1.15, 0.5, -0.95, 10);
  cyl('vc', 0xc8241b, 0.062, 0.062, 0.02, 1.15, 0.56, -0.95, 10);
  cyl('vc', 0xd8d8d8, 0.1, 0.12, 0.22, 0.62, 0.11, -2.25, 10);
  boxMM('vc', 0xf4f4f0, -0.05, 0, -2.4, 0.3, 0.32, -2.1); // cardboard box
  boxMM('vc', 0xb08a5a, -0.05, 0, -2.4, 0.3, 0.3, -2.1);
  // standing fan (head animated)
  const fx = 1.6, fz = 0.35;
  cyl('vc', 0xe8e8e8, 0.2, 0.22, 0.05, fx, 0.025, fz, 14);
  cyl('vc', 0xdddddd, 0.025, 0.025, 1.0, fx, 0.55, fz, 8);
  b.solid(fx - 0.22, fz - 0.22, fx + 0.22, fz + 0.22);
  const fanHead = new THREE.Group(); fanHead.position.set(fx, 1.1, fz); fanHead.rotation.y = -Math.PI / 2 - 0.5; scene.add(fanHead);
  const fh = makeBuilder(fanHead);
  fh.cyl('vc', 0xe8e8e8, 0.07, 0.07, 0.16, 0, 0, -0.06, 10, Math.PI / 2);
  for (let r = 0.08; r <= 0.25; r += 0.055) {
    const t = new THREE.TorusGeometry(r, 0.006, 4, 24); fh.add('vc', t, 0xf2f2f2, fh.M(0, 0, 0.06));
  }
  for (let i = 0; i < 8; i++) fh.box('vc', 0xf2f2f2, 0.005, 0.5, 0.005, 0, 0, 0.06, 0, 0, i * Math.PI / 8);
  fh.finish();
  const blades = new THREE.Group(); blades.position.set(0, 0, 0.03); fanHead.add(blades);
  const bb = makeBuilder(blades);
  for (let i = 0; i < 3; i++) bb.box('vc', 0x8fc4e8, 0.09, 0.2, 0.01, Math.sin(i * 2.094) * 0.12, Math.cos(i * 2.094) * 0.12, 0, 0, 0, -i * 2.094);
  bb.finish();
  // bare bulb on a wire
  cyl('vc', 0x111111, 0.006, 0.006, 0.4, 0, H - 0.2, 0, 4);
  cyl('vc', 0x222222, 0.03, 0.03, 0.06, 0, H - 0.42, 0, 8);
  const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.055, 12, 8), new THREE.MeshBasicMaterial({ color: 0xfff1c8 }));
  bulb.scale.set(1, 1.3, 1); bulb.position.set(0, H - 0.5, 0); scene.add(bulb);

  /* ---------- furniture slots (hidden until owned) ---------- */
  const furn = {};
  function slot(id, fn, coll = []) {
    const g = new THREE.Group(); g.visible = false; scene.add(g);
    const fb = makeBuilder(g);
    fn(fb);
    fb.finish();
    const cs = coll.map(([a, c, d, e]) => { const k = b.solid(a, c, d, e); k.off = true; return k; });
    furn[id] = { group: g, colliders: cs };
  }
  slot('bedframe', (f) => {
    f.boxMM('wood', 0xb08a60, -1.98, 0, -2.48, -0.52, 0.32, -0.42);
    f.boxMM('wood', 0x9a7448, -1.98, 0.32, -2.48, -0.52, 0.85, -2.4);  // headboard
    f.boxMM('vc', 0xf2eee4, -1.93, 0.32, -2.4, -0.57, 0.52, -0.47);
    f.boxMM('vc', 0x4a7ab8, -1.93, 0.52, -1.5, -0.57, 0.57, -0.47);    // neat duvet
    f.boxMM('vc', 0x3e6aa0, -1.93, 0.4, -1.5, -1.9, 0.57, -0.47);
    f.boxMM('vc', 0xffffff, -1.8, 0.52, -2.35, -1.25, 0.64, -2.05);
    f.boxMM('vc', 0xffffff, -1.2, 0.52, -2.35, -0.67, 0.64, -2.05);
  }, [[-1.98, -2.48, -0.52, -0.42]]);
  slot('desk', (f) => {
    f.boxMM('wood', 0xc9a87a, 1.35, 0.72, -2.1, 1.98, 0.76, -0.95);
    for (const [x, z] of [[1.38, -2.07], [1.95, -2.07], [1.38, -0.98], [1.95, -0.98]]) f.boxMM('vc', 0x333333, x - 0.02, 0, z - 0.02, x + 0.02, 0.72, z + 0.02);
    f.boxMM('vc', 0x2a2c30, 1.5, 0.76, -1.75, 1.85, 0.78, -1.3);       // laptop base
    f.add('vc', new THREE.BoxGeometry(0.02, 0.24, 0.45), 0x2a2c30, f.M(1.86, 0.89, -1.52, 0, 0, 0.25));
    f.add('glow', new THREE.BoxGeometry(0.005, 0.21, 0.41), 0x9ac8ff, f.M(1.845, 0.89, -1.52, 0, 0, 0.25));
    f.cyl('vc', 0x222222, 0.06, 0.07, 0.02, 1.85, 0.77, -2.0, 10);      // desk lamp
    f.box('vc', 0x222222, 0.02, 0.35, 0.02, 1.85, 0.94, -2.0, 0.3);
    f.box('glow', 0xfff4d0, 0.1, 0.03, 0.1, 1.85, 1.1, -1.92);
    f.boxMM('vc', 0xe8e0c0, 1.45, 0.76, -1.15, 1.7, 0.8, -1.0);       // notebook
  }, [[1.33, -2.12, 2.0, -0.93]]);
  slot('tv', (f) => {
    f.boxMM('wood', 0x6a4a30, -2.0, 0, 0.3, -1.6, 0.45, 1.5);
    f.boxMM('vc', 0x111111, -1.85, 0.45, 0.85, -1.75, 0.5, 0.95);
    f.boxMM('vc', 0x111111, -1.86, 0.5, 0.35, -1.8, 1.12, 1.45);
  }, [[-2.0, 0.3, -1.6, 1.5]]);
  const tvScreen = sign(W.tvScreenTex(), 1.04, 0.56, -1.795, 0.81, 0.9, Math.PI / 2, { parent: furn.tv.group });
  slot('plant', (f) => {
    pottedPlant(f, -0.42, -2.2, 0.95, 0xd8d0c0, 0x3a7a32);
  }, [[-0.65, -2.45, -0.2, -1.95]]);
  slot('rug', (f) => {
    f.boxMM('vc', 0xa8453a, -0.9, 0.0, -0.2, 0.9, 0.012, 1.4);
    f.boxMM('vc', 0xe8c87a, -0.8, 0.0, -0.1, 0.8, 0.014, 1.3);
    f.boxMM('vc', 0xa8453a, -0.7, 0.0, 0.0, 0.7, 0.016, 1.2);
    f.boxMM('vc', 0x2f5a78, -0.3, 0.0, 0.35, 0.3, 0.018, 0.85);
  });
  slot('fridge', (f) => {
    f.boxMM('vc', 0xe6e8ea, -1.95, 0, 1.9, -1.4, 0.95, 2.45);
    f.boxMM('vc', 0xd2d6da, -1.42, 0.05, 1.92, -1.39, 0.9, 2.43);
    f.boxMM('vc', 0x8a8e92, -1.39, 0.55, 2.3, -1.36, 0.8, 2.34);
    f.boxMM('vc', 0xf2d24a, -1.4, 0.7, 2.0, -1.39, 0.78, 2.08); // magnet
  }, [[-1.97, 1.88, -1.38, 2.47]]);
  slot('aircon', (f) => {
    f.boxMM('vc', 0xf6f6f4, -2.0, 2.05, -1.7, -1.78, 2.4, -0.7);
    f.boxMM('vc', 0xd8dadc, -1.78, 2.08, -1.68, -1.77, 2.13, -0.72);
    f.boxMM('glow', 0x5fd06a, -1.779, 2.3, -0.8, -1.776, 2.32, -0.77);
  });

  // fill-in clutter when NOT furnished: plastic bags + cardboard as a desk
  const bare = new THREE.Group(); scene.add(bare);
  const bf = makeBuilder(bare);
  bf.boxMM('vc', 0xb08a5a, 1.45, 0, -2.2, 1.95, 0.5, -1.6);           // cardboard box "desk"
  bf.boxMM('vc', 0x8a6a40, 1.45, 0.5, -2.2, 1.95, 0.51, -1.6);
  bf.boxMM('vc', 0xf0f0f0, 1.55, 0.51, -2.05, 1.7, 0.53, -1.85);
  bf.sphere('vc', 0xf2f2f0, 0.13, -1.65, 0.1, 1.2, 1, 0.8, 1);         // plastic bags
  bf.sphere('vc', 0xe8e0e0, 0.11, -1.45, 0.08, 1.4, 1, 0.8, 1);
  bf.finish();

  b.finish();

  /* ---------- lights ---------- */
  scene.add(new THREE.HemisphereLight(0x9aa4b8, 0x2a2620, 0.55));
  const bulbLight = b.light(0xffd9a0, 6.5, 0, H - 0.6, 0);
  b.light(0x6f86c8, 1.6, 0, 1.6, -2.2, 4); // cool city light through the window

  let fanAngle = 0;
  return {
    scene, colliders,
    title: '我的房間 My room',
    spawn: { x: 0.45, z: 1.25, yaw: 0.12, pitch: -0.1 },
    interactables: [
      { id: 'bed', label: '睡覺 Sleep', x: -1.25, z: -1.4, r: 1.25 },
      { id: 'door', label: '出門 Go out', x: 0.85, z: 2.3, r: 1.0 },
    ],
    vehicleSpot: null,
    setFurniture(slots) {
      for (const id of FURNITURE_SLOTS) {
        const on = slots.has(id);
        furn[id].group.visible = on;
        for (const c of furn[id].colliders) c.off = !on;
      }
      mattress.visible = !slots.has('bedframe');
      bare.visible = !slots.has('desk');
    },
    update(dt, t) {
      fanAngle += dt * 22; blades.rotation.z = fanAngle;
      fanHead.rotation.y = -Math.PI / 2 - 0.5 + Math.sin(t * 0.5) * 0.6;
      bulbLight.intensity = 6.5 + (Math.random() < 0.01 ? -2.5 : 0);
      if (furn.tv.group.visible) tvScreen.material.color.setScalar(0.85 + Math.sin(t * 3.1) * 0.08 + Math.sin(t * 7.3) * 0.05);
    },
  };
}
