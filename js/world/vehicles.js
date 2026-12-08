// Cosmetic owned vehicles parked at the current location (World.setVehicle).
import * as THREE from 'three';
import { makeBuilder } from './builder.js';
import { scooter, bicycle } from './props.js';

export function buildVehicles() {
  const out = {};
  const mk = (name, fn) => {
    const g = new THREE.Group(); g.name = 'vehicle-' + name;
    const b = makeBuilder(g); fn(b); b.finish();
    out[name] = g;
  };
  mk('bike', (b) => bicycle(b, 0, 0, 0, 0x2f6e9c));
  mk('scooter', (b) => scooter(b, 0, 0, 0, 0x7a8a96, { topBox: 0xe2452a, helmet: 0xf2f2f2 }));
  mk('escooter', (b) => {
    scooter(b, 0, 0, 0, 0xf4f6f6, { topBox: 0xe2452a, helmet: 0x2a2a2a });
    b.box('glow', 0x37d0c8, 0.39, 0.03, 0.6, 0, 0.55, -0.4); // teal accent strip
  });
  return out;
}

/** id (+ optional descriptive text from shop.json) → 'bike' | 'scooter' | 'escooter' */
export function vehicleKind(id, info = '') {
  const s = `${id} ${info}`.toLowerCase();
  if (/腳踏|bike|bicycle|單車/.test(s)) return 'bike';
  if (/電動|electric|e-?scooter|ev/.test(s)) return 'escooter';
  return 'scooter';
}
