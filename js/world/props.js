// Reusable low-poly props built through a builder (see builder.js). All geometry goes into merged buckets.

export function person(b, x, z, ry, shirt, pants, hair, opts = {}) {
  const { box, sphere, cyl } = b;
  b.group(x, z, ry, () => {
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
    if (opts.cap) { cyl('vc', opts.capColor ?? 0x111111, 0.13, 0.13, 0.06, 0, 1.66 * s, 0, 10); box('vc', opts.capColor ?? 0x111111, 0.2, 0.02, 0.12, 0, 1.64 * s, 0.13); }
    if (opts.mask) box('vc', 0xbfd6ea, 0.16, 0.08, 0.04, 0, 1.52 * s, 0.11);
    if (opts.apron) box('vc', opts.apron, 0.36 * s, 0.7 * s, 0.03, 0, 0.95 * s, 0.12);
    if (opts.bag) box('vc', opts.bag, 0.3, 0.38, 0.16, 0, 1.15 * s, -0.19);
  });
  if (opts.solid !== false) b.solid(x - 0.25, z - 0.25, x + 0.25, z + 0.25);
}

/** parked scooter, nose toward local +z */
export function scooter(b, x, z, ry, body = 0x8fb7c9, opts = {}) {
  const { box, cyl } = b;
  b.group(x, z, ry, () => {
    cyl('vc', 0x151515, 0.22, 0.22, 0.12, 0, 0.22, 0.62, 14, 0, 0, Math.PI / 2);
    cyl('vc', 0x151515, 0.22, 0.22, 0.12, 0, 0.22, -0.62, 14, 0, 0, Math.PI / 2);
    cyl('vc', 0x9a9a9a, 0.1, 0.1, 0.13, 0, 0.22, 0.62, 8, 0, 0, Math.PI / 2);
    box('vc', body, 0.36, 0.38, 0.75, 0, 0.5, -0.4);
    box('vc', 0x1a1a1a, 0.32, 0.1, 0.62, 0, 0.76, -0.38);
    box('vc', 0x333333, 0.3, 0.08, 0.5, 0, 0.32, 0.1);
    box('vc', body, 0.38, 0.75, 0.12, 0, 0.75, 0.45, -0.25, 0, 0);
    box('vc', body, 0.3, 0.2, 0.3, 0, 0.42, 0.62, 0, 0, 0); // front fender
    cyl('vc', 0x222222, 0.025, 0.025, 0.7, 0, 1.18, 0.5, 6, 0, 0, Math.PI / 2);
    box('vc', 0x1a1a1a, 0.08, 0.06, 0.1, -0.3, 1.18, 0.5);
    box('vc', 0x1a1a1a, 0.08, 0.06, 0.1, 0.3, 1.18, 0.5);
    box(opts.lit === false ? 'vc' : 'glow', 0xfff4d8, 0.14, 0.08, 0.04, 0, 1.05, 0.56);
    box('glow', 0xb01010, 0.16, 0.05, 0.03, 0, 0.82, -0.78);
    box('vc', 0x777777, 0.04, 0.55, 0.04, 0, 0.5, 0.62, -0.3, 0, 0);
    if (opts.topBox) box('vc', opts.topBox, 0.34, 0.28, 0.34, 0, 0.96, -0.78);
    if (opts.helmet) b.sphere('vc', opts.helmet, 0.14, 0.05, 0.96, -0.25, 1, 0.9, 1.1);
    if (opts.cover) box('vc', opts.cover, 0.4, 0.5, 1.2, 0, 0.75, -0.1); // rain cover thrown over
  });
}

export function bicycle(b, x, z, ry, frame = 0x2f6e9c) {
  const { box, cyl } = b;
  b.group(x, z, ry, () => {
    for (const zz of [0.52, -0.52]) {
      cyl('vc', 0x111111, 0.33, 0.33, 0.04, 0, 0.34, zz, 18, 0, 0, Math.PI / 2);
      cyl('vc', 0xbbbbbb, 0.27, 0.27, 0.045, 0, 0.34, zz, 12, 0, 0, Math.PI / 2);
      cyl('vc', 0x333333, 0.25, 0.25, 0.05, 0, 0.34, zz, 12, 0, 0, Math.PI / 2);
    }
    box('vc', frame, 0.04, 0.04, 0.8, 0, 0.62, 0.05, 0.25, 0, 0);
    box('vc', frame, 0.04, 0.04, 0.62, 0, 0.5, -0.24, -0.6, 0, 0);
    box('vc', frame, 0.04, 0.55, 0.04, 0, 0.6, -0.15, -0.25, 0, 0);
    box('vc', frame, 0.04, 0.6, 0.04, 0, 0.62, 0.45, 0.25, 0, 0);
    box('vc', 0x111111, 0.12, 0.05, 0.24, 0, 0.92, -0.22);
    cyl('vc', 0x222222, 0.02, 0.02, 0.5, 0, 0.98, 0.38, 6, 0, 0, Math.PI / 2);
    box('vc', 0x9a9a9a, 0.3, 0.18, 0.24, 0, 0.82, 0.62); // basket
  });
}

/** outdoor AC condenser on a bracket, facing local +z */
export function acUnit(b, x, y, z, ry = 0, color = 0xd8d8d4) {
  b.group(x, z, ry, () => {
    b.box('vc', color, 0.75, 0.52, 0.3, 0, y, 0.15);
    b.cyl('vc', 0x3a3d40, 0.17, 0.17, 0.02, -0.12, y, 0.31, 12, Math.PI / 2);
    b.box('vc', 0x55585c, 0.7, 0.04, 0.34, 0, y - 0.29, 0.17);
    b.box('vc', 0x55585c, 0.04, 0.3, 0.04, -0.3, y - 0.4, 0.05, 0.6);
    b.box('vc', 0x55585c, 0.04, 0.3, 0.04, 0.3, y - 0.4, 0.05, 0.6);
  });
}

export function pottedPlant(b, x, z, s = 1, pot = 0x8a4b2a, leaf = 0x3f7a35) {
  b.cyl('vc', pot, 0.2 * s, 0.15 * s, 0.32 * s, x, 0.16 * s, z, 10);
  b.sphere('vc', leaf, 0.28 * s, x, 0.55 * s, z, 1, 1.1, 1);
  b.sphere('vc', 0x4e9142, 0.2 * s, x + 0.12 * s, 0.75 * s, z - 0.05 * s);
  b.sphere('vc', 0x356b2e, 0.18 * s, x - 0.1 * s, 0.8 * s, z + 0.06 * s);
}

/** iron window grille (鐵窗) box in front of a window on a facade facing +z */
export function ironGrille(b, x0, x1, y0, y1, z, depth = 0.35, color = 0x6d7278) {
  const zf = z + depth;
  b.boxMM('vc', color, x0, y1 - 0.04, z, x1, y1, zf);
  b.boxMM('vc', color, x0, y0, z, x1, y0 + 0.04, zf);
  for (let x = x0; x <= x1 + 0.001; x += 0.16) b.boxMM('vc', color, x - 0.012, y0, zf - 0.025, x + 0.012, y1, zf);
  b.boxMM('vc', color, x0, (y0 + y1) / 2 - 0.015, zf - 0.03, x1, (y0 + y1) / 2 + 0.015, zf);
  b.boxMM('vc', color, x0 - 0.02, y0, z, x0 + 0.02, y1, zf);
  b.boxMM('vc', color, x1 - 0.02, y0, z, x1 + 0.02, y1, zf);
}

/** red plastic stool */
export function stool(b, x, z, color = 0xc8352a, h = 0.45) {
  b.cyl('vc', color, 0.16, 0.2, 0.05, x, h, z, 12);
  for (const [dx, dz] of [[-0.12, -0.12], [0.12, -0.12], [-0.12, 0.12], [0.12, 0.12]]) b.box('vc', color, 0.04, h, 0.04, x + dx, h / 2, z + dz);
}

/**
 * Generic Taipei apartment facade in local coords: wall spans x 0..w at z -0.25..0, facing +z, from y0 to y1.
 * Windows per floor with optional iron grilles (鐵窗), AC units, lit/dark panes, floor ledges, rooftop shed.
 */
export function facade(b, w, y0, y1, rng, opts = {}) {
  const floorH = opts.floorH || 3;
  const mat = opts.mat || 'wallTile';
  b.boxMM(mat, opts.color ?? 0xffffff, 0, y0, -0.25, w, y1, 0);
  const lit = opts.litChance ?? 0.4;
  for (let fy = y0; fy + 2 < y1; fy += floorH) {
    b.boxMM('vc', 0x6a6a66, 0, fy - 0.06, 0, w, fy + 0.04, 0.1);
    const n = w > 4.6 ? 2 : 1;
    const ww = Math.min(1.8, (w - 0.8) / n - 0.4);
    for (let i = 0; i < n; i++) {
      const cx = (w / n) * (i + 0.5);
      const a = cx - ww / 2, c = cx + ww / 2, wy0 = fy + 0.85, wy1 = fy + 2.2;
      const on = rng() < lit;
      const col = on ? (rng() < 0.7 ? 0xffd9a0 : 0xbfd8ff) : 0x161a22;
      b.boxMM(on ? 'glow' : 'vc', on ? col : 0x161a22, a, wy0, -0.02, c, wy1, 0.005);
      if (on && rng() < 0.6) b.boxMM('vc', rng() < 0.5 ? 0x8a6a5a : 0x5a6a7a, a, wy0 + 0.3, 0.006, a + ww * (0.25 + rng() * 0.3), wy1, 0.012); // curtain
      b.boxMM('vc', 0x9aa0a3, a - 0.05, wy0 - 0.06, -0.02, c + 0.05, wy0, 0.08);
      if (opts.grille !== false && rng() < 0.75) ironGrille(b, a - 0.08, c + 0.08, wy0 - 0.1, wy1 + 0.1, 0, 0.3 + rng() * 0.15, rng() < 0.3 ? 0x8a5a3a : 0x5d6268);
      if (rng() < 0.6) acUnit(b, rng() < 0.5 ? a - 0.55 : c + 0.55, wy0 + 0.1 + rng() * 0.6, 0, 0, rng() < 0.3 ? 0xc8c0a8 : 0xdcdcd8);
      if (rng() < 0.2) { // laundry pole
        b.boxMM('vc', 0x999999, a, wy1 + 0.02, 0.4, c, wy1 + 0.05, 0.45);
        for (let k = 0; k < 3; k++) b.boxMM('vc', [0xe0e0e0, 0x3a6aa8, 0xc84a3a, 0x2a2a2a][Math.floor(rng() * 4)], a + 0.2 + k * 0.45, wy1 - 0.55, 0.41, a + 0.5 + k * 0.45, wy1 + 0.02, 0.44);
      }
    }
  }
  b.boxMM('vc', 0x5a5a58, -0.02, y1, -0.3, w + 0.02, y1 + 0.12, 0.08);
  if (opts.roofShed) { // 頂樓加蓋 metal shed
    b.boxMM('vc', 0x8a9298, 0.3, y1, -2.5, w - 0.3, y1 + 2.2, -0.5);
    b.boxMM('vc', 0x6a7a88, 0.1, y1 + 2.2, -2.7, w - 0.1, y1 + 2.35, -0.3);
  }
}
