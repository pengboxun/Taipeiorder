// Taipei Order — 2D map cutscene: shortest path on the street graph, rider animates along it.

import { D, nodeFor } from './data.js';
import { h, svg, render, S, P, newView, segsText } from './gloss.js';
import { clockText } from './state.js';

// ---------- graph ----------
function adjacency() {
  const adj = new Map();
  const nodes = new Map(D.map.nodes.map(n => [n.id, n]));
  for (const e of D.map.edges) {
    const a = nodes.get(e.a), b = nodes.get(e.b);
    if (!a || !b) continue;
    const w = Math.hypot(a.x - b.x, a.y - b.y);
    if (!adj.has(a.id)) adj.set(a.id, []);
    if (!adj.has(b.id)) adj.set(b.id, []);
    adj.get(a.id).push({ to: b.id, w, e });
    adj.get(b.id).push({ to: a.id, w, e });
  }
  return { adj, nodes };
}

/** Shortest route between two locations. Returns { ids, points, length, edges } */
export function route(fromLoc, toLoc) {
  const A = nodeFor(fromLoc), B = nodeFor(toLoc);
  if (!A || !B) return { ids: [], points: [], length: 400, edges: [] };
  if (A.id === B.id) return { ids: [A.id], points: [{ x: A.x, y: A.y }], length: 0, edges: [] };
  const { adj, nodes } = adjacency();
  const dist = new Map([[A.id, 0]]);
  const prev = new Map();
  const done = new Set();
  // small graph → simple O(n²) Dijkstra
  while (true) {
    let u = null, best = Infinity;
    for (const [id, d] of dist) if (!done.has(id) && d < best) { best = d; u = id; }
    if (u == null || u === B.id) break;
    done.add(u);
    for (const { to, w, e } of adj.get(u) || []) {
      const nd = best + w;
      if (nd < (dist.get(to) ?? Infinity)) { dist.set(to, nd); prev.set(to, { from: u, e }); }
    }
  }
  if (!dist.has(B.id)) {
    // disconnected graph: straight line
    return { ids: [A.id, B.id], points: [{ x: A.x, y: A.y }, { x: B.x, y: B.y }], length: Math.hypot(A.x - B.x, A.y - B.y), edges: [] };
  }
  const ids = [B.id];
  const edges = [];
  let cur = B.id;
  while (prev.has(cur)) { const p = prev.get(cur); edges.unshift(p.e); cur = p.from; ids.unshift(cur); }
  return { ids, points: ids.map(id => ({ x: nodes.get(id).x, y: nodes.get(id).y })), length: dist.get(B.id), edges };
}

/** In-game minutes for a route length at a vehicle speed multiplier (bike = 1). */
export const travelMinutes = (length, speed = 1) => Math.max(2, Math.round((length / 1000) * 14 / Math.max(0.5, speed)) + 1);

// ---------- drawing ----------
function bounds() {
  const xs = D.map.nodes.map(n => n.x), ys = D.map.nodes.map(n => n.y);
  if (!xs.length) return { x: 0, y: 0, w: 1000, h: 1000 };
  const pad = 70;
  const x0 = Math.min(...xs) - pad, x1 = Math.max(...xs) + pad, y0 = Math.min(...ys) - pad, y1 = Math.max(...ys) + pad;
  const s = Math.max(x1 - x0, y1 - y0);
  return { x: (x0 + x1) / 2 - s / 2, y: (y0 + y1) / 2 - s / 2, w: s, h: s };
}

/**
 * Build a map view element (used by the cutscene and the phone 地圖 app).
 * opts: { route, from, to, ctx, toLabel:[Seg], fromLabel:[Seg], small }
 */
export function mapView(opts = {}) {
  const b = bounds();
  const wrap = h('div', { class: 'tg-map' + (opts.small ? ' is-small' : '') });
  const stage = h('div', { class: 'tg-map-stage' });
  const s = svg('svg', { viewBox: `${b.x} ${b.y} ${b.w} ${b.h}`, class: 'tg-map-svg', 'aria-hidden': 'true', preserveAspectRatio: 'xMidYMid meet' });
  const nodes = new Map(D.map.nodes.map(n => [n.id, n]));
  // city blocks hint
  s.appendChild(svg('rect', { x: b.x, y: b.y, width: b.w, height: b.h, fill: 'url(#tg-grid)' }));
  const defs = svg('defs', {},
    svg('pattern', { id: 'tg-grid', width: 40, height: 40, patternUnits: 'userSpaceOnUse' },
      svg('path', { d: 'M40 0H0V40', fill: 'none', stroke: 'rgba(255,255,255,.035)', 'stroke-width': 2 })),
    svg('filter', { id: 'tg-glow', x: '-50%', y: '-50%', width: '200%', height: '200%' },
      svg('feGaussianBlur', { stdDeviation: 6, result: 'b' }),
      svg('feMerge', {}, svg('feMergeNode', { in: 'b' }), svg('feMergeNode', { in: 'SourceGraphic' }))));
  s.insertBefore(defs, s.firstChild);
  const casing = svg('g', { stroke: '#0a0e17', 'stroke-width': 30, 'stroke-linecap': 'round' });
  const road = svg('g', { stroke: '#39435a', 'stroke-width': 20, 'stroke-linecap': 'round' });
  const mid = svg('g', { stroke: 'rgba(255,214,140,.18)', 'stroke-width': 2, 'stroke-dasharray': '10 12' });
  for (const e of D.map.edges) {
    const a = nodes.get(e.a), c = nodes.get(e.b);
    if (!a || !c) continue;
    const ln = { x1: a.x, y1: a.y, x2: c.x, y2: c.y };
    casing.appendChild(svg('line', ln)); road.appendChild(svg('line', ln)); mid.appendChild(svg('line', ln));
  }
  s.append(casing, road, mid);
  if (opts.route && opts.route.points.length > 1) {
    const d = opts.route.points.map((p, i) => `${i ? 'L' : 'M'}${p.x} ${p.y}`).join(' ');
    s.appendChild(svg('path', { d, fill: 'none', stroke: 'rgba(255,90,40,.35)', 'stroke-width': 26, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', filter: 'url(#tg-glow)' }));
    const p = svg('path', { d, fill: 'none', stroke: '#ff6a2b', 'stroke-width': 9, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', class: 'tg-route', 'stroke-dasharray': '1 0' });
    s.appendChild(p);
  }
  // places
  const poi = (loc, kind) => { const n = nodeFor(loc); if (n) s.appendChild(svg('circle', { cx: n.x, cy: n.y, r: 11, class: `tg-poi tg-poi-${kind}` })); };
  poi('apartment', 'home');
  poi('learning-center', 'school');
  for (const r of D.restaurants) poi(`shop:${r.id}`, 'food');
  stage.appendChild(s);

  // street labels (HTML, glossed) — one per street, on its longest edge
  const ctx = opts.ctx || newView('map');
  const byStreet = new Map();
  for (const e of D.map.edges) {
    const name = segsText(e.street);
    if (!name) continue;
    const a = nodes.get(e.a), c = nodes.get(e.b);
    if (!a || !c) continue;
    const len = Math.hypot(a.x - c.x, a.y - c.y);
    const cur = byStreet.get(name);
    if (!cur || len > cur.len) byStreet.set(name, { e, a, c, len });
  }
  const pct = (v, o, w) => `${((v - o) / w) * 100}%`;
  if (D.map.labels && D.map.labels.length) {
    byStreet.clear();
    for (const l of D.map.labels) {
      stage.appendChild(h('div', { class: 'tg-street' + (l.vertical ? ' is-v' : ''), style: { left: pct(l.x, b.x, b.w), top: pct(l.y, b.y, b.h), transform: 'translate(-50%,-50%)' } },
        render(l.street, { ctx, ruby: false })));
    }
  }
  for (const { e, a, c } of byStreet.values()) {
    const vertical = Math.abs(a.y - c.y) > Math.abs(a.x - c.x);
    const mx = (a.x + c.x) / 2, my = (a.y + c.y) / 2;
    const ang = Math.atan2(c.y - a.y, c.x - a.x) * 180 / Math.PI;
    const tilt = vertical ? 0 : (((ang + 90) % 180 + 180) % 180) - 90;
    const lab = h('div', { class: 'tg-street' + (vertical ? ' is-v' : ''), style: { left: pct(mx, b.x, b.w), top: pct(my, b.y, b.h), transform: `translate(-50%,-50%) rotate(${Math.abs(tilt) > 3 ? tilt : 0}deg)` } },
      render(e.street, { ctx, ruby: false }));
    stage.appendChild(lab);
  }
  // pins
  const pin = (n, cls, segs) => {
    if (!n) return null;
    const el = h('div', { class: `tg-pin ${cls}`, style: { left: pct(n.x, b.x, b.w), top: pct(n.y, b.y, b.h) } },
      h('div', { class: 'tg-pin-dot' }),
      segs && segs.length ? h('div', { class: 'tg-pin-label' }, render(segs, { ctx, ruby: false })) : null);
    stage.appendChild(el);
    return el;
  };
  if (opts.from) pin(nodeFor(opts.from), 'is-from', opts.fromLabel || [S('你在這裡')]);
  if (opts.to) pin(nodeFor(opts.to), 'is-to', opts.toLabel || [S('目的地')]);
  wrap.appendChild(stage);
  wrap._stage = stage;
  wrap._bounds = b;
  return wrap;
}

function riderIcon(kind) {
  const s = svg('svg', { viewBox: '0 0 48 48', width: 44, height: 44, 'aria-hidden': 'true' });
  s.appendChild(svg('circle', { cx: 24, cy: 24, r: 22, fill: '#ff5a1f', stroke: '#fff', 'stroke-width': 3 }));
  const g = svg('g', { fill: 'none', stroke: '#fff', 'stroke-width': 2.6, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' });
  if (kind === 'bike') {
    g.append(svg('circle', { cx: 15, cy: 30, r: 6 }), svg('circle', { cx: 33, cy: 30, r: 6 }), svg('path', { d: 'M15 30l6-10h9l3 10M21 20l-2-4h-3M28 20l2-5h3' }));
  } else {
    g.append(svg('circle', { cx: 14, cy: 32, r: 5 }), svg('circle', { cx: 34, cy: 32, r: 5 }), svg('path', { d: 'M14 32h12l4-12h4M19 26h9M30 20l-2-5h-4' }));
  }
  s.appendChild(g);
  // delivery box
  s.appendChild(svg('rect', { x: 9, y: 13, width: 11, height: 10, rx: 2, fill: '#fff' }));
  return s;
}

/**
 * Play the ride. Resolves {minutes} when finished or skipped.
 * opts: { from, to, speed, vehicleKind, title:[Seg], toLabel:[Seg], startClock, layer }
 */
export function play(opts) {
  return new Promise(resolve => {
    const r = route(opts.from, opts.to);
    const minutes = travelMinutes(r.length, opts.speed);
    const dur = Math.max(900, opts.seconds ? opts.seconds * 1000 : 4000 / Math.max(0.5, opts.speed || 1));
    const ctx = newView('cutscene');
    let dirWord = '', dirEn = '';
    if (r.points && r.points.length > 1) {
      const a0 = r.points[0], a1 = r.points[r.points.length - 1];
      const dx = a1.x - a0.x, dy = a1.y - a0.y;
      if (Math.hypot(dx, dy) > 30) {
        const east = Math.abs(dx) > Math.abs(dy);
        dirWord = '往' + (east ? (dx > 0 ? '東' : '西') : (dy > 0 ? '南' : '北'));
        dirEn = 'heading ' + (east ? (dx > 0 ? 'east' : 'west') : (dy > 0 ? 'south' : 'north'));
      }
    }
    const map = mapView({ route: r, from: opts.from, to: opts.to, ctx, toLabel: opts.toLabel, fromLabel: opts.fromLabel });
    const rider = h('div', { class: 'tg-rider' }, riderIcon(opts.vehicleKind || 'bike'));
    map._stage.appendChild(rider);
    const clockEl = h('span', { class: 'tg-cs-clock' }, clockText(opts.startClock));
    const skip = h('button', { type: 'button', class: 'tg-btn tg-cs-skip', hidden: true }, render([S('跳過')], { ctx, focusable: false }), ' Skip ▸');
    const bar = h('div', { class: 'tg-cs-bar' }, h('div', { class: 'tg-cs-fill' }));
    const el = h('div', { class: 'tg-screen tg-cutscene', role: 'dialog', 'aria-label': 'Riding' },
      h('div', { class: 'tg-cs-top' },
        h('div', { class: 'tg-cs-title' }, render([S('出發'), P(' → ')], { ctx }), render(opts.title || [], { ctx }),
          dirWord ? h('span', { class: 'tg-cs-dir' }, ' · ', render([S(dirWord)], { ctx }), h('span', { class: 'tg-en' }, ' ' + dirEn)) : null),
        h('div', { class: 'tg-cs-meta' }, clockEl, h('span', { class: 'tg-cs-min' }, `+${minutes} min`))),
      map, bar, skip);
    (opts.layer || document.body).appendChild(el);
    requestAnimationFrame(() => el.classList.add('is-in'));

    const b = map._bounds;
    const pts = r.points.length ? r.points : [{ x: b.x + b.w / 2, y: b.y + b.h / 2 }];
    const segLens = [];
    let total = 0;
    for (let i = 1; i < pts.length; i++) { const l = Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y); segLens.push(l); total += l; }
    const at = (d) => {
      if (pts.length < 2 || total === 0) return pts[0];
      let acc = 0;
      for (let i = 0; i < segLens.length; i++) {
        if (acc + segLens[i] >= d) { const t = (d - acc) / segLens[i]; return { x: pts[i].x + (pts[i + 1].x - pts[i].x) * t, y: pts[i].y + (pts[i + 1].y - pts[i].y) * t }; }
        acc += segLens[i];
      }
      return pts[pts.length - 1];
    };
    const place = (p) => { rider.style.left = `${((p.x - b.x) / b.w) * 100}%`; rider.style.top = `${((p.y - b.y) / b.h) * 100}%`; };
    place(pts[0]);
    const fill = bar.firstChild;
    const t0 = performance.now();
    let raf = 0, finished = false;
    const ease = t => t < .5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
    const finish = (skipped) => {
      if (finished) return;
      finished = true;
      cancelAnimationFrame(raf);
      clearTimeout(skipTimer);
      place(pts[pts.length - 1]);
      el.classList.remove('is-in');
      setTimeout(() => { el.remove(); resolve({ minutes, skipped, length: r.length }); }, skipped ? 120 : 260);
    };
    const step = (now) => {
      const t = Math.min(1, (now - t0) / dur);
      place(at(ease(t) * total));
      fill.style.width = `${t * 100}%`;
      clockEl.textContent = clockText((opts.startClock || 0) + minutes * t);
      if (t < 1) raf = requestAnimationFrame(step); else setTimeout(() => finish(false), 250);
    };
    raf = requestAnimationFrame(step);
    const skipTimer = setTimeout(() => { skip.hidden = false; }, 1000);
    skip.addEventListener('click', () => finish(true));
    el.addEventListener('keydown', e => { if ((e.key === 'Escape' || e.key === ' ' || e.key === 'Enter') && !skip.hidden) { e.preventDefault(); finish(true); } });
    el.tabIndex = -1;
    el.focus({ preventScroll: true });
  });
}
