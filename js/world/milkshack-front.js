// Milkshack 鮮奶小屋 storefront + interior (facade at z = 0, x -3.5..3.5). Shared by milkshack.html and the Shida street.
import * as THREE from 'three';
import * as T from '../scene-textures.js';
import { glassMat } from './builder.js';
import { person } from './props.js';

export function buildMilkshack(b, opts = {}) {
  const { add, M, boxMM, box, cyl, solid, sign, root } = b;
  const animated = {};
  const C = {
    green: 0x8fae2b, greenDark: 0x5d7419, steel: 0xb8bcc0, steelDark: 0x6c7075, black: 0x141414,
  };

  /* ================= MILKSHACK BUILDING (x -3.5..3.5) ================= */
  // ground-floor plaster: left pier, right pier, header over the opening
  boxMM('plaster', 0xe4e4e1, -3.5, 0, -0.25, -3.0, 3.2, 0.06, true);
  boxMM('plaster', 0xe4e4e1, 2.0, 0, -0.25, 3.5, 3.2, 0.06, true);
  boxMM('plaster', 0xe4e4e1, -3.0, 2.72, -0.25, 2.0, 3.2, 0.06);
  // dark trim around the opening (aluminium frame)
  boxMM('vc', 0x3b3f44, -3.0, 2.66, -0.06, 2.0, 2.74, 0.0);
  boxMM('vc', 0x3b3f44, -3.04, 0, -0.06, -2.98, 2.74, 0.0);
  // stone base strip along the facade
  boxMM('vc', 0x8d8f8c, -3.55, 0, 0.0, 3.55, 0.12, 0.12);

  // front order counter (light wood front, stainless top, glowing under-edge)
  boxMM('wood', 0xf2ece2, -3.0, 0.1, -0.42, 0.4, 1.04, 0.0, true);
  boxMM('vc', 0x5b3b22, -3.0, 0.0, -0.4, 0.4, 0.12, 0.02);
  boxMM('vc', C.steel, -3.06, 1.04, -0.6, 0.46, 1.09, 0.1);
  boxMM('glow', 0xfff1d0, -3.0, 0.98, 0.0, 0.4, 1.03, 0.012);
  // things on the front counter
  boxMM('vc', 0x222326, -0.9, 1.09, -0.45, -0.5, 1.14, -0.15); // POS base
  add('vc', new THREE.BoxGeometry(0.42, 0.3, 0.03), 0x1a1b1d, M(-0.7, 1.32, -0.3, -0.25, 0, 0));
  boxMM('vc', 0xf0f0f0, -2.85, 1.09, -0.35, -2.45, 1.38, -0.1); // menu stand
  boxMM('vc', 0x69a83a, -1.95, 1.09, -0.4, -1.65, 1.36, -0.2); // green acrylic stand
  boxMM('vc', 0x4b8fd6, -1.4, 1.09, -0.4, -1.2, 1.22, -0.25); // card reader
  for (let i = 0; i < 4; i++) cyl('vc', 0xe9e2d0, 0.045, 0.035, 0.16, -2.3 + i * 0.12, 1.17, -0.45, 8); // sample cups
  // spill light on the pavement
  sign(T.spillTex(), 6.0, 4.0, -0.7, 0.012, 1.9, 0, { transparent: true, additive: true, opacity: 0.32, rx: -Math.PI / 2 });

  // fixed glass panel with green round logo decal + open glass door
  const glass = glassMat();
  const gp = new THREE.Mesh(new THREE.PlaneGeometry(0.6, 2.62), glass); gp.position.set(0.7, 1.35, -0.06); root.add(gp);
  boxMM('vc', C.steelDark, 0.38, 0, -0.1, 0.42, 2.7, -0.02);
  boxMM('vc', C.steelDark, 0.98, 0, -0.1, 1.02, 2.7, -0.02);
  solid(0.38, -0.12, 1.02, 0.0);
  sign(T.decalTex(), 0.5, 0.5, 0.7, 1.35, -0.05, 0, { transparent: true });
  // door hinged at x=2.0, swung open inward
  const door = new THREE.Mesh(new THREE.PlaneGeometry(0.96, 2.6), glass);
  door.position.set(1.97, 1.32, -0.5); door.rotation.y = Math.PI / 2; root.add(door);
  boxMM('vc', C.steelDark, 1.94, 0, -0.98, 2.0, 2.64, -0.94);
  cyl('vc', C.steel, 0.018, 0.018, 1.0, 1.9, 1.15, -0.85, 6);
  solid(1.92, -1.0, 2.02, 0.0);
  boxMM('vc', 0x9a9b98, 1.0, 0, -0.05, 2.0, 0.04, 0.25); // threshold step

  // tall green poster beside the door + small vertical side banner
  sign(T.posterTex(), 0.68, 1.92, 2.62, 1.55, 0.065, 0, { tint: 0xe8e8e8 });
  sign(T.sideBannerTex(), 0.32, 1.28, -3.25, 1.75, 0.07, 0, { tint: 0xe0e0e0 });
  boxMM('vc', 0x2b2b2b, -3.43, 2.42, 0.06, -3.07, 2.44, 0.09);

  // promo banner (cream -> orange), hung on a black bar, tilted out at the top
  boxMM('vc', 0x111111, -3.7, 4.3, 0.08, 3.7, 4.36, 0.42);
  sign(T.bannerTex(), 7.4, 1.2, 0, 3.72, 0.33, 0, { rx: -0.14, tint: 0xf4f4f4 });
  for (const bx of [-3.6, -1.2, 1.2, 3.6]) box('vc', 0xdddddd, 0.05, 0.05, 0.05, bx, 4.3, 0.36);

  // big lime-green signboard + neon logo halo
  boxMM('vc', C.green, -3.75, 4.36, -0.1, 3.75, 6.5, 0.35);
  boxMM('vc', C.greenDark, -3.78, 6.48, -0.12, 3.78, 6.56, 0.38);
  sign(T.signboardTex(), 7.5, 2.05, 0, 5.43, 0.356);
  animated.halo = sign(T.haloTex(), 2.6, 2.6, -0.55, 5.43, 0.4, 0, { transparent: true, additive: true, opacity: 0.35, order: 2 });

  // upper storeys (dark concrete), windows with faint blue light and blue neon trim
  boxMM('plaster', 0x5c5f64, -3.5, 6.5, -0.4, 3.5, 12.2, -0.2);
  boxMM('vc', 0x2c2e33, -3.6, 12.2, -0.5, 3.6, 12.5, -0.1);
  const winMat = T.upstairsWindowTex();
  for (const [y, h, ws] of [[7.9, 1.8, [[-2.5, 2.5]]], [10.5, 1.5, [[-2.7, -0.3], [0.3, 2.7]]]]) {
    for (const [a, b] of ws) {
      sign(winMat, b - a, h, (a + b) / 2, y, -0.19);
      const g = 0x4fb2ff;
      boxMM('glow', g, a - 0.04, y - h / 2 - 0.04, -0.19, b + 0.04, y - h / 2, -0.16);
      boxMM('glow', g, a - 0.04, y + h / 2, -0.19, b + 0.04, y + h / 2 + 0.04, -0.16);
      boxMM('glow', g, a - 0.04, y - h / 2, -0.19, a, y + h / 2, -0.16);
      boxMM('glow', g, b, y - h / 2, -0.19, b + 0.04, y + h / 2, -0.16);
      boxMM('vc', 0x7b7e82, a - 0.1, y - h / 2 - 0.12, -0.2, b + 0.1, y - h / 2 - 0.05, 0.05); // sill
    }
  }
  // AC unit + bracket on the side
  boxMM('vc', 0xd8d8d4, 2.7, 9.1, -0.2, 3.4, 9.6, 0.25);
  boxMM('vc', 0x55585c, 2.75, 9.05, -0.2, 3.35, 9.1, 0.3);

  /* ================= INTERIOR ================= */
  boxMM('stone', 0xffffff, -3.4, -0.05, -5.0, 2.0, 0.005, -0.05);
  boxMM('stone', 0xffffff, 2.0, -0.05, -5.0, 3.4, 0.005, -0.2);
  boxMM('vc', 0xe8e6e0, -3.4, 3.0, -5.0, 3.4, 3.1, -0.25); // ceiling
  // checkerboard acoustic walls
  boxMM('checker', 0xffffff, -3.5, 0, -5.1, 3.5, 3.0, -5.0, true); // back
  boxMM('checker', 0xffffff, -3.5, 0, -5.1, -3.4, 3.0, -0.25, true); // left
  boxMM('checker', 0xffffff, 3.4, 0, -5.1, 3.5, 3.0, -0.25, true); // right
  // wood ceiling soffit strip over the staff side (like the photos)
  boxMM('wood', 0xb59a78, -3.4, 2.7, -1.0, 0.7, 3.0, -0.6);
  // recessed downlights
  for (const [x, z] of [[-2.2, -1.6], [-0.6, -1.6], [-2.2, -3.6], [-0.6, -3.6], [1.6, -1.3], [2.6, -2.6], [1.6, -3.9]])
    cyl('glow', 0xfff6e6, 0.11, 0.11, 0.02, x, 2.995, z, 12);

  // customer-facing inner counter (wood front facing +x, steel top) — the "inside" order point
  boxMM('wood', 0xe0cfb5, 0.1, 0.1, -3.2, 0.7, 1.04, -0.42, true);
  boxMM('vc', 0x5b3b22, 0.1, 0.0, -3.2, 0.72, 0.12, -0.42);
  boxMM('vc', C.steel, 0.05, 1.04, -3.25, 0.78, 1.09, -0.42);
  // POS terminal facing the customer
  boxMM('vc', 0x222326, 0.25, 1.09, -2.15, 0.55, 1.14, -1.75);
  add('vc', new THREE.BoxGeometry(0.03, 0.3, 0.42), 0x1a1b1d, M(0.45, 1.32, -1.95, 0, 0, 0.25));
  add('glow', new THREE.BoxGeometry(0.01, 0.26, 0.38), 0x6f5bd6, M(0.466, 1.325, -1.95, 0, 0, 0.25));
  boxMM('vc', 0x7cc04a, 0.4, 1.09, -1.2, 0.6, 1.3, -1.0); // membership stand
  boxMM('vc', 0xf5f5f5, 0.3, 1.09, -2.9, 0.6, 1.24, -2.55); // pickup tray basket
  sign(T.pickupSignTex(), 0.46, 0.36, 0.705, 0.72, -0.95, Math.PI / 2);
  // shelf blocking the way behind the counter
  boxMM('vc', C.steel, 0.1, 0.0, -5.0, 0.7, 0.04, -3.2);
  boxMM('vc', C.steel, 0.1, 0.9, -5.0, 0.7, 0.94, -3.2, true);
  for (const z of [-3.25, -4.95]) for (const x of [0.12, 0.68]) boxMM('vc', C.steelDark, x - 0.02, 0, z - 0.02, x + 0.02, 0.92, z + 0.02);
  for (let i = 0; i < 5; i++) cyl('vc', 0xeeeeee, 0.05, 0.04, 0.35, 0.4, 1.12, -3.5 - i * 0.3, 8); // cup stacks

  // stainless prep counter along the back wall with tea urns and shakers
  boxMM('vc', C.steelDark, -3.4, 0, -5.0, 0.0, 0.88, -4.35);
  boxMM('vc', C.steel, -3.4, 0.88, -5.0, 0.0, 0.92, -4.3);
  for (let i = 0; i < 4; i++) {
    cyl('vc', 0xc9ccd0, 0.17, 0.17, 0.48, -3.0 + i * 0.45, 1.16, -4.7, 12);
    cyl('vc', 0x2a2a2a, 0.04, 0.04, 0.06, -3.0 + i * 0.45, 0.98, -4.5, 6, Math.PI / 2);
  }
  for (let i = 0; i < 5; i++) cyl('vc', 0xdfe3e6, 0.045, 0.035, 0.22, -1.0 + i * 0.16, 1.03, -4.55, 8);
  boxMM('vc', 0x30343a, -0.6, 0.92, -4.95, -0.2, 1.4, -4.55); // cup sealing machine
  boxMM('vc', 0xd84a2a, -0.55, 1.2, -4.56, -0.25, 1.3, -4.54);
  // steel counter behind the front window (staff side)
  boxMM('vc', C.steelDark, -3.4, 0, -1.1, 0.1, 0.9, -0.6);
  boxMM('vc', C.steel, -3.4, 0.9, -1.15, 0.1, 0.94, -0.42);
  for (let i = 0; i < 6; i++) cyl('vc', [0xf2f2f2, 0x9fd06a, 0xe8c38a][i % 3], 0.05, 0.04, 0.2, -3.0 + i * 0.35, 1.04, -0.8, 8);
  // fridge along the left wall
  boxMM('vc', 0xcfd2d4, -3.4, 0, -4.2, -2.8, 1.9, -2.6);
  boxMM('glow', 0xbfe6ff, -2.8, 0.25, -4.05, -2.79, 1.75, -2.75);

  // signs inside: neon logo on the back wall (visible from the street), Milkshack wall sign, photo grid
  sign(T.neonLogoTex(), 0.95, 0.95, -1.6, 1.95, -4.98, 0, { transparent: true, order: 3 });
  sign(T.wallSignTex(), 1.7, 0.43, -3.38, 2.05, -2.3, Math.PI / 2, { transparent: true, order: 3 });
  sign(T.photoGridTex(), 1.6, 1.4, 3.385, 1.75, -2.4, -Math.PI / 2, { transparent: true });
  sign(T.photoGridTex(), 1.2, 1.05, 2.2, 1.75, -4.985, 0, { transparent: true });

  // two TV menu boards hanging above the inner counter, facing the customer side (+x)
  for (const [z, v] of [[-1.35, 0], [-2.45, 1]]) {
    boxMM('vc', 0x0d0d0e, 0.32, 2.05, z - 0.55, 0.38, 2.7, z + 0.55);
    sign(T.tvMenuTex(v), 1.04, 0.585, 0.385, 2.375, z, Math.PI / 2);
    box('vc', 0x222222, 0.04, 0.3, 0.04, 0.35, 2.85, z);
  }
  // also a TV visible through the front window, facing the street
  boxMM('vc', 0x0d0d0e, -2.25, 2.05, -1.0, -1.15, 2.66, -0.94);
  sign(T.tvMenuTex(1), 1.04, 0.56, -1.7, 2.355, -0.935, 0);
  boxMM('vc', 0x0d0d0e, -1.05, 2.05, -1.0, 0.05, 2.66, -0.94);
  sign(T.tvMenuTex(0), 1.04, 0.56, -0.5, 2.355, -0.935, 0);

  // trash bin + small plant in the customer area
  cyl('vc', 0x9aa0a6, 0.2, 0.18, 0.7, 3.05, 0.35, -4.6, 10);
  solid(2.8, -4.85, 3.3, -4.35);


  // staff behind the window
  person(b, -1.1, -1.05, 0, 0x26282c, 0x1f2024, 0x111111, { cap: true, mask: true, solid: false });

  /* lights */
  b.light(0xfff0da, 14, -1.5, 2.7, -2.3);      // interior staff side
  b.light(0xfff4e6, 10, 2.0, 2.7, -2.4);       // interior customer side
  b.light(0xffe6c4, 9, -1.0, 2.4, 1.0);        // spill on the counter / pavement
  b.light(0xb6d64a, 10, 0.0, 5.2, 2.4);        // green signboard glow
  return animated;
}
