// Milkshack 鮮奶小屋 — Canvas2D textures (all signage is original artwork drawn at runtime).
import * as THREE from 'three';

export const SANS = '"Noto Sans TC","Noto Sans CJK TC","PingFang TC","Microsoft JhengHei","Heiti TC",sans-serif';
export const SERIF = '"Noto Serif TC","Noto Serif CJK TC","Songti TC","PMingLiU","MingLiU",serif';
export const LATIN = '"Arial Rounded MT Bold","Helvetica Neue",Arial,' + SANS;

// deterministic random so the scene looks the same on every load
let seed = 1234567;
export function rand() {
  seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

function mk(w, h) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  return [c, c.getContext('2d')];
}
function toTex(c, repeat = false) {
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
  return t;
}
function noise(ctx, w, h, amt, n = 4000, size = 2) {
  for (let i = 0; i < n; i++) {
    const v = rand() < 0.5 ? 0 : 255;
    ctx.fillStyle = `rgba(${v},${v},${v},${rand() * amt})`;
    ctx.fillRect(rand() * w, rand() * h, size, size);
  }
}
function rr(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}
function fitText(ctx, text, maxW, size, font, weight = '700') {
  let s = size;
  ctx.font = `${weight} ${s}px ${font}`;
  while (ctx.measureText(text).width > maxW && s > 6) { s -= 2; ctx.font = `${weight} ${s}px ${font}`; }
  return s;
}

/* ---------- logo: original neon milk bottle with cow spots ---------- */
function bottlePath(ctx, cx, cy, s) {
  // unit bottle ~1 wide, ~1.9 tall, centred
  const p = (x, y) => [cx + x * s, cy + y * s];
  ctx.beginPath();
  ctx.moveTo(...p(-0.17, -0.72));
  ctx.lineTo(...p(-0.17, -0.52));
  ctx.bezierCurveTo(...p(-0.17, -0.36), ...p(-0.44, -0.34), ...p(-0.44, -0.12));
  ctx.lineTo(...p(-0.44, 0.78));
  ctx.quadraticCurveTo(...p(-0.44, 0.92), ...p(-0.3, 0.92));
  ctx.lineTo(...p(0.3, 0.92));
  ctx.quadraticCurveTo(...p(0.44, 0.92), ...p(0.44, 0.78));
  ctx.lineTo(...p(0.44, -0.12));
  ctx.bezierCurveTo(...p(0.44, -0.34), ...p(0.17, -0.36), ...p(0.17, -0.52));
  ctx.lineTo(...p(0.17, -0.72));
}
function capPath(ctx, cx, cy, s) {
  rr(ctx, cx - 0.22 * s, cy - 0.92 * s, 0.44 * s, 0.17 * s, 0.05 * s);
}
function spotPaths(ctx, cx, cy, s) {
  const blob = (x, y, rx, ry, rot) => {
    ctx.beginPath();
    ctx.ellipse(cx + x * s, cy + y * s, rx * s, ry * s, rot, 0, Math.PI * 2);
  };
  return [
    () => blob(-0.16, 0.12, 0.14, 0.1, 0.5),
    () => blob(0.2, 0.42, 0.12, 0.15, -0.3),
    () => blob(-0.12, 0.62, 0.09, 0.07, 0.2),
  ];
}
/** neon tube style (cyan-white with glow) */
export function drawNeonBottle(ctx, cx, cy, s, glow = '#5ff4ff') {
  ctx.save();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  const passes = [
    { w: 0.11 * s, c: 'rgba(90,240,255,0.25)', b: 0.5 * s },
    { w: 0.07 * s, c: glow, b: 0.25 * s },
    { w: 0.035 * s, c: '#f2ffff', b: 0.08 * s },
  ];
  for (const ps of passes) {
    ctx.shadowColor = glow; ctx.shadowBlur = ps.b;
    ctx.strokeStyle = ps.c; ctx.lineWidth = ps.w;
    bottlePath(ctx, cx, cy, s); ctx.stroke();
    capPath(ctx, cx, cy, s); ctx.stroke();
    for (const sp of spotPaths(ctx, cx, cy, s)) { sp(); ctx.stroke(); }
    // little smile line on the label
    ctx.beginPath(); ctx.arc(cx + 0.02 * s, cy - 0.08 * s, 0.1 * s, 0.2, Math.PI - 0.2); ctx.stroke();
  }
  ctx.restore();
}
/** flat style (filled, for decals / posters) */
export function drawFlatBottle(ctx, cx, cy, s, fill = '#fff', spot = '#2a8f2a') {
  ctx.save();
  ctx.fillStyle = fill;
  bottlePath(ctx, cx, cy, s); ctx.fill();
  capPath(ctx, cx, cy, s); ctx.fill();
  ctx.fillStyle = spot;
  for (const sp of spotPaths(ctx, cx, cy, s)) { sp(); ctx.fill(); }
  ctx.restore();
}

/* ---------- materials-ish tiling textures ---------- */
export function pavingTex() {
  const [c, x] = mk(512, 512);
  x.fillStyle = '#2f3236'; x.fillRect(0, 0, 512, 512);
  const n = 4, t = 512 / n;
  for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) {
    const g = 92 + Math.floor(rand() * 30);
    x.fillStyle = `rgb(${g},${g + 2},${g + 5})`;
    x.fillRect(i * t + 3, j * t + 3, t - 6, t - 6);
    // half-tiles for the mixed pattern seen on Taipei sidewalks
    if (rand() < 0.35) { x.fillStyle = '#2f3236'; x.fillRect(i * t + t / 2 - 2, j * t, 4, t); }
  }
  noise(x, 512, 512, 0.18, 9000, 2);
  for (let k = 0; k < 14; k++) { // stains
    x.fillStyle = `rgba(30,30,30,${0.05 + rand() * 0.08})`;
    x.beginPath(); x.arc(rand() * 512, rand() * 512, 8 + rand() * 30, 0, 7); x.fill();
  }
  return toTex(c, true);
}
export function asphaltTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#2a2b2e'; x.fillRect(0, 0, 256, 256);
  noise(x, 256, 256, 0.25, 6000, 2);
  return toTex(c, true);
}
export function plasterTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#c4c6c6'; x.fillRect(0, 0, 256, 256);
  noise(x, 256, 256, 0.22, 12000, 2);
  noise(x, 256, 256, 0.1, 1500, 4);
  return toTex(c, true);
}
export function woodTex() {
  const [c, x] = mk(512, 256);
  const planks = 8, pw = 512 / planks;
  for (let i = 0; i < planks; i++) {
    const r = 196 + rand() * 22, g = 180 + rand() * 18, b = 150 + rand() * 18;
    x.fillStyle = `rgb(${r | 0},${g | 0},${b | 0})`;
    x.fillRect(i * pw, 0, pw, 256);
    for (let k = 0; k < 16; k++) {
      x.strokeStyle = `rgba(120,95,60,${0.08 + rand() * 0.15})`;
      x.lineWidth = 1 + rand() * 1.5;
      const ox = i * pw + rand() * pw;
      x.beginPath(); x.moveTo(ox, 0);
      x.bezierCurveTo(ox + rand() * 8 - 4, 80, ox + rand() * 8 - 4, 170, ox + rand() * 6 - 3, 256);
      x.stroke();
    }
    x.fillStyle = 'rgba(70,55,35,0.5)'; x.fillRect(i * pw, 0, 2, 256);
  }
  return toTex(c, true);
}
export function checkerTex() {
  const [c, x] = mk(256, 256);
  const cols = [['#56653a', '#878b83'], ['#8a8e86', '#5a6a3c']];
  for (let i = 0; i < 2; i++) for (let j = 0; j < 2; j++) {
    x.fillStyle = cols[i][j]; x.fillRect(i * 128, j * 128, 128, 128);
  }
  // fabric acoustic-panel speckle
  noise(x, 256, 256, 0.16, 14000, 1);
  x.strokeStyle = 'rgba(0,0,0,0.25)'; x.lineWidth = 2;
  x.strokeRect(1, 1, 127, 127); x.strokeRect(129, 129, 126, 126);
  x.strokeRect(129, 1, 126, 127); x.strokeRect(1, 129, 127, 126);
  return toTex(c, true);
}
export function stoneFloorTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#9c9890'; x.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 2; i++) for (let j = 0; j < 2; j++) {
    const g = 178 + rand() * 18;
    x.fillStyle = `rgb(${g | 0},${(g - 3) | 0},${(g - 9) | 0})`;
    x.fillRect(i * 128 + 2, j * 128 + 2, 124, 124);
  }
  noise(x, 256, 256, 0.12, 6000, 2);
  return toTex(c, true);
}

/* ---------- signage ---------- */
export function signboardTex() {
  const [c, x] = mk(1024, 280);
  const g = x.createLinearGradient(0, 0, 0, 280);
  g.addColorStop(0, '#9bbb33'); g.addColorStop(0.5, '#8fae2b'); g.addColorStop(1, '#7f9c25');
  x.fillStyle = g; x.fillRect(0, 0, 1024, 280);
  noise(x, 1024, 280, 0.06, 9000, 2);
  // soft hot-spots from the light boxes behind the panel
  for (const px of [260, 520, 780]) {
    const rg = x.createRadialGradient(px, 110, 10, px, 110, 220);
    rg.addColorStop(0, 'rgba(230,255,160,0.22)'); rg.addColorStop(1, 'rgba(230,255,160,0)');
    x.fillStyle = rg; x.fillRect(0, 0, 1024, 280);
  }
  drawNeonBottle(x, 430, 138, 112);
  x.shadowColor = 'rgba(0,0,0,0.25)'; x.shadowBlur = 6;
  x.fillStyle = '#ffffff';
  x.font = `700 62px ${LATIN}`; x.textBaseline = 'alphabetic';
  x.fillText('Milkshack', 530, 172);
  const w = x.measureText('Milkshack').width;
  x.font = `700 36px ${SANS}`;
  x.fillText('鮮奶小屋', 530 + w + 18, 170);
  x.shadowBlur = 0;
  // bottom edge shading
  x.fillStyle = 'rgba(0,0,0,0.18)'; x.fillRect(0, 268, 1024, 12);
  return toTex(c);
}

function drawCup(x, cx, top, w, h, opts = {}) {
  // clear plastic cup with milk + brown-sugar streaks + pearls
  x.save();
  x.beginPath();
  x.moveTo(cx - w / 2, top); x.lineTo(cx + w / 2, top);
  x.lineTo(cx + w * 0.38, top + h); x.lineTo(cx - w * 0.38, top + h); x.closePath();
  x.clip();
  const g = x.createLinearGradient(0, top, 0, top + h);
  g.addColorStop(0, opts.top || '#f4ead8'); g.addColorStop(0.55, opts.mid || '#e9d3ad'); g.addColorStop(1, opts.bot || '#8a4a1c');
  x.fillStyle = g; x.fillRect(cx - w, top, w * 2, h);
  if (opts.streaks !== false) {
    x.strokeStyle = 'rgba(120,58,18,0.75)'; x.lineWidth = w * 0.07;
    for (let i = 0; i < 6; i++) {
      const sx = cx - w * 0.45 + i * w * 0.18;
      x.beginPath(); x.moveTo(sx, top + h * 0.15);
      x.bezierCurveTo(sx + w * 0.1, top + h * 0.4, sx - w * 0.1, top + h * 0.6, sx + w * 0.05, top + h);
      x.stroke();
    }
  }
  if (opts.pearls !== false) {
    x.fillStyle = '#2b160b';
    for (let i = 0; i < 26; i++) {
      x.beginPath();
      x.arc(cx - w * 0.36 + rand() * w * 0.72, top + h * (0.78 + rand() * 0.2), w * 0.055, 0, 7); x.fill();
    }
  }
  x.restore();
  x.strokeStyle = 'rgba(255,255,255,0.8)'; x.lineWidth = 2;
  x.beginPath();
  x.moveTo(cx - w / 2, top); x.lineTo(cx - w * 0.38, top + h);
  x.lineTo(cx + w * 0.38, top + h); x.lineTo(cx + w / 2, top); x.stroke();
  x.fillStyle = 'rgba(255,255,255,0.9)'; x.fillRect(cx - w / 2 - 3, top - 5, w + 6, 6); // sealing film rim
}

export function bannerTex() {
  const [c, x] = mk(1024, 168);
  const g = x.createLinearGradient(0, 0, 1024, 0);
  g.addColorStop(0, '#d9822e'); g.addColorStop(0.05, '#f3c98f'); g.addColorStop(0.22, '#fbecd2');
  g.addColorStop(0.55, '#f8e3bd'); g.addColorStop(0.8, '#f0b465'); g.addColorStop(1, '#c9621f');
  x.fillStyle = g; x.fillRect(0, 0, 1024, 168);
  // swoosh
  x.strokeStyle = 'rgba(214,120,40,0.5)'; x.lineWidth = 3;
  x.beginPath(); x.moveTo(60, 150); x.bezierCurveTo(300, 120, 500, 165, 760, 110); x.stroke();
  x.fillStyle = '#c8241b';
  x.font = `900 70px ${SERIF}`; x.textBaseline = 'middle';
  x.fillText('冬季限定', 70, 70);
  x.font = `italic 700 18px ${LATIN}`; x.fillStyle = '#7a3a14';
  x.fillText('12.01  NEW ARRIVAL', 380, 36);
  x.font = `900 46px ${SERIF}`; x.fillStyle = '#c8241b';
  x.fillText('黑糖珍珠鮮奶', 380, 84);
  x.font = `700 20px ${SANS}`; x.fillStyle = '#5a2a10';
  x.fillText('濃醇鮮奶 · 手炒黑糖 · Q彈珍珠', 120, 138);
  // cup illustration + "限定" badge
  x.fillStyle = '#fff6e5'; x.beginPath(); x.arc(706, 46, 26, 0, 7); x.fill();
  x.strokeStyle = '#c8241b'; x.lineWidth = 2; x.stroke();
  x.fillStyle = '#c8241b'; x.font = `900 18px ${SANS}`; x.textAlign = 'center';
  x.fillText('限定', 706, 47);
  drawCup(x, 800, 22, 110, 135);
  drawFlatBottle(x, 800, 98, 18, 'rgba(255,255,255,0.85)', 'rgba(120,58,18,0.8)');
  x.fillStyle = '#3b1a08'; x.font = `700 22px ${SANS}`;
  x.fillText('黑糖珍珠鮮奶', 935, 60);
  x.font = `500 14px ${SANS}`; x.fillText('大杯 L  NT$70', 935, 88);
  x.textAlign = 'left';
  x.fillStyle = '#ffffff'; x.font = `700 13px ${LATIN}`;
  x.fillText('Milkshack', 960, 155);
  return toTex(c);
}

export function posterTex() {
  const [c, x] = mk(256, 720);
  const g = x.createLinearGradient(0, 0, 0, 720);
  g.addColorStop(0, '#6f9a39'); g.addColorStop(1, '#4f7a2c');
  x.fillStyle = g; x.fillRect(0, 0, 256, 720);
  x.strokeStyle = '#e9f2d0'; x.lineWidth = 4; x.strokeRect(8, 8, 240, 704);
  drawFlatBottle(x, 40, 40, 18, '#fff', '#4f7a2c');
  x.fillStyle = '#fff'; x.font = `700 16px ${LATIN}`; x.fillText('Milkshack', 58, 46);
  x.font = `900 58px ${SANS}`; x.textAlign = 'center';
  x.fillText('超人氣', 128, 118);
  x.font = `500 18px ${SANS}`; x.fillText('人氣飲品 TOP 5', 128, 150);
  const tops = [
    ['#f5efe2', '#eadbc0', '#6b3a17'], ['#f1d9a8', '#d9a95b', '#7a4a1a'], ['#efe4cf', '#d8c3a0', '#3a1d0c'],
    ['#e8f1c8', '#c9db8c', '#9fbf50'], ['#f6e2c9', '#e5a96a', '#a8561c'],
  ];
  for (let i = 0; i < 5; i++) {
    const y = 180 + i * 104;
    x.fillStyle = 'rgba(255,255,255,0.12)'; rr(x, 22, y, 212, 92, 10); x.fill();
    drawCup(x, 72, y + 8, 56, 78, { top: tops[i][0], mid: tops[i][1], bot: tops[i][2], streaks: i % 2 === 0, pearls: i !== 3 });
    x.fillStyle = '#fff'; x.textAlign = 'left';
    x.font = `700 20px ${SANS}`;
    x.fillText(['珍珠鮮奶', '焙茶拿鐵', '黑糖珍奶', '抹茶鮮奶', '芋泥鮮奶'][i], 112, y + 42);
    x.font = `500 15px ${SANS}`; x.fillStyle = '#e6f1cc';
    x.fillText(['M 60 · L 70', 'M 55 · L 65', 'L 70', 'M 65 · L 75', 'L 75'][i], 112, y + 68);
  }
  x.fillStyle = '#ffeb8a'; x.font = `700 15px ${SANS}`; x.textAlign = 'center';
  x.fillText('鮮奶小屋 · 現煮好茶', 128, 704);
  return toTex(c);
}

export function sideBannerTex() {
  const [c, x] = mk(128, 512);
  const g = x.createLinearGradient(0, 0, 0, 512);
  g.addColorStop(0, '#e0452f'); g.addColorStop(1, '#f08a3a');
  x.fillStyle = g; x.fillRect(0, 0, 128, 512);
  x.fillStyle = '#fff3e0'; x.beginPath(); x.arc(64, 64, 42, 0, 7); x.fill();
  drawFlatBottle(x, 64, 66, 30, '#e0452f', '#fff3e0');
  x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.font = `900 52px ${SERIF}`;
  ['鮮', '果', '茶'].forEach((ch, i) => x.fillText(ch, 64, 158 + i * 64));
  x.font = `700 22px ${SANS}`;
  ['季', '節', '限', '定'].forEach((ch, i) => x.fillText(ch, 64, 360 + i * 28));
  x.fillStyle = '#ffe9a8'; x.fillRect(16, 480, 96, 4);
  return toTex(c);
}

export function tvMenuTex(variant = 0) {
  const [c, x] = mk(512, 288);
  x.fillStyle = '#d4ecf8'; x.fillRect(0, 0, 512, 288);
  x.fillStyle = '#bfe0f2'; x.fillRect(0, 0, 512, 22);
  x.fillStyle = '#2d6f2d'; x.font = `700 13px ${LATIN}`;
  x.fillText('Milkshack 鮮奶小屋', 10, 15);
  x.fillStyle = '#4a6a7a'; x.font = `500 10px ${SANS}`;
  x.fillText(variant ? '中杯 M / 大杯 L' : '冰塊甜度可調整', 400, 15);
  const names = ['紅茶拿鐵', '綠茶鮮奶', '珍珠鮮奶', '焙茶拿鐵', '烏龍奶茶', '芋泥鮮奶', '紅茶', '青茶', '四季春',
    '冬瓜檸檬', '檸檬綠', '百香綠', '黑糖鮮奶', '抹茶拿鐵', '可可鮮奶', '蜂蜜紅茶', '柳橙綠', '養樂多綠', '仙草凍奶', '布丁奶茶'];
  const heads = variant ? ['鮮奶系列', '原味茶', '果茶', '特調'] : ['雲朵奶霜', '鮮奶茶', '純茶', '季節限定'];
  for (let col = 0; col < 4; col++) {
    const cx = 8 + col * 126;
    x.fillStyle = '#2f8a3a'; rr(x, cx, 30, 118, 18, 4); x.fill();
    x.fillStyle = '#fff'; x.font = `700 12px ${SANS}`; x.fillText(heads[col], cx + 6, 43);
    for (let r = 0; r < 11; r++) {
      const y = 62 + r * 18;
      x.fillStyle = r % 2 ? '#c7e4f3' : '#dcf0fa'; x.fillRect(cx, y - 11, 118, 17);
      x.fillStyle = '#21323c'; x.font = `500 11px ${SANS}`;
      x.fillText(names[(col * 7 + r * 3 + variant * 5) % names.length], cx + 4, y + 2);
      x.fillStyle = '#1c4a8c'; x.font = `700 10px ${LATIN}`;
      const p = 40 + ((col * 13 + r * 7 + variant * 3) % 6) * 5;
      x.fillText(String(p), cx + 78, y + 2); x.fillText(String(p + 10), cx + 98, y + 2);
      if ((r + col + variant) % 5 === 0) { x.fillStyle = '#e2452f'; x.beginPath(); x.arc(cx + 70, y - 2, 3, 0, 7); x.fill(); }
    }
  }
  // green grass strip with little cups like the real boards' footer art
  x.fillStyle = '#8cc04a'; x.beginPath(); x.moveTo(0, 288); x.bezierCurveTo(150, 266, 330, 282, 512, 262); x.lineTo(512, 288); x.fill();
  for (let i = 0; i < 6; i++) { x.fillStyle = '#ffffff'; x.fillRect(20 + i * 18, 270, 10, 14); }
  return toTex(c);
}

export function wallSignTex() {
  const [c, x] = mk(512, 128);
  x.textAlign = 'center'; x.textBaseline = 'middle';
  x.font = `700 74px ${LATIN}`;
  x.shadowColor = '#8ff6ff'; x.shadowBlur = 26;
  x.fillStyle = '#e8ffff';
  x.fillText('Milkshack', 256, 66); x.fillText('Milkshack', 256, 66);
  x.shadowBlur = 6; x.fillStyle = '#ffffff'; x.fillText('Milkshack', 256, 66);
  return toTex(c);
}

export function neonLogoTex() {
  const [c, x] = mk(256, 256);
  drawNeonBottle(x, 128, 128, 104);
  return toTex(c);
}

export function haloTex(color = '120,240,255') {
  const [c, x] = mk(128, 128);
  const g = x.createRadialGradient(64, 64, 0, 64, 64, 64);
  g.addColorStop(0, `rgba(${color},0.9)`); g.addColorStop(0.4, `rgba(${color},0.25)`); g.addColorStop(1, `rgba(${color},0)`);
  x.fillStyle = g; x.fillRect(0, 0, 128, 128);
  return toTex(c);
}

export function pickupSignTex() {
  const [c, x] = mk(256, 200);
  x.fillStyle = '#2f7a35'; x.fillRect(0, 0, 256, 200);
  x.strokeStyle = '#ffffff'; x.lineWidth = 5; x.strokeRect(10, 10, 236, 180);
  x.fillStyle = '#f0c419'; x.fillRect(18, 18, 34, 60);
  x.fillStyle = '#2f7a35'; x.font = `900 18px ${SANS}`; x.textAlign = 'center';
  x.fillText('鮮', 35, 44); x.fillText('點', 35, 68);
  x.fillStyle = '#fff'; x.font = `900 56px ${SANS}`;
  x.fillText('已結帳', 140, 82);
  x.fillText('取餐區', 128, 148);
  x.font = `700 14px ${LATIN}`; x.fillText('PICK-UP AREA', 128, 178);
  return toTex(c);
}

export function photoGridTex() {
  const [c, x] = mk(512, 448);
  const frames = [
    [30, 20, 150, 120], [200, 10, 120, 90], [340, 40, 140, 110],
    [20, 165, 120, 100], [160, 125, 130, 110], [310, 170, 110, 90], [432, 168, 70, 70],
    [40, 290, 110, 90], [175, 260, 120, 110], [320, 285, 150, 130], [60, 395, 90, 50],
  ];
  for (const [fx, fy, fw, fh] of frames) {
    x.fillStyle = 'rgba(0,0,0,0.35)'; x.fillRect(fx + 4, fy + 5, fw, fh);
    x.fillStyle = '#f7f7f4'; x.fillRect(fx, fy, fw, fh);
    const ix = fx + 10, iy = fy + 10, iw = fw - 20, ih = fh - 20;
    const g = x.createLinearGradient(0, iy, 0, iy + ih);
    const sky = ['#9cc9e8', '#bfd9ee', '#e8c99a', '#a9c7d8'][Math.floor(rand() * 4)];
    g.addColorStop(0, sky); g.addColorStop(0.5, sky);
    g.addColorStop(0.52, ['#6f9a42', '#88a84e', '#5f8a3a'][Math.floor(rand() * 3)]); g.addColorStop(1, '#3f6a2a');
    x.fillStyle = g; x.fillRect(ix, iy, iw, ih);
    if (rand() < 0.7) { // a cow or two in the pasture
      x.fillStyle = '#fff'; x.fillRect(ix + iw * 0.3, iy + ih * 0.55, iw * 0.22, ih * 0.14);
      x.fillStyle = '#222'; x.fillRect(ix + iw * 0.36, iy + ih * 0.57, iw * 0.07, ih * 0.07);
    }
  }
  return toTex(c);
}

export function decalTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#21a33a'; x.beginPath(); x.arc(128, 128, 124, 0, 7); x.fill();
  drawFlatBottle(x, 128, 132, 96, '#ffffff', '#21a33a');
  return toTex(c);
}

export function saltChickenSignTex() {
  const [c, x] = mk(1024, 180);
  const g = x.createLinearGradient(0, 0, 0, 180);
  g.addColorStop(0, '#e2232a'); g.addColorStop(1, '#b3121b');
  x.fillStyle = g; x.fillRect(0, 0, 1024, 180);
  x.strokeStyle = '#ffd34d'; x.lineWidth = 4; x.strokeRect(10, 10, 1004, 160);
  x.fillStyle = '#fff'; x.font = `900 118px ${SERIF}`; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.shadowColor = 'rgba(0,0,0,0.5)'; x.shadowBlur = 8;
  x.fillText('鹽 水 雞', 512, 92);
  x.shadowBlur = 0;
  x.font = `700 26px ${SANS}`; x.fillStyle = '#ffe680';
  x.fillText('古早味', 120, 70); x.fillText('現點現拌', 120, 108);
  x.fillText('雞肉 · 時蔬', 900, 70); x.fillText('海鮮 · 冷盤', 900, 108);
  return toTex(c);
}

export function douhuaSignTex() {
  const [c, x] = mk(1024, 200);
  const g = x.createLinearGradient(0, 0, 0, 200);
  g.addColorStop(0, '#eef3c9'); g.addColorStop(1, '#d6e3a1');
  x.fillStyle = g; x.fillRect(0, 0, 1024, 200);
  noise(x, 1024, 200, 0.05, 3000, 2);
  x.fillStyle = '#3e5a2a'; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.font = `900 96px ${SERIF}`;
  x.fillText('豆 花', 380, 100);
  x.font = `700 34px ${SANS}`;
  x.fillText('仙草 · 粉圓 · 綠豆湯', 740, 82);
  x.font = `500 22px ${SANS}`;
  x.fillText('古早味甜品  冰品 · 熱湯', 740, 128);
  // simple bowl icon
  x.strokeStyle = '#3e5a2a'; x.lineWidth = 6;
  x.beginPath(); x.arc(150, 92, 46, 0, Math.PI); x.stroke();
  x.beginPath(); x.moveTo(98, 92); x.lineTo(202, 92); x.stroke();
  return toTex(c);
}

export function lanternTex() {
  const [c, x] = mk(256, 128);
  x.fillStyle = '#e22a22'; x.fillRect(0, 0, 256, 128);
  x.fillStyle = '#1a0a05'; x.font = `900 30px ${SERIF}`; x.textAlign = 'center'; x.textBaseline = 'middle';
  for (const cx of [64, 192]) { x.fillText('鹽', cx, 34); x.fillText('水', cx, 64); x.fillText('雞', cx, 94); }
  return toTex(c);
}

export function priceBoardTex() {
  const [c, x] = mk(128, 320);
  x.fillStyle = '#f7f5ef'; x.fillRect(0, 0, 128, 320);
  x.fillStyle = '#1c1c1c'; x.fillRect(0, 0, 128, 34);
  x.fillStyle = '#fff'; x.font = `900 20px ${SANS}`; x.textAlign = 'center';
  x.fillText('價 目 表', 64, 24);
  x.textAlign = 'left';
  const items = ['雞腿', '雞胸', '雞翅', '花椰菜', '玉米筍', '杏鮑菇', '透抽', '鴨血', '豆干', '青椒', '秋葵', '甜不辣'];
  items.forEach((it, i) => {
    x.fillStyle = '#222'; x.font = `500 15px ${SANS}`; x.fillText(it, 10, 58 + i * 21);
    x.fillStyle = '#c8241b'; x.font = `700 14px ${LATIN}`; x.fillText('$' + (20 + (i * 7) % 50), 86, 58 + i * 21);
  });
  return toTex(c);
}

export function upstairsWindowTex() {
  const [c, x] = mk(256, 128);
  const g = x.createLinearGradient(0, 0, 0, 128);
  g.addColorStop(0, '#0b1a33'); g.addColorStop(1, '#16305a');
  x.fillStyle = g; x.fillRect(0, 0, 256, 128);
  x.fillStyle = 'rgba(80,150,255,0.12)';
  for (let i = 0; i < 18; i++) x.fillRect(0, 8 + i * 7, 256, 2); // blinds
  x.fillStyle = 'rgba(10,15,25,0.9)'; x.fillRect(124, 0, 8, 128);
  // a couple of plants silhouettes
  x.fillStyle = 'rgba(5,10,20,0.85)';
  x.beginPath(); x.ellipse(60, 112, 26, 20, 0, 0, 7); x.fill();
  x.beginPath(); x.ellipse(200, 116, 18, 14, 0, 0, 7); x.fill();
  return toTex(c);
}

export function cityWindowsTex() {
  const [c, x] = mk(512, 256);
  x.fillStyle = '#14161c'; x.fillRect(0, 0, 512, 256);
  for (let i = 0; i < 16; i++) for (let j = 0; j < 6; j++) {
    const lit = rand();
    x.fillStyle = lit < 0.3 ? `rgba(255,${200 + rand() * 40 | 0},140,0.85)` : lit < 0.45 ? 'rgba(150,200,255,0.55)' : '#0d0f14';
    x.fillRect(8 + i * 32, 14 + j * 40, 20, 24);
  }
  return toTex(c);
}

export function shutterTex() {
  const [c, x] = mk(64, 64);
  x.fillStyle = '#7e8288'; x.fillRect(0, 0, 64, 64);
  for (let i = 0; i < 8; i++) { x.fillStyle = 'rgba(0,0,0,0.3)'; x.fillRect(0, i * 8 + 6, 64, 2); }
  return toTex(c, true);
}

export function spillTex() {
  const [c, x] = mk(256, 256);
  const g = x.createRadialGradient(128, 40, 4, 128, 60, 200);
  g.addColorStop(0, 'rgba(255,236,200,0.9)'); g.addColorStop(0.5, 'rgba(255,220,170,0.3)'); g.addColorStop(1, 'rgba(255,220,170,0)');
  x.fillStyle = g; x.fillRect(0, 0, 256, 256);
  return toTex(c);
}

export function noticeTex() {
  // small A4-ish notice beside the window (like the shop's LINE / membership notice)
  const [c, x] = mk(128, 160);
  x.fillStyle = '#e2f4ef'; x.fillRect(0, 0, 128, 160);
  x.fillStyle = '#2f8a5a'; x.fillRect(0, 0, 128, 26);
  x.fillStyle = '#fff'; x.font = `700 14px ${SANS}`; x.textAlign = 'center'; x.fillText('會員集點', 64, 18);
  x.fillStyle = '#244'; x.font = `500 11px ${SANS}`;
  ['加入官方帳號', '每杯集一點', '滿十點送一杯'].forEach((t, i) => x.fillText(t, 64, 48 + i * 18));
  x.fillStyle = '#111'; x.fillRect(40, 104, 48, 48);
  x.fillStyle = '#fff';
  for (let i = 0; i < 30; i++) x.fillRect(42 + (rand() * 11 | 0) * 4, 106 + (rand() * 11 | 0) * 4, 4, 4);
  return toTex(c);
}
