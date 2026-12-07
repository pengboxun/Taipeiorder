// Milkshack 鮮奶小屋 — static world geometry.
// Coordinates: +x = right along the street, +z = toward the street/viewer, y up. Shop facade at z = 0.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import * as T from './scene-textures.js';

const V3 = THREE.Vector3;

export function buildWorld(scene) {
  const colliders = [];
  const animated = {};
  const buckets = new Map();
  let cur = new THREE.Matrix4();
  const tmpN = new V3(), tmpP = new V3();

  /* ---------------- materials ---------------- */
  const lambert = (opts) => new THREE.MeshLambertMaterial({ vertexColors: true, ...opts });
  const mats = {
    vc: lambert({}),
    glow: new THREE.MeshBasicMaterial({ vertexColors: true, fog: true }),
    paving: lambert({ map: T.pavingTex() }),
    asphalt: lambert({ map: T.asphaltTex() }),
    plaster: lambert({ map: T.plasterTex() }),
    wood: lambert({ map: T.woodTex() }),
    checker: lambert({ map: T.checkerTex() }),
    stone: lambert({ map: T.stoneFloorTex() }),
    shutter: lambert({ map: T.shutterTex() }),
  };
  // world-space UV scale (texture repeats per metre)
  const uvScale = { paving: 1 / 1.4, asphalt: 1 / 3, plaster: 1 / 1.5, wood: 1 / 1.6, checker: 1 / 1.3, stone: 1 / 1.2, shutter: 1 / 0.8 };

  function add(key, geo, color = 0xffffff, local = null) {
    const m = local ? cur.clone().multiply(local) : cur.clone();
    geo.applyMatrix4(m);
    const n = geo.attributes.position.count;
    const col = new Float32Array(n * 3);
    const c = new THREE.Color(color);
    for (let i = 0; i < n; i++) { col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b; }
    geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
    const s = uvScale[key];
    if (s) { // triplanar-ish world UVs so tiling is consistent across merged boxes
      const pos = geo.attributes.position, nor = geo.attributes.normal, uv = geo.attributes.uv;
      for (let i = 0; i < n; i++) {
        tmpP.fromBufferAttribute(pos, i); tmpN.fromBufferAttribute(nor, i);
        const ax = Math.abs(tmpN.x), ay = Math.abs(tmpN.y), az = Math.abs(tmpN.z);
        if (ay >= ax && ay >= az) uv.setXY(i, tmpP.x * s, -tmpP.z * s);
        else if (ax >= az) uv.setXY(i, tmpP.z * s * -Math.sign(tmpN.x), tmpP.y * s);
        else uv.setXY(i, tmpP.x * s * Math.sign(tmpN.z), tmpP.y * s);
      }
    }
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(geo);
  }
  const M = (x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) =>
    new THREE.Matrix4().compose(new V3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)), new V3(1, 1, 1));

  /** axis-aligned box from min/max corners (in current frame) */
  function boxMM(key, color, x0, y0, z0, x1, y1, z1, solid = false) {
    add(key, new THREE.BoxGeometry(x1 - x0, y1 - y0, z1 - z0), color, M((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2));
    if (solid) colliders.push({ minX: Math.min(x0, x1), maxX: Math.max(x0, x1), minZ: Math.min(z0, z1), maxZ: Math.max(z0, z1) });
  }
  function box(key, color, w, h, d, x, y, z, rx = 0, ry = 0, rz = 0) {
    add(key, new THREE.BoxGeometry(w, h, d), color, M(x, y, z, rx, ry, rz));
  }
  function cyl(key, color, rt, rb, h, x, y, z, seg = 10, rx = 0, ry = 0, rz = 0) {
    add(key, new THREE.CylinderGeometry(rt, rb, h, seg), color, M(x, y, z, rx, ry, rz));
  }
  function sphere(key, color, r, x, y, z, sx = 1, sy = 1, sz = 1) {
    const g = new THREE.SphereGeometry(r, 10, 7);
    g.scale(sx, sy, sz);
    add(key, g, color, M(x, y, z));
  }
  function group(x, z, ry, fn) {
    const prev = cur; cur = cur.clone().multiply(M(x, 0, z, 0, ry, 0)); fn(); cur = prev;
  }
  function solid(x0, z0, x1, z1) { colliders.push({ minX: x0, maxX: x1, minZ: z0, maxZ: z1 }); }

  /** individually textured planes (signs). Unlit so they read as illuminated. */
  function sign(tex, w, h, x, y, z, ry = 0, opts = {}) {
    const mat = new THREE.MeshBasicMaterial({
      map: tex, transparent: !!opts.transparent, side: opts.double ? THREE.DoubleSide : THREE.FrontSide,
      color: opts.tint ?? 0xffffff, depthWrite: !opts.transparent, blending: opts.additive ? THREE.AdditiveBlending : THREE.NormalBlending,
      opacity: opts.opacity ?? 1, fog: true,
    });
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat);
    mesh.position.set(x, y, z);
    mesh.rotation.set(opts.rx || 0, ry, 0);
    if (opts.order) mesh.renderOrder = opts.order;
    scene.add(mesh);
    return mesh;
  }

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
  const glass = new THREE.MeshBasicMaterial({ color: 0x9fd8e0, transparent: true, opacity: 0.14, depthWrite: false, side: THREE.DoubleSide, fog: true });
  const gp = new THREE.Mesh(new THREE.PlaneGeometry(0.6, 2.62), glass); gp.position.set(0.7, 1.35, -0.06); scene.add(gp);
  boxMM('vc', C.steelDark, 0.38, 0, -0.1, 0.42, 2.7, -0.02);
  boxMM('vc', C.steelDark, 0.98, 0, -0.1, 1.02, 2.7, -0.02);
  solid(0.38, -0.12, 1.02, 0.0);
  sign(T.decalTex(), 0.5, 0.5, 0.7, 1.35, -0.05, 0, { transparent: true });
  // door hinged at x=2.0, swung open inward
  const door = new THREE.Mesh(new THREE.PlaneGeometry(0.96, 2.6), glass);
  door.position.set(1.97, 1.32, -0.5); door.rotation.y = Math.PI / 2; scene.add(door);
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
  function person(x, z, ry, shirt, pants, hair, opts = {}) {
    group(x, z, ry, () => {
      const s = opts.scale || 1;
      box('vc', pants, 0.13 * s, 0.82 * s, 0.15 * s, -0.08 * s, 0.41 * s, 0);
      box('vc', pants, 0.13 * s, 0.82 * s, 0.15 * s, 0.08 * s, 0.41 * s, 0);
      box('vc', 0xeeeeee, 0.14 * s, 0.08 * s, 0.24 * s, -0.08 * s, 0.04 * s, 0.03);
      box('vc', 0xeeeeee, 0.14 * s, 0.08 * s, 0.24 * s, 0.08 * s, 0.04 * s, 0.03);
      box('vc', shirt, 0.38 * s, 0.6 * s, 0.22 * s, 0, 1.12 * s, 0);
      box('vc', shirt, 0.1 * s, 0.56 * s, 0.11 * s, -0.25 * s, 1.1 * s, 0, 0, 0, 0.08);
      box('vc', shirt, 0.1 * s, 0.56 * s, 0.11 * s, 0.25 * s, 1.1 * s, 0, 0, 0, -0.08);
      sphere('vc', 0xe2b894, 0.12 * s, 0, 1.56 * s, 0);
      sphere('vc', hair, 0.128 * s, 0, 1.6 * s, -0.02, 1, 0.8, 1);
      if (opts.cap) { cyl('vc', 0x111111, 0.13, 0.13, 0.06, 0, 1.66 * s, 0, 10); box('vc', 0x111111, 0.2, 0.02, 0.12, 0, 1.64 * s, 0.13); }
      if (opts.mask) box('vc', 0xbfd6ea, 0.16, 0.08, 0.04, 0, 1.52 * s, 0.11);
      if (opts.bag) box('vc', opts.bag, 0.3, 0.38, 0.16, 0, 1.15 * s, -0.19);
    });
    solid(x - 0.25, z - 0.25, x + 0.25, z + 0.25);
  }
  person(-2.55, 1.05, Math.PI, 0xd9d3c6, 0x3b3f4a, 0x1a1410, { bag: 0x3a3a3a });
  person(-2.95, 2.0, Math.PI + 0.3, 0x7c8c99, 0x22252b, 0x2a1d14, { scale: 0.95 });
  person(-1.1, -1.05, 0, 0x26282c, 0x1f2024, 0x111111, { cap: true, mask: true }); // staff behind window
  colliders.pop(); // staff is behind the counter anyway

  // parked scooter (simple primitives)
  group(4.9, 6.4, 0.25, () => {
    const body = 0x8fb7c9;
    cyl('vc', 0x151515, 0.22, 0.22, 0.12, 0, 0.22, 0.62, 14, 0, 0, Math.PI / 2);
    cyl('vc', 0x151515, 0.22, 0.22, 0.12, 0, 0.22, -0.62, 14, 0, 0, Math.PI / 2);
    box('vc', body, 0.36, 0.38, 0.75, 0, 0.5, -0.4);
    box('vc', 0x1a1a1a, 0.32, 0.1, 0.62, 0, 0.76, -0.38);
    box('vc', 0x333333, 0.3, 0.08, 0.5, 0, 0.32, 0.1);
    box('vc', body, 0.38, 0.75, 0.12, 0, 0.75, 0.45, -0.25, 0, 0);
    cyl('vc', 0x222222, 0.025, 0.025, 0.7, 0, 1.18, 0.5, 6, 0, 0, Math.PI / 2);
    box('glow', 0xfff4d8, 0.14, 0.08, 0.04, 0, 1.05, 0.56);
    box('vc', 0x777777, 0.04, 0.55, 0.04, 0, 0.5, 0.62, -0.3, 0, 0);
    box('vc', 0xc23b2a, 0.3, 0.26, 0.3, 0, 0.95, -0.8); // top box
  });
  solid(4.5, 5.6, 5.3, 7.2);

  // world bounds
  solid(-16, -6, -15.6, 18); solid(15.6, -6, 16, 18); solid(-16, 17.6, 16, 18);

  /* ---------------- merge buckets ---------------- */
  let drawMeshes = 0;
  for (const [key, geos] of buckets) {
    const merged = mergeGeometries(geos, false);
    const mesh = new THREE.Mesh(merged, mats[key]);
    mesh.matrixAutoUpdate = false;
    scene.add(mesh);
    drawMeshes++;
    geos.forEach((g) => g.dispose());
  }

  /* ---------------- lights ---------------- */
  scene.add(new THREE.HemisphereLight(0x7f8db8, 0x2a2622, 1.1));
  const pl = (c, i, x, y, z, d = 0) => { const l = new THREE.PointLight(c, i, d, 2); l.position.set(x, y, z); scene.add(l); return l; };
  pl(0xfff0da, 14, -1.5, 2.7, -2.3);      // interior staff side
  pl(0xfff4e6, 10, 2.0, 2.7, -2.4);       // interior customer side
  pl(0xffe6c4, 9, -1.0, 2.4, 1.0);        // spill on the counter / pavement
  pl(0xb6d64a, 10, 0.0, 5.2, 2.4);        // green signboard glow
  pl(0xff4a3a, 6, -6.5, 3.2, 1.6);        // red neighbour
  pl(0xfff4dc, 7, 6.5, 3.0, 0.6);         // dessert shop
  pl(0xffd9a0, 45, -9, 6.6, 9.2);         // street lamp L
  pl(0xffd9a0, 45, 10, 6.6, 9.2);         // street lamp R

  return { colliders, animated, mergedMeshes: drawMeshes };
}
