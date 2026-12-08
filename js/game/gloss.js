// Taipei Order — glossed Chinese text (Seg → spans), seen/lookup counting, gloss card with peek.
// DOM-only rendering: every piece of data goes in via textContent / createElement. No innerHTML.

import { seg as mkSeg } from './pinyin.js';

const HAN_RE = /[㐀-鿿豈-﫿]/;
export const isHan = c => HAN_RE.test(c);

// ---------- DOM helpers (shared by all game modules) ----------
export function h(tag, attrs, ...kids) {
  const el = document.createElement(tag);
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k === 'text') el.textContent = v;
      else if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
      else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? '' : String(v));
    }
  }
  for (const k of kids.flat(Infinity)) {
    if (k == null || k === false) continue;
    el.appendChild(typeof k === 'string' || typeof k === 'number' ? document.createTextNode(String(k)) : k);
  }
  return el;
}
const SVG_NS = 'http://www.w3.org/2000/svg';
export function svg(tag, attrs, ...kids) {
  const el = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs || {})) if (v != null) el.setAttribute(k, String(v));
  for (const k of kids.flat()) if (k) el.appendChild(k);
  return el;
}

// ---------- UI glossary (labels the game itself prints) ----------
// word: [numbered pinyin, English, per-char English]
const UI = {
  '飯到了': ['fan4 dao4 le5', 'Fan Dao Le — "the food\'s here!" (delivery app)', ['rice, meal', 'arrive', '(particle: it happened)']],
  '地圖': ['di4 tu2', 'map', ['ground, place', 'picture']],
  '錢包': ['qian2 bao1', 'wallet', ['money', 'bag']],
  '漢字': ['han4 zi4', 'Chinese characters', ['Han (Chinese)', 'character']],
  '執照': ['zhi2 zhao4', 'license', ['hold', 'certificate']],
  '購物': ['gou4 wu4', 'shopping', ['buy', 'thing']],
  '設定': ['she4 ding4', 'settings', ['set up', 'fix']],
  '出發': ['chu1 fa1', 'set off, go', ['go out', 'send out']],
  '接單': ['jie1 dan1', 'accept the order', ['receive', 'slip, order']],
  '訂單': ['ding4 dan1', 'order', ['to order', 'slip, list']],
  '新訂單': ['xin1 ding4 dan1', 'new orders', ['new', 'to order', 'slip, list']],
  '取餐': ['qu3 can1', 'pick up the food', ['take', 'meal']],
  '送餐': ['song4 can1', 'deliver the food', ['deliver', 'meal']],
  '送達': ['song4 da2', 'delivered', ['deliver', 'reach']],
  '不是這裡': ['bu4 shi4 zhe4 li3', 'not here', ['not', 'is', 'this', 'inside, place']],
  '地下室': ['di4 xia4 shi4', 'basement', ['ground', 'below', 'room']],
  '放門口': ['fang4 men2 kou3', 'leave it at the door', ['put', 'door', 'opening']],
  '打電話': ['da3 dian4 hua4', 'make a phone call', ['hit; make (a call)', 'electric', 'speech']],
  '按電鈴': ['an4 dian4 ling2', 'ring the doorbell', ['press', 'electric', 'bell']],
  '交給管理員': ['jiao1 gei3 guan3 li3 yuan2', 'give it to the building guard', ['hand over', 'give', 'manage', 'manage', 'staff member']],
  '交給客人': ['jiao1 gei3 ke4 ren2', 'hand it to the customer', ['hand over', 'give', 'guest', 'person']],
  '小費': ['xiao3 fei4', 'tip', ['small', 'fee']],
  '基本': ['ji1 ben3', 'base, basic', ['foundation', 'root']],
  '收入': ['shou1 ru4', 'income', ['receive', 'enter']],
  '評分': ['ping2 fen1', 'rating', ['judge', 'points']],
  '考試': ['kao3 shi4', 'test, exam', ['test', 'try']],
  '通過': ['tong1 guo4', 'pass', ['go through', 'pass']],
  '已通過': ['yi3 tong1 guo4', 'passed', ['already', 'go through', 'pass']],
  '沒通過': ['mei2 tong1 guo4', 'did not pass', ['not (have)', 'go through', 'pass']],
  '練習': ['lian4 xi2', 'practice', ['drill', 'practice']],
  '偷看': ['tou1 kan4', 'peek', ['secretly', 'look']],
  '新手': ['xin1 shou3', 'rookie', ['new', 'hand']],
  '銅牌': ['tong2 pai2', 'bronze', ['copper', 'plate, badge']],
  '銀牌': ['yin2 pai2', 'silver', ['silver', 'plate, badge']],
  '金牌': ['jin1 pai2', 'gold', ['gold', 'plate, badge']],
  '鑽石': ['zuan4 shi2', 'diamond', ['drill; diamond', 'stone']],
  '城南華語中心': ['cheng2 nan2 hua2 yu3 zhong1 xin1', 'Chengnan Mandarin Center (fictional)', ['city', 'south', 'Chinese', 'language', 'middle', 'heart']],
  '回家': ['hui2 jia1', 'go home', ['return', 'home']],
  '睡覺': ['shui4 jiao4', 'sleep', ['sleep', 'sleep (n.)']],
  '房租': ['fang2 zu1', 'rent', ['house, room', 'rent']],
  '交通工具': ['jiao1 tong1 gong1 ju4', 'vehicles', ['cross', 'go through', 'work', 'tool']],
  '家具': ['jia1 ju4', 'furniture', ['home', 'tool']],
  '買': ['mai3', 'buy', ['buy']],
  '已擁有': ['yi3 yong1 you3', 'owned', ['already', 'hold', 'have']],
  '使用中': ['shi3 yong4 zhong1', 'in use', ['use', 'use', 'middle (-ing)']],
  '使用': ['shi3 yong4', 'use', ['use', 'use']],
  '餐廳': ['can1 ting1', 'restaurant', ['meal', 'hall']],
  '地址': ['di4 zhi3', 'address', ['place', 'location']],
  '備註': ['bei4 zhu4', 'note', ['prepare', 'annotate']],
  '客人': ['ke4 ren2', 'customer', ['guest', 'person']],
  '喂': ['wei2', 'hello? (on the phone / intercom)', ['hello?']],
  '謝謝': ['xie4 xie5', 'thank you', ['thank', 'thank']],
  '外送員': ['wai4 song4 yuan2', 'delivery rider', ['outside', 'deliver', 'staff member']],
  '拿錯了': ['na2 cuo4 le5', 'wrong one!', ['take', 'wrong', '(particle)']],
  '對了': ['dui4 le5', 'that\'s right!', ['correct', '(particle)']],
  '櫃台': ['gui4 tai2', 'counter', ['cabinet', 'stand']],
  '你': ['ni3', 'you', ['you']],
  '剛': ['gang1', 'just (now)', ['just']],
  '搬到': ['ban1 dao4', 'move to', ['move', 'arrive']],
  '台北': ['tai2 bei3', 'Taipei', ['platform; Taiwan', 'north']],
  '很': ['hen3', 'very', ['very']],
  '貴': ['gui4', 'expensive', ['expensive']],
  '空': ['kong1', 'empty', ['empty']],
  '找到': ['zhao3 dao4', 'found', ['look for', 'arrive']],
  '一份': ['yi1 fen4', 'a (job / portion)', ['one', 'portion']],
  '工作': ['gong1 zuo4', 'job, work', ['work', 'do']],
  '看懂': ['kan4 dong3', 'read and understand', ['look', 'understand']],
  '中文': ['zhong1 wen2', 'Chinese', ['middle', 'writing']],
  '就': ['jiu4', 'then', ['then']],
  '能': ['neng2', 'can', ['able']],
  '賺錢': ['zhuan4 qian2', 'earn money', ['earn', 'money']],
  '開始': ['kai1 shi3', 'start', ['open', 'begin']],
  '繼續': ['ji4 xu4', 'continue', ['continue', 'continue']],
  '好': ['hao3', 'OK, good', ['good']],
  '研究': ['yan2 jiu4', 'research', ['grind; study', 'investigate']],
  '同意': ['tong2 yi4', 'agree', ['same', 'idea']],
  '不用了': ['bu4 yong4 le5', 'no thanks', ['not', 'use', '(particle)']],
  '今天': ['jin1 tian1', 'today', ['now', 'day']],
  '辛苦了': ['xin1 ku3 le5', 'good work (you\'ve worked hard)', ['toil', 'bitter', '(particle)']],
  '不夠': ['bu4 gou4', 'not enough', ['not', 'enough']],
  '錢': ['qian2', 'money', ['money']],
  '等級': ['deng3 ji2', 'level', ['rank', 'grade']],
  '讀音': ['du2 yin1', 'pronunciation', ['read', 'sound']],
  '意思': ['yi4 si5', 'meaning', ['idea', 'think']],
  '拼音': ['pin1 yin1', 'pinyin', ['spell', 'sound']],
  '注音': ['zhu4 yin1', 'Zhuyin (Bopomofo)', ['annotate', 'sound']],
  '聲調': ['sheng1 diao4', 'tones', ['sound', 'tone']],
  '顏色': ['yan2 se4', 'color', ['face; color', 'color']],
  '資料': ['zi1 liao4', 'data', ['resources', 'material']],
  '匯出': ['hui4 chu1', 'export', ['gather', 'out']],
  '重新開始': ['chong2 xin1 kai1 shi3', 'start over', ['again', 'new', 'open', 'begin']],
  '刪除': ['shan1 chu2', 'delete', ['delete', 'remove']],
  '目的地': ['mu4 di4 di4', 'destination', ['eye; goal', 'target', 'place']],
  '你在這裡': ['ni3 zai4 zhe4 li3', 'you are here', ['you', 'at', 'this', 'place']],
  '樓層': ['lou2 ceng2', 'floor', ['floor', 'layer']],
  '對講機': ['dui4 jiang3 ji1', 'intercom', ['facing', 'speak', 'machine']],
  '星': ['xing1', 'star', ['star']],
  '速度': ['su4 du4', 'speed', ['fast', 'degree']],
  '夜間獎金': ['ye4 jian1 jiang3 jin1', 'night bonus', ['night', 'period', 'award', 'gold, money']],
  '完成': ['wan2 cheng2', 'complete', ['finish', 'become']],
  '進度': ['jin4 du4', 'progress', ['advance', 'degree']],
  '看過': ['kan4 guo4', 'seen', ['look', '(have done)']],
  '跳過': ['tiao4 guo4', 'skip', ['jump', 'pass']],
  '下一題': ['xia4 yi1 ti2', 'next question', ['next', 'one', 'question']],
  '結果': ['jie2 guo3', 'result', ['tie, end', 'fruit']],
  '分數': ['fen1 shu4', 'score', ['points', 'number']],
  '報名費': ['bao4 ming2 fei4', 'registration fee', ['report', 'name', 'fee']],
  '第': ['di4', '(ordinal prefix: No. …)', ['(ordinal)']],
  '天': ['tian1', 'day', ['day']],
  '鎖定': ['suo3 ding4', 'locked', ['lock', 'fix']],
  '升級': ['sheng1 ji2', 'level up', ['rise', 'grade']],
  '換': ['huan4', 'change, switch', ['exchange']],
  '換一批': ['huan4 yi1 pi1', 'new batch', ['exchange', 'one', 'batch']],
  '樓': ['lou2', 'floor, storey', ['floor']],
  '號': ['hao4', 'number', ['number']],
  '倍': ['bei4', 'times (×)', ['times']],
  '錯誤': ['cuo4 wu4', 'mistakes', ['wrong', 'error']],
  '總共': ['zong3 gong4', 'total', ['total', 'together']],
  '請選': ['qing3 xuan3', 'please choose', ['please', 'choose']],
  '哪一個': ['na3 yi1 ge4', 'which one', ['which', 'one', '(measure word)']],
  '幾樓': ['ji3 lou2', 'which floor?', ['how many', 'floor']],
  '幾號': ['ji3 hao4', 'which number?', ['how many', 'number']],
  '下次再來': ['xia4 ci4 zai4 lai2', 'come back next time', ['next', 'time', 'again', 'come']],
  '去': ['qu4', 'go to', ['go']],
  '回到': ['hui2 dao4', 'back to', ['return', 'arrive']],
  '沒有': ['mei2 you3', 'none, don\'t have', ['not', 'have']],
  '等一下': ['deng3 yi1 xia4', 'wait a moment', ['wait', 'one', 'down; time']],
  '晚安': ['wan3 an1', 'good night', ['evening', 'peace']],
  '早安': ['zao3 an1', 'good morning', ['early', 'peace']],
  '恭喜': ['gong1 xi3', 'congratulations', ['respectful', 'happy']],
  '再試一次': ['zai4 shi4 yi1 ci4', 'try again', ['again', 'try', 'one', 'time']],
  '待會見': ['dai1 hui4 jian4', 'see you soon', ['stay', 'a while', 'see']],
  '在線上': ['zai4 xian4 shang4', 'online', ['at', 'line', 'on']],
  '今日': ['jin1 ri4', 'today', ['now', 'day']],
  '現在': ['xian4 zai4', 'now', ['present', 'at']],
  '媽': ['ma1', 'mom', ['mom']],
  '麻': ['ma2', 'hemp; numb', ['hemp; numb']],
  '馬': ['ma3', 'horse', ['horse']],
  '罵': ['ma4', 'scold', ['scold']],
  '不是我喔': ['bu4 shi4 wo3 o5', 'it\'s not me!', ['not', 'is', 'I, me', '(particle)']],
  '來了': ['lai2 le5', 'coming!', ['come', '(particle)']],
  '街上': ['jie1 shang4', 'out on the street', ['street', 'on']],
  '離開': ['li2 kai1', 'leave', ['leave', 'open']],
  '不是這家': ['bu4 shi4 zhe4 jia1', 'not this shop', ['not', 'is', 'this', 'home; (measure word for shops)']],
  '外送': ['wai4 song4', 'delivery', ['outside', 'deliver']],
  '你的訂單': ['ni3 de5 ding4 dan1', 'your order', ['you', '(possessive)', 'to order', 'slip, list']],
  '拿這袋': ['na2 zhe4 dai4', 'take this bag', ['take', 'this', 'bag']],
  '研究同意': ['yan2 jiu4 tong2 yi4', 'research consent', ['grind; study', 'investigate', 'same', 'idea']],
  '故事': ['gu4 shi4', 'story', ['old', 'matter']],
  '房間': ['fang2 jian1', 'room', ['house', 'space']],
  '取消': ['qu3 xiao1', 'cancel', ['take', 'disappear']],
  '確定': ['que4 ding4', 'confirm', ['certain', 'fix']],
};

// ---------- configuration ----------
let dict = {};        // char → {py, zy, tone, en}
let words = {};       // chars.json "words": word → Seg
let charTier = {};    // char → tier id
let hooks = {};
let getSettings = () => ({ reading: 'py', ruby: true, tones: true });
const uiCache = new Map();

export function configure(opts) {
  if (opts.chars) {
    dict = opts.chars.chars || {};
    words = opts.chars.words || {};
    charTier = {};
    for (const t of opts.chars.tiers || []) for (const c of t.chars || []) if (charTier[c] == null) charTier[c] = t.id;
  }
  if (opts.hooks) hooks = opts.hooks;
  if (opts.settings) getSettings = opts.settings;
  uiCache.clear();
}
export const tierOf = c => charTier[c];
export const dictEntry = c => dict[c];

/** Seg for a UI word (from the UI glossary, else built from chars.json). */
export function S(w, en) {
  const key = w + '|' + (en || '');
  if (uiCache.has(key)) return uiCache.get(key);
  let s;
  const wd = words[w];
  if (wd && wd.w === w && (wd.py || wd.zy)) {
    s = { ...wd, en: en || wd.en, chars: Array.isArray(wd.chars) ? wd.chars : undefined };
  } else if (UI[w]) {
    const [py, e, ce] = UI[w];
    s = mkSeg(w, py, en || e, ce);
    // prefer chars.json per-char meanings where present (consistent with data)
    s.chars.forEach(c => { const d = dict[c.c]; if (d && d.en && !c.en) c.en = d.en; });
  } else {
    const chars = [...w].map(c => {
      const d = dict[c];
      return d ? { c, py: d.py, zy: d.zy, tone: d.tone || 0, en: d.en } : { c };
    });
    const han = chars.filter(c => isHan(c.c));
    s = {
      w,
      py: han.map(c => c.py || '').join(han.length > 2 ? ' ' : ''),
      zy: han.map(c => c.zy || '').join(' '),
      en: en || (han.length === 1 ? han[0].en : undefined),
      chars: han.length ? chars.filter(c => isHan(c.c)) : undefined,
    };
    if (!han.length) s = { w, en };
  }
  uiCache.set(key, s);
  return s;
}
/** Plain (non-Chinese) seg. */
export const P = (w, en) => ({ w: String(w), en });
/** Arabic number + Chinese unit, e.g. N(7,'號') */
export function NU(n, unit, en) { const u = S(unit); return { w: `${n}${unit}`, py: `${n} ${u.py}`, zy: `${n} ${u.zy}`, en: en || `${n} ${u.en || ''}`.trim(), chars: u.chars }; }

const NUM_ZH = ['零', '一', '兩', '三', '四', '五', '六', '七', '八', '九', '十'];
/** Chinese numeral (≤ 99) + measure word, e.g. ZN(2,'杯') → 兩杯 */
export function ZN(n, measure, en) {
  let w;
  if (n <= 10) w = NUM_ZH[n];
  else if (n < 20) w = '十' + (n % 10 ? NUM_ZH[n % 10].replace('兩', '二') : '');
  else w = NUM_ZH[Math.floor(n / 10)].replace('兩', '二') + '十' + (n % 10 ? NUM_ZH[n % 10].replace('兩', '二') : '');
  const s = S(w + (measure || ''));
  return { ...s, en: en || `${n} ${measure ? '(' + (S(measure).en || measure) + ')' : ''}`.trim() };
}

/** Chinese numeral for 0-9999 (e.g. 85 → 八十五, 105 → 一百零五, 120 → 一百二十, 15 → 十五) */
export function zhNumber(n) {
  n = Math.max(0, Math.floor(n));
  if (n === 0) return '零';
  const D = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  let out = '';
  const th = Math.floor(n / 1000), hu = Math.floor(n / 100) % 10, te = Math.floor(n / 10) % 10, on = n % 10;
  if (th) out += (th === 2 ? '兩' : D[th]) + '千';
  if (hu) out += (hu === 2 ? '兩' : D[hu]) + '百';
  else if (th && (te || on)) out += '零';
  if (te) { out += (te === 1 && !th && !hu ? '' : D[te]) + '十'; }
  else if (hu && on) out += '零';
  if (on) out += D[on];
  return out;
}
/** Seg for a money amount written in Chinese, e.g. MONEY(85) → 八十五元 ("NT$85") */
export function MONEY(n) { const s = S(zhNumber(n) + '元'); return { ...s, en: `NT$${Math.round(n)}` }; }

export const segsText = segs => (segs || []).map(s => (s && s.w) || '').join('');
export function asSegs(x) {
  if (!x) return [];
  if (Array.isArray(x)) return x.filter(s => s && typeof s.w === 'string');
  if (typeof x === 'object' && typeof x.w === 'string') return [x];
  if (typeof x === 'string') return [S(x)];
  return [];
}

// ---------- per-char info of a seg ----------
function toneFromZy(z) {
  if (!z) return 0;
  if (z.startsWith('˙')) return 5;
  if (z.includes('ˊ')) return 2;
  if (z.includes('ˇ')) return 3;
  if (z.includes('ˋ')) return 4;
  return 1;
}
export function charInfos(seg) {
  const list = Array.isArray(seg.chars) ? seg.chars : [];
  let p = 0;
  return [...(seg.w || '')].map(ch => {
    if (!isHan(ch)) return { c: ch, han: false };
    let info = null;
    for (let i = p; i < list.length; i++) if (list[i] && list[i].c === ch) { info = list[i]; p = i + 1; break; }
    const d = dict[ch] || {};
    const py = (info && info.py) || d.py || '';
    const zy = (info && info.zy) || d.zy || '';
    return { c: ch, han: true, py, zy, en: (info && info.en) || d.en || '', tone: (info && info.tone) || d.tone || toneFromZy(zy) || 0 };
  });
}

// ---------- rendering ----------
const segOf = new WeakMap();
const ctxOf = new WeakMap();
const seenKeys = new Set();
let viewSeq = 0;
/** Returns a fresh view token: use it in ctx strings for screens opened anew (so a reopened screen counts again). */
export const newView = (name) => `${name}#${++viewSeq}`;

const isPassed = c => !!(hooks.isPassed && hooks.isPassed(c));
function readingOf(obj, mode) {
  if (mode === 'zy') return obj.zy || obj.py || '';
  if (mode === 'py') return obj.py || obj.zy || '';
  return '';
}

/**
 * Render segs to a fragment.
 * opts: ctx (string, for seen counting + logs), count (default true), focusable (default true),
 *       bare (no readings, no tone colors, no lookups — used for test prompts), ruby (override setting)
 */
export function render(segs, opts = {}) {
  const st = getSettings();
  const frag = document.createDocumentFragment();
  const ctx = opts.ctx || 'ui';
  const count = opts.count !== false;
  const bare = !!opts.bare;
  const ruby = !bare && (opts.ruby != null ? opts.ruby : st.ruby) && st.reading !== 'off';
  const tones = !bare && st.tones;
  for (const s of asSegs(segs)) {
    const infos = charInfos(s);
    const hasHan = infos.some(i => i.han);
    if (!hasHan) { frag.appendChild(h('span', { class: 'tg-plain', title: s.en || null }, s.w)); continue; }
    if (count) for (const i of infos) if (i.han) markSeen(i.c, ctx);
    if (bare) { frag.appendChild(h('span', { class: 'tg-bare', lang: 'zh-Hant-TW' }, s.w)); continue; }
    const anyPassed = infos.some(i => i.han && isPassed(i.c));
    const el = h('span', {
      class: 'tg-w' + (ruby ? ' tg-ruby' : ''),
      lang: 'zh-Hant-TW',
      tabindex: opts.focusable === false ? null : '0',
      'aria-label': anyPassed ? s.w : `${s.w}${s.py ? ', ' + s.py : ''}${s.en ? ', ' + s.en : ''}`,
    });
    segOf.set(el, s); ctxOf.set(el, ctx);
    for (const i of infos) {
      if (!i.han) { el.appendChild(h('span', { class: 'tg-nc' }, i.c)); continue; }
      const passed = isPassed(i.c);
      const cls = 'tg-c' + (passed ? ' tg-passed' : (tones && i.tone ? ` tg-t${i.tone}` : ''));
      if (ruby) {
        const r = passed ? ' ' : readingOf(i, st.reading);
        el.appendChild(h('ruby', { class: cls }, i.c, h('rt', { 'aria-hidden': 'true' }, r || ' ')));
      } else el.appendChild(h('span', { class: cls }, i.c));
    }
    frag.appendChild(el);
  }
  return frag;
}
/** Convenience: element wrapping render() */
export function G(tag, cls, segs, opts) { return h(tag, { class: cls }, render(segs, opts)); }

function markSeen(c, ctx) {
  const k = ctx + '|' + c;
  if (seenKeys.has(k)) return;
  seenKeys.add(k);
  if (hooks.onSeen) hooks.onSeen(c, ctx);
}

// ---------- gloss card ----------
let card = null;
let pinned = false;
let cardFor = null;
let hideTimer = 0;
let lastPointer = 'mouse';
let downOn = null;
const peeked = new Set(); // chars revealed during the current card view

function ensureCard() {
  if (card) return card;
  card = h('div', { class: 'tg-card', id: 'tg-card', role: 'tooltip', hidden: true });
  card.addEventListener('pointerenter', () => clearTimeout(hideTimer));
  card.addEventListener('pointerleave', e => { if (e.pointerType !== 'touch') scheduleHide(); });
  document.body.appendChild(card);
  return card;
}

export function showCard(wordEl) {
  const s = segOf.get(wordEl);
  if (!s) return;
  ensureCard();
  clearTimeout(hideTimer);
  if (cardFor === wordEl && !card.hidden) return;
  pinned = false;
  cardFor = wordEl;
  peeked.clear();
  const ctx = ctxOf.get(wordEl) || 'ui';
  for (const i of charInfos(s)) if (i.han && hooks.onLookup) hooks.onLookup(i.c, s.w, ctx);
  fillCard(s);
  card.hidden = false;
  positionCard(wordEl);
}

function fillCard(s) {
  const st = getSettings();
  const mode = st.reading === 'off' ? 'py' : st.reading; // card always shows a reading for non-passed chars
  card.textContent = '';
  const infos = charInfos(s).filter(i => i.han);
  const hidden = infos.filter(i => isPassed(i.c) && !peeked.has(i.c));
  const big = h('div', { class: 'tg-card-word', lang: 'zh-Hant-TW' });
  for (const i of charInfos(s)) big.appendChild(h('span', { class: !i.han ? null : (isPassed(i.c) && !peeked.has(i.c)) ? 'tg-passed' : (st.tones && i.tone ? `tg-t${i.tone}` : null) }, i.c));
  card.appendChild(big);
  if (!hidden.length) {
    const r = readingOf(s, mode) || infos.map(i => readingOf(i, mode)).join(' ');
    if (r) card.appendChild(h('div', { class: 'tg-card-read' }, r));
    if (s.en) card.appendChild(h('div', { class: 'tg-card-en' }, s.en));
  } else {
    card.appendChild(h('div', { class: 'tg-card-lock' }, h('span', { class: 'tg-lock-ic', 'aria-hidden': 'true' }), '已通過 passed — reading hidden'));
  }
  const showRow = infos.length > 1 || hidden.length || (infos[0] && infos[0].en && infos[0].en !== s.en);
  if (showRow) {
    const row = h('div', { class: 'tg-card-chars' });
    for (const i of infos) {
      const locked = isPassed(i.c) && !peeked.has(i.c);
      const box = h('div', { class: 'tg-card-ch' + (locked ? ' is-locked' : '') },
        h('span', { class: 'tg-card-c' + (!locked && st.tones && i.tone ? ` tg-t${i.tone}` : ''), lang: 'zh-Hant-TW' }, i.c));
      if (locked) {
        const money = hooks.money ? hooks.money() : 0;
        const cost = hooks.peekCost || 5;
        const b = h('button', { type: 'button', class: 'tg-peek', disabled: money < cost ? true : null,
          title: money < cost ? 'Not enough money' : `Reveal reading and meaning (NT$${cost})`,
          onclick: (e) => { e.stopPropagation(); doPeek(i.c, s); } }, `偷看 Peek NT$${cost}`);
        box.appendChild(b);
      } else {
        const r = readingOf(i, mode);
        if (r) box.appendChild(h('span', { class: 'tg-card-cr' }, r));
        if (i.en) box.appendChild(h('span', { class: 'tg-card-ce' }, i.en));
      }
      const t = charTier[i.c];
      if (t != null) box.appendChild(h('span', { class: 'tg-card-tier' }, `T${t}`));
      row.appendChild(box);
    }
    card.appendChild(row);
  }
}

function doPeek(c, s) {
  if (!hooks.onPeek) return;
  lastPeekAt = performance.now();
  const ok = hooks.onPeek(c, cardFor ? ctxOf.get(cardFor) : 'ui');
  if (!ok) return;
  lastPeekAt = performance.now();
  pinned = true; // keep the revealed card open until the player moves on
  peeked.add(c);
  fillCard(s);
  if (cardFor) positionCard(cardFor);
}

function positionCard(el) {
  const r = el.getBoundingClientRect();
  card.style.left = '0px'; card.style.top = '0px';
  const tw = card.offsetWidth, th = card.offsetHeight;
  const vw = window.innerWidth, vh = window.innerHeight;
  let x = Math.max(8, Math.min(vw - tw - 8, r.left + r.width / 2 - tw / 2));
  let y = r.bottom + 8;
  if (y + th > vh - 8) y = r.top - th - 8;
  if (y < 8) y = 8;
  card.style.left = `${Math.round(x)}px`;
  card.style.top = `${Math.round(y)}px`;
}
export const cardOpen = () => !!(card && !card.hidden);
let lastPeekAt = 0;
export const peekedRecently = () => performance.now() - lastPeekAt < 800;
export function hideCard() {
  clearTimeout(hideTimer);
  cardFor = null;
  pinned = false;
  peeked.clear();
  if (card) card.hidden = true;
}
function scheduleHide() { if (pinned) return; clearTimeout(hideTimer); hideTimer = setTimeout(hideCard, 220); }

let wired = false;
export function wire() {
  if (wired) return;
  wired = true;
  document.addEventListener('pointerdown', e => {
    lastPointer = e.pointerType || 'mouse';
    downOn = card && !card.hidden ? cardFor : null;
    if (card && !card.hidden && !card.contains(e.target) && !(e.target.closest && e.target.closest('.tg-w'))) hideCard();
  }, true);
  // mouse: a short hover intent delay so sweeping the pointer across text doesn't log lookups
  let overTimer = 0;
  document.addEventListener('pointerover', e => {
    if (e.pointerType === 'touch') return;
    const w = e.target.closest && e.target.closest('.tg-w');
    clearTimeout(overTimer);
    if (w) {
      if (cardFor && !card.hidden) showCard(w);
      else overTimer = setTimeout(() => { if (w.isConnected && w.matches(':hover')) showCard(w); }, 180);
    }
  });
  document.addEventListener('pointerout', e => {
    if (e.pointerType === 'touch') return;
    const w = e.target.closest && e.target.closest('.tg-w');
    if (w && !(e.relatedTarget && w.contains(e.relatedTarget))) clearTimeout(overTimer);
    if (w && !(e.relatedTarget && (w.contains(e.relatedTarget) || (card && card.contains(e.relatedTarget))))) scheduleHide();
  });
  document.addEventListener('focusin', e => {
    const t = e.target;
    if (t.classList && t.classList.contains('tg-w')) showCard(t);
  });
  // touch: first tap on a word shows its card (and swallows the click unless the word sits in a button); second tap passes through
  document.addEventListener('click', e => {
    const w = e.target.closest && e.target.closest('.tg-w');
    if (!w || lastPointer !== 'touch') return;
    // words inside buttons: a tap always presses the button (buttons carry English labels too)
    if (w.closest('button, label, a')) return;
    if (downOn === w) { hideCard(); return; }
    showCard(w);
    e.preventDefault(); e.stopPropagation();
  }, true);
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && card && !card.hidden) { hideCard(); e.stopPropagation(); }
  }, true);
  window.addEventListener('resize', () => { if (cardFor && cardFor.isConnected && card && !card.hidden) positionCard(cardFor); });
  document.addEventListener('scroll', e => { if (cardFor && e.target && e.target.contains && e.target.contains(cardFor)) hideCard(); }, true);
}
