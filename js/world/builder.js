// Taipei Order — geometry builder shared by every location (and by the Milkshack slice).
// Boxes/cylinders are pushed into per-material buckets and merged into one mesh per material on finish(),
// so a whole location is a handful of draw calls. Coordinates: +x right, +z toward the viewer, y up.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import * as T from '../scene-textures.js';
import * as W from './textures.js';

const V3 = THREE.Vector3;

/* ---------------- shared materials (created once, lazily) ---------------- */
const MAT_DEFS = {
  vc: () => null,
  glow: () => new THREE.MeshBasicMaterial({ vertexColors: true, fog: true }),
  paving: () => [T.pavingTex(), 1 / 1.4],
  asphalt: () => [T.asphaltTex(), 1 / 3],
  plaster: () => [T.plasterTex(), 1 / 1.5],
  wood: () => [T.woodTex(), 1 / 1.6],
  checker: () => [T.checkerTex(), 1 / 1.3],
  stone: () => [T.stoneFloorTex(), 1 / 1.2],
  shutter: () => [T.shutterTex(), 1 / 0.8],
  peel: () => [W.peelingWallTex(), 1 / 1.8],
  tile: () => [W.oldTileTex(), 1 / 0.9],
  terrazzo: () => [W.terrazzoTex(), 1 / 1.2],
  wallTile: () => [W.wallTileTex(), 1 / 0.6],
  concrete: () => [W.concreteTex(), 1 / 2],
  grime: () => [W.grimeWallTex(), 1 / 2.4],
  lino: () => [W.linoTex(), 1 / 1.0],
};
const matCache = new Map();
export function getMat(key) {
  if (matCache.has(key)) return matCache.get(key);
  const def = MAT_DEFS[key];
  if (!def) throw new Error('unknown material ' + key);
  let r = def(), mat, uv = 0;
  if (r && r.isMaterial) mat = r;
  else if (Array.isArray(r)) { mat = new THREE.MeshLambertMaterial({ vertexColors: true, map: r[0] }); uv = r[1]; }
  else mat = new THREE.MeshLambertMaterial({ vertexColors: true });
  const out = { mat, uv };
  matCache.set(key, out);
  return out;
}
export const glassMat = () => (glassMat._m ||= new THREE.MeshBasicMaterial({
  color: 0x9fd8e0, transparent: true, opacity: 0.14, depthWrite: false, side: THREE.DoubleSide, fog: true,
}));

/**
 * makeBuilder(root): geometry helpers that write into `root` (a THREE.Object3D).
 * colliders: array of AABBs {minX,maxX,minZ,maxZ}; extra meshes (signs, glass) go straight into root.
 */
export function makeBuilder(root, colliders = []) {
  const buckets = new Map();
  let cur = new THREE.Matrix4();
  const tmpN = new V3(), tmpP = new V3();
  const lights = [];

  function add(key, geo, color = 0xffffff, local = null) {
    const m = local ? cur.clone().multiply(local) : cur.clone();
    geo.applyMatrix4(m);
    const n = geo.attributes.position.count;
    const col = new Float32Array(n * 3);
    const c = new THREE.Color(color);
    for (let i = 0; i < n; i++) { col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b; }
    geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
    const s = getMat(key).uv;
    if (s && geo.attributes.uv) { // world-space UVs so tiling is consistent across merged boxes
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

  function boxMM(key, color, x0, y0, z0, x1, y1, z1, isSolid = false) {
    add(key, new THREE.BoxGeometry(Math.abs(x1 - x0), Math.abs(y1 - y0), Math.abs(z1 - z0)), color, M((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2));
    if (isSolid) solid(x0, z0, x1, z1);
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
  /** local transform for geometry only (signs/colliders/lights stay in absolute coords) */
  function group(x, z, ry, fn, y = 0) {
    const prev = cur; cur = cur.clone().multiply(M(x, y, z, 0, ry, 0)); fn(); cur = prev;
  }
  function solid(x0, z0, x1, z1) {
    const c = { minX: Math.min(x0, x1), maxX: Math.max(x0, x1), minZ: Math.min(z0, z1), maxZ: Math.max(z0, z1) };
    colliders.push(c);
    return c;
  }
  /** individually textured plane (signs). Unlit so they read as illuminated unless opts.lit. */
  function sign(tex, w, h, x, y, z, ry = 0, opts = {}) {
    const P = opts.lit ? THREE.MeshLambertMaterial : THREE.MeshBasicMaterial;
    const mat = new P({
      map: tex, transparent: !!opts.transparent, side: opts.double ? THREE.DoubleSide : THREE.FrontSide,
      color: opts.tint ?? 0xffffff, depthWrite: !opts.transparent, blending: opts.additive ? THREE.AdditiveBlending : THREE.NormalBlending,
      opacity: opts.opacity ?? 1, fog: true,
    });
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat);
    mesh.position.set(x, y, z);
    mesh.rotation.set(opts.rx || 0, ry, 0, 'YXZ');
    if (opts.order) mesh.renderOrder = opts.order;
    (opts.parent || root).add(mesh);
    return mesh;
  }
  function glass(w, h, x, y, z, ry = 0) {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), glassMat());
    m.position.set(x, y, z); m.rotation.y = ry; root.add(m); return m;
  }
  function light(color, intensity, x, y, z, distance = 0) {
    const l = new THREE.PointLight(color, intensity, distance, 2);
    l.position.set(x, y, z); root.add(l); lights.push(l); return l;
  }
  function finish(target = root) {
    let n = 0;
    for (const [key, geos] of buckets) {
      if (!geos.length) continue;
      const merged = mergeGeometries(geos, false);
      const mesh = new THREE.Mesh(merged, getMat(key).mat);
      mesh.matrixAutoUpdate = false;
      target.add(mesh);
      geos.forEach((g) => g.dispose());
      n++;
    }
    buckets.clear();
    return n;
  }
  return { add, M, boxMM, box, cyl, sphere, group, solid, sign, glass, light, finish, colliders, root, lights };
}

/* ---------------- seeded RNG (stable layouts per id) ---------------- */
export function seeded(str) {
  let h = 2166136261 >>> 0;
  for (const ch of String(str)) { h ^= ch.codePointAt(0); h = Math.imul(h, 16777619) >>> 0; }
  let s = h || 1;
  const r = () => {
    s |= 0; s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  r.pick = (arr) => arr[Math.floor(r() * arr.length)];
  r.range = (a, b) => a + r() * (b - a);
  return r;
}

/** dispose GPU resources of a subtree (used when an alley is torn down) */
export function disposeTree(obj) {
  obj.traverse((o) => {
    if (o.geometry) o.geometry.dispose();
    if (o.material) {
      const ms = Array.isArray(o.material) ? o.material : [o.material];
      for (const m of ms) {
        if ([...matCache.values()].some((v) => v.mat === m) || m === glassMat._m) continue;
        if (m.map && !m.map.userData?.shared) m.map.dispose();
        m.dispose();
      }
    }
  });
}
