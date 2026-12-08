// A Taipei 巷/弄 built from an address object: lane runs from the main street (z > 0) toward -z.
// Lane walls at x = ±HW. Odd door numbers on the left (x < 0), even on the right — like real Taipei lanes.
// Layout is seeded from address.id so the same address always looks the same.
import * as THREE from 'three';
import { makeBuilder, seeded } from './builder.js';
import * as W from './textures.js';
import { scooter, facade, acUnit, pottedPlant, ironGrille, person } from './props.js';

const HW = 1.8;            // half lane width
const LOT_MIN = 3.4, LOT_MAX = 4.4;

const txt = (v) => (v == null ? '' : Array.isArray(v) ? v.map((s) => (s && s.w) || '').join('') : typeof v === 'object' ? (v.w || '') : String(v));

/** normalise {street, lane, alley} into display strings: "龍泉街", "52巷", "3弄" */
export function addressParts(address = {}) {
  const full = txt(address.segs);
  const m = full.match(/([^市區\d]+?[路街](?:[一二三四五六七八九十]段)?)(?:(\d+)巷)?(?:(\d+)弄)?/);
  let street = txt(address.street) || (m && m[1]) || '龍泉街';
  street = street.replace(/^.*?[區]/, '');
  const fmt = (v, suffix, fromFull) => {
    let s = txt(v);
    if (!s && fromFull) s = fromFull;
    if (!s) return '';
    return s.includes(suffix) ? s : `${s}${suffix}`;
  };
  const lane = fmt(address.lane, '巷', m && m[2]);
  const alley = address.alley === null ? '' : fmt(address.alley, '弄', m && m[3]);
  return { street, lane, alley };
}

export function buildAlley(address = {}) {
  const id = address.id || 'alley';
  const rng = seeded(id);
  const { street, lane, alley } = addressParts(address);
  const addrLine = `${street}${lane}${alley}`;
  let doors = Array.isArray(address.doorsInAlley) && address.doorsInAlley.length ? [...address.doorsInAlley] : null;
  if (!doors) {
    const n = Number(address.number) || 7;
    doors = []; for (let k = -3; k <= 3; k++) if (n + k * 2 > 0) doors.push(n + k * 2);
  }
  doors = [...new Set(doors.map(Number).filter((n) => Number.isFinite(n) && n > 0))].sort((a, b) => a - b);
  const left = doors.filter((n) => n % 2 === 1), right = doors.filter((n) => n % 2 === 0);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x080b14);
  scene.fog = new THREE.Fog(0x080b14, 10, 34);
  const colliders = [];
  const b = makeBuilder(scene, colliders);
  const { boxMM, box, cyl, sign, solid } = b;
  const interactables = [];

  /* ---------- lots along each side ---------- */
  function planSide(nums) {
    const lots = [];
    let z = -0.0;
    // the first lot on each side is the corner building (no door into the lane, or a side wall)
    const corner = LOT_MIN + rng() * 1.0;
    lots.push({ z0: z, z1: z - corner, door: null });
    z -= corner;
    for (const n of nums) {
      const w = LOT_MIN + rng() * (LOT_MAX - LOT_MIN);
      lots.push({ z0: z, z1: z - w, door: n });
      z -= w;
    }
    return { lots, end: z };
  }
  const L = planSide(left), R = planSide(right);
  // pad the shorter side with door-less lots so both sides end together
  const endZ = Math.min(L.end, R.end) - 2.5;
  for (const side of [L, R]) {
    let z = side.end;
    while (z - endZ > 0.5) { const w = Math.min(LOT_MAX, z - endZ); side.lots.push({ z0: z, z1: z - w, door: null, blank: true }); z -= w; }
  }

  const DOOR_STYLES = ['red', 'gate', 'alu', 'red', 'gate'];
  function buildLot(lot, sideSign, idx) {
    // sideSign -1 = left wall (x = -HW, facing +x), +1 = right wall (x = +HW, facing -x)
    const w = lot.z0 - lot.z1;
    const wallX = sideSign * HW;
    const floors = 4 + Math.floor(rng() * 2);
    const top = 3.2 + floors * 3 - 0.2;
    // local frame: x along the wall from the entrance side, z out of the wall into the lane
    const ry = sideSign < 0 ? Math.PI / 2 : -Math.PI / 2;
    const gx = wallX, gz = sideSign < 0 ? lot.z0 : lot.z1;
    // local x → world z:  left: z = z0 - lx ; right: z = z1 + lx. local z → world x: left x = -HW + lz ; right x = HW - lz
    const lxToZ = (lx) => (sideSign < 0 ? lot.z0 - lx : lot.z1 + lx);
    const lzToX = (lz) => wallX - sideSign * lz;
    const ground = rng() < 0.5 ? 'grime' : 'wallTile';
    const gcol = ground === 'grime' ? [0xb0aca2, 0xa8b0a8, 0xc0b8a8][Math.floor(rng() * 3)] : [0xe0dcd2, 0xc8c0b0, 0xd8d0c8][Math.floor(rng() * 3)];
    solid(Math.min(wallX, wallX + sideSign * 0.3), Math.min(lot.z0, lot.z1), Math.max(wallX, wallX + sideSign * 0.3), Math.max(lot.z0, lot.z1));
    // door position measured in local x (keep the plate + door on the part farther from the entrance for left, nearer for right
    const dw = 1.2;
    const dc = sideSign < 0 ? w * (0.3 + rng() * 0.15) : w - w * (0.3 + rng() * 0.15);
    const style = DOOR_STYLES[Math.floor(rng() * DOOR_STYLES.length)];
    b.group(gx, gz, ry, () => {
      boxMM(ground, gcol, 0, 0, -0.25, w, 3.2, 0);
      boxMM('vc', 0x55534e, 0, 0, 0, w, 0.12, 0.06); // base strip
      facade(b, w, 3.2, top, rng, { mat: rng() < 0.6 ? 'wallTile' : 'grime', color: [0xe8e2d8, 0xd0c8b8, 0xc0c4c0, 0xd8c8c0][Math.floor(rng() * 4)], litChance: 0.35 });
      if (lot.door == null) {
        // blank / corner lot: rolled shutter garage or a barred window
        if (rng() < 0.5 && w > 3) {
          boxMM('shutter', 0xdddddd, 0.5, 0, -0.05, w - 0.5, 2.6, 0.02);
          boxMM('vc', 0x6a6a68, 0.4, 2.6, -0.05, w - 0.4, 2.9, 0.12);
        } else {
          boxMM('vc', 0x161a22, 0.8, 1.1, -0.02, w - 0.8, 2.3, 0.005);
          ironGrille(b, 0.7, w - 0.7, 1.0, 2.4, 0, 0.25, 0x5d6268);
        }
        return;
      }
      // door
      const d0 = dc - dw / 2, d1 = dc + dw / 2;
      boxMM('vc', 0x3a3a38, d0 - 0.08, 0, -0.02, d1 + 0.08, 2.45, 0.04);         // frame
      if (style === 'red') {
        boxMM('vc', 0xa02018, d0, 0.05, -0.01, d1, 2.35, 0.06);
        boxMM('vc', 0x7a1610, dc - 0.01, 0.05, 0.06, dc + 0.01, 2.35, 0.07);
        for (const yy of [0.35, 1.3]) { boxMM('vc', 0x8a1a12, d0 + 0.08, yy, 0.06, dc - 0.08, yy + 0.8, 0.075); boxMM('vc', 0x8a1a12, dc + 0.08, yy, 0.06, d1 - 0.08, yy + 0.8, 0.075); }
        cyl('vc', 0xc8a040, 0.05, 0.05, 0.03, dc - 0.15, 1.25, 0.08, 10, Math.PI / 2);
        cyl('vc', 0xc8a040, 0.05, 0.05, 0.03, dc + 0.15, 1.25, 0.08, 10, Math.PI / 2);
      } else if (style === 'gate') {
        const gc = rng() < 0.5 ? 0x2f4a3a : 0x4a4e54;
        boxMM('vc', gc, d0, 0.05, 0.0, d1, 1.1, 0.04);
        for (let x = d0 + 0.06; x < d1; x += 0.1) boxMM('vc', gc, x - 0.012, 1.1, 0.0, x + 0.012, 2.35, 0.03);
        boxMM('vc', gc, d0, 2.3, 0.0, d1, 2.38, 0.04);
        boxMM('vc', 0x0c0e12, d0, 1.1, -0.04, d1, 2.3, -0.03);                  // dark stairwell behind
        boxMM('vc', 0xb8bcc0, d1 - 0.18, 1.0, 0.04, d1 - 0.12, 1.15, 0.07);
      } else {
        boxMM('vc', 0x8a9096, d0, 0.05, -0.01, d1, 2.35, 0.04);
        boxMM('glow', 0x2a3a4a, d0 + 0.12, 1.0, 0.04, d1 - 0.12, 2.2, 0.045);
        boxMM('vc', 0x6a7076, d0 + 0.12, 0.2, 0.04, d1 - 0.12, 0.9, 0.05);
      }
      // intercom panel beside the door
      boxMM('vc', 0xb8b4a8, d1 + 0.15, 1.15, 0.0, d1 + 0.35, 1.6, 0.04);
      for (let k = 0; k < 5; k++) boxMM('vc', 0x3a3a3a, d1 + 0.2, 1.22 + k * 0.07, 0.04, d1 + 0.3, 1.26 + k * 0.07, 0.05);
      // step + light above door
      boxMM('vc', 0x8a8a86, d0 - 0.2, 0, 0, d1 + 0.2, 0.12, 0.35);
      boxMM('glow', 0xfff0c8, dc - 0.12, 2.55, 0.0, dc + 0.12, 2.65, 0.12);
      // mailboxes / meters on the other side
      const ox = d0 > w / 2 ? 0.4 : w - 0.9;
      boxMM('vc', 0x9a9a92, ox, 1.2, 0.0, ox + 0.5, 1.75, 0.18);
      boxMM('vc', 0xd8d4c8, ox + 0.05, 0.5, 0.0, ox + 0.45, 0.95, 0.12); // water meter box
      if (rng() < 0.6) acUnit(b, ox + 0.25, 2.9, 0, 0);
    });
    if (lot.door == null) return;
    const zDoor = lxToZ(dc);
    // door plate: right of the door as seen from the lane (local +x side)
    const plateLx = dc + dw / 2 + 0.55;
    const pz = lxToZ(plateLx), px = lzToX(0.012);
    sign(W.doorPlateTex(addrLine, lot.door), 0.42, 0.26, px, 2.05, pz, ry);
    // red diamond 春/福 on red doors
    if (style === 'red') {
      sign(W.doorCoupletTex(lot.door), 0.3, 0.3, lzToX(0.08), 1.85, lxToZ(dc - 0.32), ry, { transparent: true, lit: true });
      sign(W.doorCoupletTex(lot.door + 1), 0.3, 0.3, lzToX(0.08), 1.85, lxToZ(dc + 0.32), ry, { transparent: true, lit: true });
    }
    // notices stuck on some walls
    if (rng() < 0.4) sign(W.noticePaperTex(lot.door), 0.22, 0.31, lzToX(0.01), 1.4, lxToZ(dc > w / 2 ? 0.5 : w - 0.5), ry, { lit: true });
    interactables.push({ id: `door:${lot.door}`, label: `${lot.door}號`, x: lzToX(0.75), z: zDoor, r: 1.35 });
    lot.doorZ = zDoor; lot.doorX = lzToX(0);
  }
  L.lots.forEach((lot, i) => buildLot(lot, -1, i));
  R.lots.forEach((lot, i) => buildLot(lot, 1, i));

  /* ---------- lane surface ---------- */
  boxMM('concrete', 0xffffff, -HW, -0.05, endZ, HW, 0, 0.0);
  // gutters with grates along both walls
  for (const s of [-1, 1]) {
    boxMM('vc', 0x4a4a48, s * HW - s * 0.3, -0.04, endZ, s * HW, 0.005, 0);
    for (let z = -1; z > endZ; z -= 1.2) boxMM('vc', 0x2a2b2c, Math.min(s * HW, s * HW - s * 0.28), 0.006, z - 0.5, Math.max(s * HW, s * HW - s * 0.28), 0.01, z);
  }
  // patched asphalt strip down the middle
  boxMM('asphalt', 0xcccccc, -0.6, -0.04, endZ, 0.4, 0.003, -3);
  // dead-end wall
  b.group(-HW, endZ, 0, () => facade(b, HW * 2, 0, 15, rng, { mat: 'grime', color: 0xa8a49a, litChance: 0.3 }));
  boxMM('vc', 0x3a3a3a, -HW, 0, endZ, HW, 2.2, endZ + 0.2);
  for (let x = -HW + 0.1; x < HW; x += 0.12) boxMM('vc', 0x2a2c2e, x, 2.2, endZ + 0.08, x + 0.02, 2.8, endZ + 0.1);
  solid(-HW, endZ - 0.2, HW, endZ + 0.25);

  /* ---------- parked scooters + plants in gaps (never in front of doors) ---------- */
  const scooterCols = [0xc23b2a, 0x2a2a2a, 0xe8e8e8, 0x8fb7c9, 0x5a7a3a, 0xd8d0b0, 0x3a4a8a, 0xb8b8b8];
  const doorZs = (side) => side.lots.filter((l) => l.doorZ !== undefined).map((l) => l.doorZ);
  for (const [side, s] of [[L, -1], [R, 1]]) {
    const dz = doorZs(side);
    const free = (z, half) => dz.every((d) => Math.abs(d - z) > 0.8 + half);
    for (let z = -1.6; z > endZ + 2; z -= 0.75) {
      if (!free(z, 0.9)) continue;
      const r = rng();
      if (r < 0.45) {
        const x = s * (HW - 0.55);
        scooter(b, x, z, rng() < 0.5 ? 0 : Math.PI, scooterCols[Math.floor(rng() * scooterCols.length)], { lit: false, helmet: rng() < 0.3 ? 0xf2f2f2 : undefined, cover: rng() < 0.15 ? 0x3a5a8a : undefined });
        solid(x - 0.3, z - 0.85, x + 0.3, z + 0.85);
        z -= 0.9;
      } else if (r < 0.7) {
        const x = s * (HW - 0.4);
        if (rng() < 0.5) pottedPlant(b, x, z, 0.9 + rng() * 0.5, [0x8a4b2a, 0x2a5a8a, 0xd8d0c0][Math.floor(rng() * 3)]);
        else { // styrofoam box garden
          boxMM('vc', 0xf2f2ee, x - 0.25, 0, z - 0.35, x + 0.25, 0.35, z + 0.35);
          b.sphere('vc', 0x4a8a3a, 0.22, x, 0.45, z - 0.12, 1, 0.6, 1); b.sphere('vc', 0x3a7a2a, 0.2, x, 0.45, z + 0.15, 1, 0.7, 1);
        }
        solid(x - 0.3, z - 0.35, x + 0.3, z + 0.35);
      } else if (r < 0.78) { // gas cylinder / bucket
        cyl('vc', rng() < 0.5 ? 0x4a7ab8 : 0xd8a020, 0.16, 0.16, 0.6, s * (HW - 0.35), 0.3, z, 10);
      }
    }
  }

  /* ---------- overhead wires + lamps ---------- */
  for (let z = -2; z > endZ; z -= 2.5 + rng() * 2) {
    const y = 5.2 + rng() * 1.6;
    const dz = (rng() - 0.5) * 2;
    const len = Math.hypot(HW * 2, dz);
    box('vc', 0x101010, len, 0.025, 0.025, 0, y, z, 0, Math.atan2(-dz, HW * 2), 0.04 * (rng() - 0.5));
  }
  for (let k = 0; k < 3; k++) box('vc', 0x101010, 0.02, 0.02, -endZ, -HW + 0.25 + k * 0.08, 6.4 - k * 0.25, endZ / 2, 0.01, 0, 0);
  const lampZ = Math.max(endZ + 4, -6.5 - rng() * 3);
  function wallLamp(side, z, color) {
    const x0 = side * HW;
    box('vc', 0x3a3d42, 0.9, 0.06, 0.06, x0 - side * 0.45, 4.2, z);
    box('vc', 0x3a3d42, 0.3, 0.12, 0.25, x0 - side * 0.9, 4.15, z);
    box('glow', color, 0.26, 0.04, 0.2, x0 - side * 0.9, 4.08, z);
  }
  wallLamp(1, lampZ, 0xe8ffe0);
  const lamp2Z = Math.max(endZ + 2, lampZ - 11);
  wallLamp(-1, lamp2Z, 0xfff0cc);

  /* ---------- main street at the entrance (z 0..10) ---------- */
  boxMM('paving', 0xdddddd, -22, -0.1, 0, 22, 0, 2.4);
  boxMM('vc', 0x9a9a98, -22, -0.12, 2.4, 22, 0.02, 2.6);
  boxMM('asphalt', 0xffffff, -22, -0.25, 2.6, 22, -0.1, 10);
  for (let x = -20; x < 22; x += 4) boxMM('vc', 0xd8d4c4, x, -0.099, 6.2, x + 2, -0.095, 6.35);
  boxMM('vc', 0xd8d4c4, -22, -0.099, 2.8, 22, -0.095, 2.9);
  // corner + main-street buildings
  const shops = [['小吃店', '#7a2a1a', '#f6e8c8'], ['洗衣店', '#2a5a8a', '#ffffff'], ['麵店', '#e8d8b0', '#7a1a12'], ['早餐店', '#f2a020', '#3a1a08']];
  for (const [xa, xb, s] of [[-22, -HW, -1], [HW, 22, 1]]) {
    let x = xa;
    let k = 0;
    while (x < xb - 0.5) {
      const w = Math.min(xb - x, 4 + rng() * 2);
      b.group(x, 0, 0, () => {
        boxMM('grime', 0xb0aca2, 0, 0, -0.3, w, 3.2, 0);
        facade(b, w, 3.2, 3.2 + (4 + Math.floor(rng() * 2)) * 3, rng, { mat: 'wallTile', color: [0xe0dcd2, 0xc8c0b0, 0xbab2a6][k % 3], litChance: 0.35 });
        if (rng() < 0.6) boxMM('shutter', 0xcccccc, 0.4, 0, -0.05, w - 0.4, 2.7, 0.02);
        else { boxMM('glow', 0xfff0d8, 0.4, 0.2, -0.05, w - 0.4, 2.7, -0.04); }
        boxMM('vc', 0x2a2c30, 0, 2.8, -0.1, w, 3.6, 0.35);
      });
      if (rng() < 0.6 && w > 3) {
        const [t, bg, fg] = shops[(k + Math.floor(rng() * 4)) % shops.length];
        sign(W.shopSignTex(t, null, bg, fg), w - 0.6, 0.62, x + w / 2, 3.2, 0.36, 0, { tint: 0xb0b0b0 });
      }
      x += w; k++;
    }
    solid(xa, -0.3, xb, 0.0);
  }
  // far side of the main street
  boxMM('paving', 0xaaaaaa, -22, -0.2, 10, 22, 0, 12);
  const far = new THREE.MeshBasicMaterial({ map: W.skylineTex(), fog: true, color: 0x8a8a8a });
  const fm = new THREE.Mesh(new THREE.PlaneGeometry(48, 12), far); fm.position.set(0, 5, 12.5); fm.rotation.y = Math.PI; scene.add(fm);
  solid(-22, 9.6, 22, 10); solid(-22.5, 0, -22, 10); solid(22, 0, 22.5, 10);
  // street lamp at the corner
  cyl('vc', 0x3a3d42, 0.08, 0.11, 6.5, -3.2, 3.25, 2.3, 8);
  box('vc', 0x3a3d42, 0.08, 0.08, 1.4, -3.2, 6.45, 3.0);
  box('glow', 0xfff0cc, 0.45, 0.08, 0.25, -3.2, 6.38, 3.6);
  solid(-3.32, 2.18, -3.08, 2.42);

  /* ---------- lane sign at the entrance (pole on the left corner) ---------- */
  const poleX = -HW - 0.35, poleZ = 0.45;
  cyl('vc', 0x5a5e62, 0.04, 0.04, 3.4, poleX, 1.7, poleZ, 8);
  solid(poleX - 0.08, poleZ - 0.08, poleX + 0.08, poleZ + 0.08);
  sign(W.laneSignTex(street, lane), 1.15, 0.43, poleX + 0.5, 3.05, poleZ + 0.05, 0);
  sign(W.laneSignTex(street, lane), 1.15, 0.43, poleX + 0.5, 3.05, poleZ - 0.05, Math.PI);
  box('vc', 0x0f4c8a, 1.17, 0.45, 0.08, poleX + 0.5, 3.05, poleZ);
  if (alley) {
    sign(W.alleySubSignTex(alley), 0.6, 0.3, poleX + 0.32, 2.6, poleZ + 0.05, 0);
    sign(W.alleySubSignTex(alley), 0.6, 0.3, poleX + 0.32, 2.6, poleZ - 0.05, Math.PI);
    box('vc', 0x0f4c8a, 0.62, 0.32, 0.08, poleX + 0.32, 2.6, poleZ);
  }
  // also a wall plate just inside the lane, facing in-coming walkers
  sign(W.laneSignTex(street, lane + alley), 0.8, 0.3, -HW + 0.02, 2.75, -0.9, Math.PI / 2);

  // a neighbour walking a dog-less evening stroll + a resident at the far end
  person(b, HW - 0.7, endZ + 3.0, Math.PI * 0.9, 0x6a5a7a, 0x2a2a30, 0x8a8a8a, { scale: 0.92 });

  b.finish();

  /* ---------- lights ---------- */
  scene.add(new THREE.HemisphereLight(0x6f7ea8, 0x2a2622, 0.95));
  b.light(0xe0ffe0, 14, HW - 0.9, 3.9, lampZ);
  b.light(0xffd9a0, 10, -HW + 0.9, 3.9, lamp2Z);
  b.light(0xffd9a0, 30, -3.2, 6.0, 3.6);

  const laneTitle = `${street}${lane}${alley}`;
  return {
    scene, colliders, interactables,
    title: laneTitle,
    spawn: { x: 0.4, z: 3.8, yaw: 0.06, pitch: 0.06 },
    vehicleSpot: { x: 2.7, z: 1.3, ry: -0.35 },
    meta: { street, lane, alley, doors, endZ },
  };
}
