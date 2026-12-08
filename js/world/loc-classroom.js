// 城南華語中心 classroom: bright room x -4..4, z -4..4, ceiling 3. Whiteboard on the front wall (z = -4),
// student desks facing it, a test desk with a monitor on the right, exit door at the back-left.
import * as THREE from 'three';
import { makeBuilder } from './builder.js';
import * as W from './textures.js';
import { pottedPlant } from './props.js';

export function buildClassroom() {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0b0f18);
  const colliders = [];
  const b = makeBuilder(scene, colliders);
  const { boxMM, box, cyl, sign, solid } = b;
  const H = 3.0;

  boxMM('lino', 0xffffff, -4, -0.05, -4, 4, 0, 4);
  boxMM('vc', 0xf4f4f0, -4, H, -4, 4, H + 0.05, 4);
  // ceiling grid + light panels
  for (let x = -4; x <= 4; x += 1.2) boxMM('vc', 0xd8d8d4, x - 0.01, H - 0.02, -4, x + 0.01, H, 4);
  for (let z = -4; z <= 4; z += 1.2) boxMM('vc', 0xd8d8d4, -4, H - 0.02, z - 0.01, 4, H, z + 0.01);
  for (const [x, z] of [[-2.4, -2.4], [0, -2.4], [2.4, -2.4], [-2.4, 0.6], [0, 0.6], [2.4, 0.6], [0, 3.0]]) boxMM('glow', 0xffffff, x - 0.55, H - 0.03, z - 0.55, x + 0.55, H - 0.02, z + 0.55);
  // walls
  boxMM('vc', 0xf2f2ee, -4.1, 0, -4.1, 4.1, H, -4.0);
  boxMM('vc', 0xf2f2ee, 4.0, 0, -4.1, 4.1, H, 4.1);
  boxMM('vc', 0xf2f2ee, -4.1, 0, 4.0, -3.4, H, 4.1);
  boxMM('vc', 0xf2f2ee, -2.3, 0, 4.0, 4.1, H, 4.1);
  boxMM('vc', 0xf2f2ee, -3.4, 2.2, 4.0, -2.3, H, 4.1);
  // left wall with windows (night city, blinds half down)
  boxMM('vc', 0xf2f2ee, -4.1, 0, -4.1, -4.0, 0.9, 4.1);
  boxMM('vc', 0xf2f2ee, -4.1, 2.4, -4.1, -4.0, H, 4.1);
  for (const z of [-4.1, -1.3, 1.5, 4.0]) boxMM('vc', 0xf2f2ee, -4.1, 0.9, z, -4.0, 2.4, z + 0.2);
  const sky = sign(W.skylineWideTex(3), 96, 8, -12, 1.4, 0, Math.PI / 2);
  sky.material.fog = false;
  for (let y = 1.9; y < 2.4; y += 0.05) boxMM('vc', 0xe8e8e2, -3.98, y, -3.9, -3.96, y + 0.035, 3.9);
  boxMM('vc', 0xb8bcc0, -4.0, 0.88, -4, -3.85, 0.92, 4);
  solid(-4.2, -4.2, 4.2, -4.0); solid(4.0, -4.2, 4.2, 4.2); solid(-4.2, 4.0, 4.2, 4.2); solid(-4.2, -4.2, -4.0, 4.2);
  // skirting
  boxMM('vc', 0x8a9aa8, -4, 0, -4, 4, 0.1, -3.98); boxMM('vc', 0x8a9aa8, 3.98, 0, -4, 4, 0.1, 4);

  // whiteboard
  boxMM('vc', 0xb8bcc0, -2.3, 0.85, -3.99, 2.3, 2.65, -3.95);
  sign(W.whiteboardTex(), 4.4, 1.72, 0, 1.75, -3.94);
  boxMM('vc', 0xb8bcc0, -2.2, 0.82, -3.95, 2.2, 0.86, -3.82);
  // teacher desk
  boxMM('wood', 0xd8c8a8, -1.2, 0, -3.3, 0.6, 0.78, -2.6, true);
  boxMM('vc', 0x3a3d42, -0.6, 0.78, -3.1, -0.1, 0.8, -2.8);
  // student desks (2 rows x 3), white tops with chairs
  for (const z of [-1.4, 0.3]) for (const x of [-2.4, -0.6, 1.2]) {
    boxMM('vc', 0xf6f6f4, x - 0.6, 0.74, z - 0.3, x + 0.6, 0.77, z + 0.3);
    for (const dx of [-0.55, 0.55]) boxMM('vc', 0x7a7e84, x + dx - 0.02, 0, z - 0.02, x + dx + 0.02, 0.74, z + 0.02);
    boxMM('vc', 0x7a7e84, x - 0.56, 0.3, z - 0.02, x + 0.56, 0.33, z + 0.02);
    for (const cx of [-0.3, 0.3]) { // chairs
      boxMM('vc', 0x2a6fa8, x + cx - 0.2, 0.44, z + 0.45, x + cx + 0.2, 0.48, z + 0.85);
      boxMM('vc', 0x2a6fa8, x + cx - 0.2, 0.48, z + 0.83, x + cx + 0.2, 0.9, z + 0.87);
      boxMM('vc', 0x555a60, x + cx - 0.02, 0, z + 0.63, x + cx + 0.02, 0.44, z + 0.67);
    }
    boxMM('vc', 0xe8e0c0, x - 0.3, 0.77, z - 0.15, x - 0.05, 0.79, z + 0.1);
    solid(x - 0.62, z - 0.32, x + 0.62, z + 0.32);
  }
  // test desk on the right with partitions and a monitor facing the room
  boxMM('vc', 0xf0f0ee, 3.0, 0.74, -1.5, 3.95, 0.78, 0.3);
  for (const z of [-1.47, 0.27]) for (const x of [3.03, 3.92]) boxMM('vc', 0x7a7e84, x - 0.02, 0, z - 0.02, x + 0.02, 0.74, z + 0.02);
  boxMM('vc', 0xc8d4e0, 3.0, 0.78, -1.55, 4.0, 1.45, -1.5);
  boxMM('vc', 0xc8d4e0, 3.0, 0.78, 0.3, 4.0, 1.45, 0.35);
  boxMM('vc', 0x222222, 3.75, 0.78, -0.75, 3.85, 0.82, -0.45);
  boxMM('vc', 0x222222, 3.78, 0.82, -0.62, 3.82, 1.0, -0.58);
  boxMM('vc', 0x1a1a1a, 3.6, 0.98, -1.12, 3.66, 1.5, -0.08);
  sign(W.monitorTex(), 0.98, 0.48, 3.595, 1.24, -0.6, -Math.PI / 2);
  boxMM('vc', 0x2a2a2a, 3.2, 0.78, -0.85, 3.4, 0.8, -0.35); // keyboard
  boxMM('vc', 0x2a6fa8, 2.3, 0.44, -0.8, 2.7, 0.48, -0.4); boxMM('vc', 0x2a6fa8, 2.26, 0.48, -0.8, 2.3, 0.9, -0.4);
  solid(2.95, -1.6, 4.0, 0.4);
  sign(W.shopSignTex('考試區', 'TEST', '#1d5788', '#ffffff'), 0.9, 0.18, 3.5, 1.6, 0.36, 0);
  // posters + clock + plant
  sign(W.charPosterTex(), 1.6, 0.8, 3.98, 1.8, 2.2, -Math.PI / 2, { lit: true });
  sign(W.mapPosterTex(), 1.4, 0.93, 2.6, 1.7, 3.98, Math.PI, { lit: true });
  sign(W.lcBoardTex(), 0.6, 0.9, 3.98, 1.7, -3.0, -Math.PI / 2, { lit: true });
  cyl('vc', 0xffffff, 0.2, 0.2, 0.04, 2.9, 2.6, -3.97, 20, Math.PI / 2);
  box('vc', 0x111111, 0.02, 0.14, 0.01, 2.9, 2.64, -3.94); box('vc', 0x111111, 0.1, 0.02, 0.01, 2.94, 2.6, -3.94);
  pottedPlant(b, 3.5, 3.5, 1.4, 0xf0f0f0, 0x3a8a3a); solid(3.2, 3.2, 3.8, 3.8);
  // exit door (back-left)
  boxMM('vc', 0x8a6a4a, -3.35, 0, 3.98, -2.35, 2.15, 4.0);
  boxMM('vc', 0xb8bcc0, -2.55, 0.95, 3.93, -2.48, 1.05, 3.98);
  boxMM('vc', 0x6a5038, -3.4, 2.15, 3.97, -2.3, 2.2, 4.0);
  sign(W.exitSignTex(), 0.5, 0.19, -2.85, 2.45, 3.97, Math.PI);
  // AC
  boxMM('vc', 0xf6f6f4, -1.0, 2.5, 3.75, 1.0, 2.85, 4.0);

  b.finish();
  scene.add(new THREE.HemisphereLight(0xffffff, 0x9a9a9a, 2.0));
  b.light(0xffffff, 10, -1.2, 2.7, -1.0);
  b.light(0xffffff, 8, 1.6, 2.7, 1.8);

  return {
    scene, colliders,
    title: '城南華語中心 · 教室',
    spawn: { x: -2.6, z: 2.6, yaw: -0.45, pitch: -0.05 },
    vehicleSpot: null,
    interactables: [
      { id: 'test-desk', label: '考試 Test', x: 2.6, z: -0.6, r: 1.3 },
      { id: 'exit', label: '出去 Exit', x: -2.85, z: 3.7, r: 0.8 },
    ],
  };
}
