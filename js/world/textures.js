// Taipei Order — Canvas2D textures for the new locations (all original artwork drawn at runtime).
import * as THREE from 'three';
import { SANS, SERIF, LATIN } from '../scene-textures.js';
export { SANS, SERIF, LATIN };

let seed = 98765;
function rand() {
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
function fit(ctx, text, maxW, size, font, weight = '700') {
  let s = size;
  ctx.font = `${weight} ${s}px ${font}`;
  while (ctx.measureText(text).width > maxW && s > 6) { s -= 2; ctx.font = `${weight} ${s}px ${font}`; }
  return s;
}
const cache = new Map();
const once = (key, fn) => { if (!cache.has(key)) { const t = fn(); t.userData.shared = true; cache.set(key, t); } return cache.get(key); };

/* ================= tiling surfaces ================= */
export function peelingWallTex() {
  const [c, x] = mk(512, 512);
  x.fillStyle = '#a9b99a'; x.fillRect(0, 0, 512, 512);
  noise(x, 512, 512, 0.12, 9000, 3);
  // patches where the green paint has flaked off to grey plaster
  for (let k = 0; k < 7; k++) {
    const px = rand() * 512, py = 120 + rand() * 392, r = 8 + rand() * 34;
    x.fillStyle = `rgba(${168 + rand() * 20 | 0},${170 + rand() * 18 | 0},${160 + rand() * 14 | 0},0.95)`;
    x.beginPath();
    for (let a = 0; a < 7; a += 0.6) {
      const rr2 = r * (0.6 + rand() * 0.6);
      x.lineTo(px + Math.cos(a) * rr2, py + Math.sin(a) * rr2 * 0.8);
    }
    x.closePath(); x.fill();
    x.strokeStyle = 'rgba(70,80,60,0.35)'; x.lineWidth = 1.2; x.stroke();
  }
  // water stains running down
  for (let k = 0; k < 7; k++) {
    const sx = rand() * 512;
    const g = x.createLinearGradient(0, 0, 0, 512);
    g.addColorStop(0, 'rgba(90,80,50,0.28)'); g.addColorStop(1, 'rgba(90,80,50,0)');
    x.fillStyle = g; x.fillRect(sx, 0, 8 + rand() * 30, 200 + rand() * 300);
  }
  // mould specks
  for (let i = 0; i < 300; i++) { x.fillStyle = `rgba(30,40,25,${rand() * 0.25})`; x.fillRect(rand() * 512, 400 + rand() * 112, 3, 3); }
  return toTex(c, true);
}
export function oldTileTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#5a554c'; x.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) {
    const g = 168 + rand() * 20;
    x.fillStyle = `rgb(${g + 8 | 0},${g | 0},${g - 18 | 0})`;
    x.fillRect(i * 64 + 2, j * 64 + 2, 60, 60);
    if (rand() < 0.15) { x.strokeStyle = 'rgba(40,35,30,0.6)'; x.beginPath(); x.moveTo(i * 64 + rand() * 60, j * 64); x.lineTo(i * 64 + rand() * 60, j * 64 + 64); x.stroke(); }
  }
  noise(x, 256, 256, 0.15, 5000, 2);
  return toTex(c, true);
}
export function terrazzoTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#b9b4a8'; x.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 900; i++) {
    const g = rand();
    x.fillStyle = g < 0.4 ? '#7e786c' : g < 0.7 ? '#e6e1d4' : g < 0.85 ? '#5d6a5a' : '#a3876a';
    x.beginPath(); x.arc(rand() * 256, rand() * 256, 1 + rand() * 3, 0, 7); x.fill();
  }
  return toTex(c, true);
}
/** small rectangular facade tiles (二丁掛) used on countless Taipei apartment blocks */
export function wallTileTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#8f877a'; x.fillRect(0, 0, 256, 256);
  const th = 256 / 8, tw = 256 / 3;
  for (let j = 0; j < 8; j++) for (let i = -1; i < 4; i++) {
    const off = j % 2 ? tw / 2 : 0;
    const g = 196 + rand() * 22;
    x.fillStyle = `rgb(${g | 0},${g - 6 | 0},${g - 18 | 0})`;
    x.fillRect(i * tw + off + 2, j * th + 2, tw - 4, th - 4);
  }
  noise(x, 256, 256, 0.16, 5000, 2);
  // grime streaks
  for (let k = 0; k < 6; k++) { x.fillStyle = 'rgba(50,45,40,0.12)'; x.fillRect(rand() * 256, 0, 6 + rand() * 12, 256); }
  return toTex(c, true);
}
export function concreteTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#8c8c88'; x.fillRect(0, 0, 256, 256);
  noise(x, 256, 256, 0.22, 14000, 2);
  for (let k = 0; k < 10; k++) { x.fillStyle = `rgba(40,40,40,${0.05 + rand() * 0.08})`; x.beginPath(); x.arc(rand() * 256, rand() * 256, 6 + rand() * 30, 0, 7); x.fill(); }
  return toTex(c, true);
}
export function grimeWallTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#b8b2a6'; x.fillRect(0, 0, 256, 256);
  noise(x, 256, 256, 0.2, 10000, 2);
  for (let k = 0; k < 9; k++) {
    const g = x.createLinearGradient(0, 0, 0, 256);
    g.addColorStop(0, 'rgba(40,40,35,0.25)'); g.addColorStop(1, 'rgba(40,40,35,0)');
    x.fillStyle = g; x.fillRect(rand() * 256, 0, 4 + rand() * 18, 256);
  }
  return toTex(c, true);
}
export function linoTex() {
  const [c, x] = mk(256, 256);
  x.fillStyle = '#cfd4d6'; x.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 2; i++) for (let j = 0; j < 2; j++) {
    const g = 214 + rand() * 12;
    x.fillStyle = `rgb(${g | 0},${g + 3 | 0},${g + 5 | 0})`; x.fillRect(i * 128 + 1, j * 128 + 1, 126, 126);
  }
  noise(x, 256, 256, 0.06, 4000, 2);
  return toTex(c, true);
}

/* ================= apartment ================= */
/** night skyline seen from a rooftop room, with an original Taipei 101 silhouette in the distance */
export function skylineTex() {
  return once('skyline', () => {
    const [c, x] = mk(2048, 512);
    const g = x.createLinearGradient(0, 0, 0, 512);
    g.addColorStop(0, '#0a0f22'); g.addColorStop(0.55, '#1b2140'); g.addColorStop(0.8, '#3a3050'); g.addColorStop(1, '#2a2436');
    x.fillStyle = g; x.fillRect(0, 0, 2048, 512);
    for (let i = 0; i < 90; i++) { x.fillStyle = `rgba(255,255,255,${rand() * 0.5})`; x.fillRect(rand() * 2048, rand() * 200, 1.5, 1.5); }
    // far layer
    const layer = (base, hmin, hmax, col, lit, wmin = 20, wmax = 70) => {
      let px = -10;
      while (px < 2058) {
        const w = wmin + rand() * (wmax - wmin), h = hmin + rand() * (hmax - hmin);
        x.fillStyle = col; x.fillRect(px, base - h, w, h + 200);
        for (let wy = base - h + 6; wy < base; wy += 9) for (let wx = px + 4; wx < px + w - 4; wx += 8) {
          if (rand() < lit) { x.fillStyle = rand() < 0.75 ? `rgba(255,${190 + rand() * 50 | 0},120,0.85)` : 'rgba(170,210,255,0.7)'; x.fillRect(wx, wy, 3, 4); }
        }
        px += w + rand() * 4;
      }
    };
    layer(420, 40, 150, '#151a2c', 0.3);
    // 101 silhouette (stacked flared segments) at the right third
    const cx = 1000, base = 400;
    const halo0 = x.createRadialGradient(cx, base - 160, 10, cx, base - 160, 230);
    halo0.addColorStop(0, 'rgba(90,200,180,0.22)'); halo0.addColorStop(1, 'rgba(90,200,180,0)');
    x.fillStyle = halo0; x.fillRect(cx - 240, base - 400, 480, 480);
    x.fillStyle = '#2a3456';
    x.fillRect(cx - 26, base - 70, 52, 70);
    for (let i = 0; i < 8; i++) {
      const y = base - 70 - i * 26;
      x.beginPath(); x.moveTo(cx - 20, y); x.lineTo(cx - 25, y - 26); x.lineTo(cx + 25, y - 26); x.lineTo(cx + 20, y); x.closePath(); x.fill();
      x.fillStyle = 'rgba(140,240,210,0.9)'; x.fillRect(cx - 25, y - 26, 50, 2.5);
      x.fillStyle = 'rgba(255,230,170,0.5)'; for (let k = 0; k < 5; k++) x.fillRect(cx - 16 + k * 7, y - 18, 3, 10);
      x.fillStyle = '#2a3456';
    }
    const top = base - 70 - 8 * 26;
    x.fillRect(cx - 12, top - 22, 24, 22); x.fillRect(cx - 7, top - 38, 14, 16); x.fillRect(cx - 2, top - 80, 4, 42);
    x.fillStyle = 'rgba(255,80,60,0.95)'; x.beginPath(); x.arc(cx, top - 80, 3.5, 0, 7); x.fill();
    layer(470, 30, 110, '#0e111c', 0.35, 40, 110);
    layer(530, 30, 80, '#07090f', 0.2, 60, 140);
    // neighbouring rooftop water tanks
    x.fillStyle = '#05070c';
    x.fillRect(120, 380, 50, 50); x.beginPath(); x.ellipse(145, 380, 25, 8, 0, 0, 7); x.fill();
    x.fillRect(1500, 395, 60, 40);
    return toTex(c);
  });
}
/** skyline repeated n times horizontally (so wide view planes never show an edge) */
export function skylineWideTex(n = 3) {
  return once('skyline' + n, () => {
    const t = skylineTex().clone();
    t.wrapS = THREE.RepeatWrapping; t.repeat.x = n; t.needsUpdate = true;
    return t;
  });
}
export function calendarTex() {
  const [c, x] = mk(128, 180);
  x.fillStyle = '#f4f1e8'; x.fillRect(0, 0, 128, 180);
  x.fillStyle = '#c8241b'; x.fillRect(0, 0, 128, 40);
  x.fillStyle = '#fff'; x.font = `900 26px ${SERIF}`; x.textAlign = 'center'; x.fillText('十二月', 64, 30);
  x.fillStyle = '#c8241b'; x.font = `900 80px ${LATIN}`; x.fillText('8', 64, 125);
  x.fillStyle = '#333'; x.font = `500 16px ${SANS}`; x.fillText('星期二', 64, 160);
  return toTex(c);
}
export function posterBandTex() {
  const [c, x] = mk(256, 360);
  const g = x.createLinearGradient(0, 0, 0, 360);
  g.addColorStop(0, '#20304a'); g.addColorStop(1, '#0d1220');
  x.fillStyle = g; x.fillRect(0, 0, 256, 360);
  x.fillStyle = '#e9c45a'; x.font = `900 44px ${SANS}`; x.textAlign = 'center'; x.fillText('夜 市', 128, 80);
  x.fillStyle = '#f2f2f2'; x.font = `700 20px ${SANS}`; x.fillText('LIVE MUSIC · 週五', 128, 120);
  x.strokeStyle = '#e9c45a'; x.lineWidth = 3;
  for (let i = 0; i < 5; i++) { x.beginPath(); x.arc(128, 230, 20 + i * 16, 0, 7); x.stroke(); }
  // torn corner
  x.fillStyle = '#a9b99a'; x.beginPath(); x.moveTo(256, 360); x.lineTo(200, 360); x.lineTo(256, 300); x.fill();
  return toTex(c);
}
export function tvScreenTex() {
  const [c, x] = mk(256, 144);
  const g = x.createLinearGradient(0, 0, 256, 144);
  g.addColorStop(0, '#2a6fd6'); g.addColorStop(1, '#40c0a0');
  x.fillStyle = g; x.fillRect(0, 0, 256, 144);
  x.fillStyle = 'rgba(0,0,0,0.5)'; x.fillRect(0, 110, 256, 34);
  x.fillStyle = '#fff'; x.font = `700 16px ${SANS}`; x.fillText('今日新聞  台北 晴 18°C', 10, 132);
  x.fillStyle = '#ffd34d'; x.fillRect(10, 12, 46, 18); x.fillStyle = '#222'; x.font = `900 13px ${SANS}`; x.fillText('LIVE', 18, 26);
  return toTex(c);
}

/* ================= street signage ================= */
export function luroufanSignTex() {
  return once('lrf', () => {
    const [c, x] = mk(1024, 220);
    x.fillStyle = '#f6f1e4'; x.fillRect(0, 0, 1024, 220);
    noise(x, 1024, 220, 0.06, 4000, 2);
    x.strokeStyle = '#b5171c'; x.lineWidth = 14; x.strokeRect(10, 10, 1004, 200);
    x.lineWidth = 3; x.strokeRect(26, 26, 972, 168);
    x.fillStyle = '#b5171c'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.font = `900 136px ${SERIF}`;
    x.fillText('阿嬤滷肉飯', 560, 112);
    // red seal with 古早味
    x.fillStyle = '#b5171c'; rr(x, 52, 48, 96, 124, 10); x.fill();
    x.fillStyle = '#f6f1e4'; x.font = `900 34px ${SERIF}`;
    x.fillText('古', 100, 72); x.fillText('早', 100, 110); x.fillText('味', 100, 148);
    x.fillStyle = '#5a1a10'; x.font = `700 22px ${LATIN}`;
    x.fillText('A-MA BRAISED PORK RICE · SINCE 1978', 560, 190);
    return toTex(c);
  });
}
export function luroufanMenuTex() {
  return once('lrfMenu', () => {
    const [c, x] = mk(512, 384);
    x.fillStyle = '#fbf7ea'; x.fillRect(0, 0, 512, 384);
    x.fillStyle = '#b5171c'; x.fillRect(0, 0, 512, 56);
    x.fillStyle = '#fff'; x.font = `900 34px ${SERIF}`; x.textAlign = 'center'; x.fillText('菜 單', 256, 40);
    const items = [['滷肉飯', '小 35 · 大 50'], ['雞肉飯', '40'], ['控肉飯', '75'], ['滷蛋', '15'], ['燙青菜', '35'], ['貢丸湯', '30'], ['味噌湯', '25'], ['豆腐', '20']];
    x.textAlign = 'left';
    items.forEach(([n, p], i) => {
      const col = i % 2, row = i >> 1;
      const px = 24 + col * 250, py = 100 + row * 74;
      x.fillStyle = '#222'; x.font = `900 34px ${SERIF}`; x.fillText(n, px, py);
      x.fillStyle = '#b5171c'; x.font = `700 22px ${SANS}`; x.fillText(p, px, py + 30);
    });
    return toTex(c);
  });
}
export function yansujiSignTex() {
  return once('ysj', () => {
    const [c, x] = mk(1024, 220);
    const g = x.createLinearGradient(0, 0, 0, 220);
    g.addColorStop(0, '#ffd534'); g.addColorStop(1, '#f2b70c');
    x.fillStyle = g; x.fillRect(0, 0, 1024, 220);
    for (const px of [250, 512, 770]) {
      const rg = x.createRadialGradient(px, 100, 10, px, 100, 240);
      rg.addColorStop(0, 'rgba(255,255,220,0.35)'); rg.addColorStop(1, 'rgba(255,255,220,0)');
      x.fillStyle = rg; x.fillRect(0, 0, 1024, 220);
    }
    x.fillStyle = '#d8231b'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.font = `900 128px ${SANS}`;
    x.lineWidth = 10; x.strokeStyle = '#fff8d8'; x.strokeText('師大鹽酥雞', 560, 104);
    x.fillText('師大鹽酥雞', 560, 104);
    // drumstick icon
    x.fillStyle = '#b8651c'; x.beginPath(); x.ellipse(110, 96, 52, 38, -0.6, 0, 7); x.fill();
    x.fillStyle = '#f4ead2'; x.fillRect(130, 112, 34, 14); x.beginPath(); x.arc(166, 112, 9, 0, 7); x.arc(166, 128, 9, 0, 7); x.fill();
    x.fillStyle = '#5a1a10'; x.font = `700 22px ${LATIN}`;
    x.fillText('SHIDA POPCORN CHICKEN · 現炸', 560, 190);
    return toTex(c);
  });
}
export function yansujiMenuTex() {
  return once('ysjMenu', () => {
    const [c, x] = mk(256, 400);
    x.fillStyle = '#fffbe6'; x.fillRect(0, 0, 256, 400);
    x.fillStyle = '#d8231b'; x.fillRect(0, 0, 256, 44);
    x.fillStyle = '#fff'; x.font = `900 26px ${SANS}`; x.textAlign = 'center'; x.fillText('自 選 區', 128, 31);
    const items = ['鹽酥雞 60', '雞排 80', '甜不辣 30', '杏鮑菇 40', '四季豆 35', '米血 25', '豆干 20', '花枝丸 35', '地瓜條 35', '九層塔 免費'];
    x.textAlign = 'left';
    items.forEach((t, i) => { x.fillStyle = i % 2 ? '#222' : '#5a2a10'; x.font = `700 21px ${SANS}`; x.fillText(t, 18, 80 + i * 32); });
    return toTex(c);
  });
}
export function learningCenterSignTex() {
  return once('lc', () => {
    const [c, x] = mk(1024, 200);
    const g = x.createLinearGradient(0, 0, 0, 200);
    g.addColorStop(0, '#2a6fa8'); g.addColorStop(1, '#1d5788');
    x.fillStyle = g; x.fillRect(0, 0, 1024, 200);
    x.fillStyle = 'rgba(255,255,255,0.9)';
    // simple mark: open book
    x.beginPath(); x.moveTo(70, 70); x.quadraticCurveTo(110, 55, 140, 75); x.lineTo(140, 140); x.quadraticCurveTo(110, 122, 70, 135); x.closePath(); x.fill();
    x.beginPath(); x.moveTo(210, 70); x.quadraticCurveTo(170, 55, 146, 75); x.lineTo(146, 140); x.quadraticCurveTo(170, 122, 210, 135); x.closePath(); x.fill();
    x.fillStyle = '#ffffff'; x.textBaseline = 'middle';
    x.font = `700 92px ${SANS}`; x.fillText('城南華語中心', 250, 88);
    x.font = `500 28px ${LATIN}`; x.fillStyle = '#d6e8f6';
    x.fillText('Chengnan Mandarin Learning Center · 2F', 254, 158);
    return toTex(c);
  });
}
export function lcDoorTex() {
  return once('lcDoor', () => {
    const [c, x] = mk(256, 256);
    x.clearRect(0, 0, 256, 256);
    x.fillStyle = 'rgba(255,255,255,0.92)'; x.textAlign = 'center';
    x.font = `700 30px ${SANS}`; x.fillText('城南華語中心', 128, 90);
    x.font = `500 18px ${SANS}`; x.fillText('華語課程 · 檢定考試', 128, 128);
    x.font = `500 16px ${LATIN}`; x.fillText('Mon–Sat 9:00–21:00', 128, 160);
    x.fillStyle = 'rgba(140,200,255,0.9)'; x.fillRect(48, 180, 160, 4);
    return toTex(c);
  });
}
export function lcBoardTex() {
  return once('lcBoard', () => {
    const [c, x] = mk(256, 384);
    x.fillStyle = '#2b2d30'; x.fillRect(0, 0, 256, 384);
    x.fillStyle = '#fff'; x.fillRect(10, 10, 236, 364);
    x.fillStyle = '#1d5788'; x.fillRect(10, 10, 236, 70);
    x.fillStyle = '#fff'; x.font = `700 30px ${SANS}`; x.textAlign = 'center'; x.fillText('華語檢定', 128, 56);
    x.fillStyle = '#1d5788'; x.font = `700 22px ${SANS}`;
    ['外送員專班', '看得懂地址', '看得懂菜單', '每天開放考試'].forEach((t, i) => x.fillText(t, 128, 130 + i * 44));
    x.fillStyle = '#d8231b'; x.font = `900 30px ${SANS}`; x.fillText('NT$100', 128, 330);
    return toTex(c);
  });
}
/** generic shop sign for neighbours */
export function shopSignTex(text, sub, bg, fg, opts = {}) {
  const [c, x] = mk(1024, 200);
  x.fillStyle = bg; x.fillRect(0, 0, 1024, 200);
  noise(x, 1024, 200, 0.05, 3000, 2);
  x.fillStyle = fg; x.textAlign = 'center'; x.textBaseline = 'middle';
  fit(x, text, 860, 120, opts.serif ? SERIF : SANS, '900');
  x.fillText(text, 512, sub ? 88 : 100);
  if (sub) { x.font = `700 30px ${SANS}`; x.globalAlpha = 0.85; x.fillText(sub, 512, 168); x.globalAlpha = 1; }
  return toTex(c);
}
export function steamTex() {
  return once('steam', () => {
    const [c, x] = mk(128, 256);
    for (let i = 0; i < 14; i++) {
      const g = x.createRadialGradient(64 + (rand() - 0.5) * 50, 40 + rand() * 180, 2, 64, 128, 60);
      g.addColorStop(0, 'rgba(255,255,255,0.22)'); g.addColorStop(1, 'rgba(255,255,255,0)');
      x.fillStyle = g; x.fillRect(0, 0, 128, 256);
    }
    const fade = x.createLinearGradient(0, 0, 0, 256);
    x.globalCompositeOperation = 'destination-in';
    fade.addColorStop(0, 'rgba(0,0,0,0)'); fade.addColorStop(0.5, 'rgba(0,0,0,1)'); fade.addColorStop(1, 'rgba(0,0,0,0.6)');
    x.fillStyle = fade; x.fillRect(0, 0, 128, 256);
    return toTex(c);
  });
}

/* ================= alley signage ================= */
const ROMAN = {
  '龍泉街': 'Longquan St.', '泰順街': 'Taishun St.', '浦城街': 'Pucheng St.', '師大路': 'Shida Rd.',
  '和平東路一段': 'Sec. 1, Heping E. Rd.', '雲和街': 'Yunhe St.', '青田街': 'Qingtian St.', '金華街': 'Jinhua St.',
  '溫州街': 'Wenzhou St.', '麗水街': 'Lishui St.', '永康街': 'Yongkang St.', '羅斯福路三段': 'Sec. 3, Roosevelt Rd.',
};
export const romanStreet = (s) => ROMAN[s] || '';

/** Taipei-style street/lane name plate: blue, white text, English below */
export function laneSignTex(street, lane) {
  const [c, x] = mk(512, 192);
  x.fillStyle = '#0f4c8a'; rr(x, 0, 0, 512, 192, 14); x.fill();
  x.strokeStyle = '#ffffff'; x.lineWidth = 5; rr(x, 9, 9, 494, 174, 10); x.stroke();
  x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle';
  const zh = `${street}${lane}`;
  fit(x, zh, 460, 84, SANS, '700');
  x.fillText(zh, 256, 80);
  const laneNum = (lane.match(/\d+/) || [''])[0];
  const en = [laneNum ? `Ln. ${laneNum}` : '', romanStreet(street)].filter(Boolean).join(', ');
  fit(x, en, 460, 34, LATIN, '700');
  x.fillText(en, 256, 150);
  return toTex(c);
}
export function alleySubSignTex(alley) {
  const [c, x] = mk(256, 128);
  x.fillStyle = '#0f4c8a'; rr(x, 0, 0, 256, 128, 10); x.fill();
  x.strokeStyle = '#fff'; x.lineWidth = 4; rr(x, 7, 7, 242, 114, 7); x.stroke();
  x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.font = `700 60px ${SANS}`; x.fillText(alley, 128, 56);
  const n = (alley.match(/\d+/) || [''])[0];
  x.font = `700 24px ${LATIN}`; x.fillText(n ? `Aly. ${n}` : '', 128, 102);
  return toTex(c);
}
/** blue Taipei door-number plate: small full address on top, big number */
export function doorPlateTex(addrLine, num) {
  const [c, x] = mk(256, 160);
  x.fillStyle = '#1452a0'; rr(x, 0, 0, 256, 160, 10); x.fill();
  x.strokeStyle = '#ffffff'; x.lineWidth = 4; rr(x, 7, 7, 242, 146, 7); x.stroke();
  x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle';
  fit(x, addrLine, 220, 26, SANS, '700');
  x.fillText(addrLine, 128, 36);
  x.fillRect(22, 56, 212, 2);
  fit(x, `${num}號`, 220, 84, SANS, '900');
  x.fillText(`${num}號`, 128, 108);
  return toTex(c);
}
export function doorCoupletTex(seedN = 0) {
  const sets = [['平安', '出入平安'], ['福', '招財進寶'], ['春', '闔家平安']];
  const [a, b] = sets[seedN % sets.length];
  const [c, x] = mk(128, 128);
  x.fillStyle = '#d42a1e'; x.save(); x.translate(64, 64); x.rotate(Math.PI / 4); x.fillRect(-42, -42, 84, 84); x.restore();
  x.fillStyle = '#1b1208'; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.font = `900 ${a.length > 1 ? 34 : 60}px ${SERIF}`; x.fillText(a, 64, 66);
  return toTex(c);
}
export function mailboxTex() {
  return once('mailbox', () => {
    const [c, x] = mk(128, 128);
    x.fillStyle = '#c9c4b5'; x.fillRect(0, 0, 128, 128);
    for (let i = 0; i < 6; i++) { x.fillStyle = '#9a9586'; x.fillRect(8 + (i % 2) * 60, 8 + (i >> 1) * 40, 52, 32); x.fillStyle = '#222'; x.fillRect(16 + (i % 2) * 60, 14 + (i >> 1) * 40, 36, 3); }
    return toTex(c);
  });
}
export function noticePaperTex(seedN = 0) {
  const [c, x] = mk(128, 180);
  x.fillStyle = seedN % 2 ? '#f6f2e0' : '#fff7c8'; x.fillRect(0, 0, 128, 180);
  x.fillStyle = '#222'; x.textAlign = 'center';
  const t = [['出租', '套房 6000', '0912-xxx-xxx'], ['停車', '請勿', '擋住大門'], ['招租', '雅房', '近師大']][seedN % 3];
  x.font = `900 40px ${SANS}`; x.fillStyle = '#c8241b'; x.fillText(t[0], 64, 52);
  x.font = `700 22px ${SANS}`; x.fillStyle = '#222'; x.fillText(t[1], 64, 100); x.font = `500 15px ${LATIN}`; x.fillText(t[2], 64, 140);
  return toTex(c);
}

/* ================= classroom ================= */
export function whiteboardTex() {
  return once('wb', () => {
    const [c, x] = mk(1024, 400);
    x.fillStyle = '#fbfcfd'; x.fillRect(0, 0, 1024, 400);
    const g = x.createLinearGradient(0, 0, 1024, 400);
    g.addColorStop(0, 'rgba(200,210,220,0.15)'); g.addColorStop(0.5, 'rgba(255,255,255,0)'); g.addColorStop(1, 'rgba(200,210,220,0.2)');
    x.fillStyle = g; x.fillRect(0, 0, 1024, 400);
    x.fillStyle = '#1d4f9a'; x.font = `700 30px ${SANS}`; x.fillText('今天：地址', 40, 52);
    x.fillStyle = '#c8241b'; x.font = `500 22px ${LATIN}`; x.fillText('Today: addresses', 210, 52);
    const words = [['路', 'lù', 'road'], ['街', 'jiē', 'street'], ['巷', 'xiàng', 'lane'], ['弄', 'lòng', 'alley'], ['號', 'hào', 'number'], ['樓', 'lóu', 'floor']];
    words.forEach(([ch, py, en], i) => {
      const px = 70 + i * 155;
      x.fillStyle = '#c8241b'; x.font = `500 26px ${LATIN}`; x.textAlign = 'center'; x.fillText(py, px, 112);
      x.fillStyle = '#1a1a1a'; x.font = `500 96px ${SERIF}`; x.fillText(ch, px, 210);
      x.fillStyle = '#2a7a3a'; x.font = `500 22px ${LATIN}`; x.fillText(en, px, 250);
    });
    x.textAlign = 'left';
    x.fillStyle = '#1a1a1a'; x.font = `500 38px ${SANS}`;
    x.fillText('龍泉街 52巷 7號 3樓', 60, 330);
    x.strokeStyle = '#c8241b'; x.lineWidth = 3;
    x.beginPath(); x.ellipse(222, 318, 50, 30, 0, 0, 7); x.stroke();
    x.fillStyle = '#c8241b'; x.font = `500 22px ${LATIN}`; x.fillText('Lane 52 → No. 7 → 3F', 470, 330);
    x.fillStyle = '#c84020'; x.fillRect(880, 360, 80, 12); x.fillStyle = '#204080'; x.fillRect(790, 362, 80, 10);
    return toTex(c);
  });
}
export function monitorTex() {
  return once('monitor', () => {
    const [c, x] = mk(320, 200);
    const g = x.createLinearGradient(0, 0, 0, 200);
    g.addColorStop(0, '#e9f2fb'); g.addColorStop(1, '#cfe0f2');
    x.fillStyle = g; x.fillRect(0, 0, 320, 200);
    x.fillStyle = '#1d5788'; x.fillRect(0, 0, 320, 40);
    x.fillStyle = '#fff'; x.font = `700 20px ${SANS}`; x.fillText('城南華語檢定', 12, 27);
    x.fillStyle = '#1d5788'; x.font = `900 40px ${SANS}`; x.textAlign = 'center'; x.fillText('開始考試', 160, 112);
    x.fillStyle = '#ff8a1e'; rr(x, 100, 140, 120, 36, 8); x.fill();
    x.fillStyle = '#fff'; x.font = `700 18px ${LATIN}`; x.fillText('START', 160, 165);
    return toTex(c);
  });
}
export function exitSignTex() {
  return once('exit', () => {
    const [c, x] = mk(256, 96);
    x.fillStyle = '#1aa04a'; x.fillRect(0, 0, 256, 96);
    x.fillStyle = '#fff'; x.font = `900 52px ${SANS}`; x.textBaseline = 'middle'; x.fillText('出口', 110, 50);
    // running figure
    x.beginPath(); x.arc(60, 24, 9, 0, 7); x.fill();
    x.lineWidth = 9; x.strokeStyle = '#fff'; x.lineCap = 'round';
    x.beginPath(); x.moveTo(55, 36); x.lineTo(48, 62); x.lineTo(30, 80); x.moveTo(48, 62); x.lineTo(68, 76); x.lineTo(72, 90);
    x.moveTo(54, 42); x.lineTo(76, 52); x.moveTo(54, 42); x.lineTo(36, 48); x.stroke();
    return toTex(c);
  });
}
export function charPosterTex() {
  return once('charPoster', () => {
    const [c, x] = mk(512, 256);
    x.fillStyle = '#fff6dd'; x.fillRect(0, 0, 512, 256);
    x.fillStyle = '#1d5788'; x.fillRect(0, 0, 512, 40);
    x.fillStyle = '#fff'; x.font = `700 24px ${SANS}`; x.fillText('數字 Numbers', 14, 28);
    const nums = '一二三四五六七八九十';
    for (let i = 0; i < 10; i++) {
      x.fillStyle = '#222'; x.font = `500 50px ${SERIF}`; x.textAlign = 'center';
      x.fillText(nums[i], 52 + (i % 5) * 102, 112 + Math.floor(i / 5) * 96);
      x.fillStyle = '#c8241b'; x.font = `700 20px ${LATIN}`; x.fillText(String(i + 1), 52 + (i % 5) * 102, 140 + Math.floor(i / 5) * 96);
    }
    return toTex(c);
  });
}
export function mapPosterTex() {
  return once('mapPoster', () => {
    const [c, x] = mk(384, 256);
    x.fillStyle = '#eef2e6'; x.fillRect(0, 0, 384, 256);
    x.strokeStyle = '#ffffff'; x.lineWidth = 14;
    for (const [a, b2, cc, d] of [[0, 70, 384, 90], [0, 190, 384, 170], [110, 0, 130, 256], [270, 0, 250, 256]]) { x.beginPath(); x.moveTo(a, b2); x.lineTo(cc, d); x.stroke(); }
    x.strokeStyle = '#d8d0b8'; x.lineWidth = 5;
    for (const [a, b2, cc, d] of [[130, 130, 250, 130], [40, 90, 40, 190], [320, 90, 320, 170]]) { x.beginPath(); x.moveTo(a, b2); x.lineTo(cc, d); x.stroke(); }
    x.fillStyle = '#333'; x.font = `700 16px ${SANS}`;
    x.fillText('師大路', 132, 30); x.fillText('龍泉街', 272, 30); x.fillText('和平東路一段', 150, 66); x.fillText('泰順街', 20, 220);
    x.fillStyle = '#d8231b'; x.beginPath(); x.arc(190, 130, 8, 0, 7); x.fill();
    x.fillStyle = '#1d5788'; x.font = `900 18px ${SANS}`; x.fillText('師大附近', 16, 246);
    return toTex(c);
  });
}
