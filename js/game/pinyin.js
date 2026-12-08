// Taipei Order — pinyin helpers (pure, DOM-free).
// Numbered pinyin ("fan4 dao4 le5") → tone-marked pinyin + 注音, and Seg builders for UI labels.

const INITIALS = ['zh', 'ch', 'sh', 'b', 'p', 'm', 'f', 'd', 't', 'n', 'l', 'g', 'k', 'h', 'j', 'q', 'x', 'r', 'z', 'c', 's'];
const ZY_INIT = { b: 'ㄅ', p: 'ㄆ', m: 'ㄇ', f: 'ㄈ', d: 'ㄉ', t: 'ㄊ', n: 'ㄋ', l: 'ㄌ', g: 'ㄍ', k: 'ㄎ', h: 'ㄏ', j: 'ㄐ', q: 'ㄑ', x: 'ㄒ', zh: 'ㄓ', ch: 'ㄔ', sh: 'ㄕ', r: 'ㄖ', z: 'ㄗ', c: 'ㄘ', s: 'ㄙ' };
const ZY_FINAL = {
  a: 'ㄚ', o: 'ㄛ', e: 'ㄜ', 'ê': 'ㄝ', ai: 'ㄞ', ei: 'ㄟ', ao: 'ㄠ', ou: 'ㄡ', an: 'ㄢ', en: 'ㄣ', ang: 'ㄤ', eng: 'ㄥ', er: 'ㄦ',
  i: 'ㄧ', ia: 'ㄧㄚ', ie: 'ㄧㄝ', iao: 'ㄧㄠ', iou: 'ㄧㄡ', ian: 'ㄧㄢ', in: 'ㄧㄣ', iang: 'ㄧㄤ', ing: 'ㄧㄥ', io: 'ㄧㄛ',
  u: 'ㄨ', ua: 'ㄨㄚ', uo: 'ㄨㄛ', uai: 'ㄨㄞ', uei: 'ㄨㄟ', uan: 'ㄨㄢ', uen: 'ㄨㄣ', uang: 'ㄨㄤ', ong: 'ㄨㄥ', ueng: 'ㄨㄥ',
  'ü': 'ㄩ', 'üe': 'ㄩㄝ', 'üan': 'ㄩㄢ', 'ün': 'ㄩㄣ', iong: 'ㄩㄥ',
};
const Y_W = {
  yi: 'i', ya: 'ia', ye: 'ie', yao: 'iao', you: 'iou', yan: 'ian', yin: 'in', yang: 'iang', ying: 'ing', yong: 'iong', yo: 'io',
  yu: 'ü', yue: 'üe', yuan: 'üan', yun: 'ün',
  wu: 'u', wa: 'ua', wo: 'uo', wai: 'uai', wei: 'uei', wan: 'uan', wen: 'uen', wang: 'uang', weng: 'ueng',
};
const TONE_ZY = { 1: '', 2: 'ˊ', 3: 'ˇ', 4: 'ˋ', 5: '' };
const MARKS = { a: 'āáǎà', e: 'ēéěè', i: 'īíǐì', o: 'ōóǒò', u: 'ūúǔù', 'ü': 'ǖǘǚǜ' };

function split(numbered) {
  const m = /^([a-züv:]+)([1-5]?)$/i.exec(String(numbered).trim().toLowerCase());
  if (!m) return null;
  return { base: m[1].replace(/v|u:/g, 'ü'), tone: Number(m[2] || 5) };
}

export function syllableZy(numbered) {
  const s = split(numbered);
  if (!s) return '';
  let { base } = s;
  let ini = '';
  let fin;
  if (Y_W[base]) fin = Y_W[base];
  else {
    for (const i of INITIALS) if (base.startsWith(i)) { ini = i; break; }
    fin = base.slice(ini.length);
    if ('jqx'.includes(ini) && fin.startsWith('u')) fin = 'ü' + fin.slice(1);
    if (fin === 'iu') fin = 'iou';
    else if (fin === 'ui') fin = 'uei';
    else if (fin === 'un') fin = ini && 'jqx'.includes(ini) ? 'ün' : 'uen';
  }
  let zy = ini ? ZY_INIT[ini] : '';
  if (!(fin === 'i' && ['zh', 'ch', 'sh', 'r', 'z', 'c', 's'].includes(ini))) zy += ZY_FINAL[fin] || '';
  if (s.tone === 5) return '˙' + zy;
  return zy + TONE_ZY[s.tone];
}

export function syllableMark(numbered) {
  const s = split(numbered);
  if (!s) return String(numbered);
  const b = s.base;
  if (s.tone === 5) return b;
  let idx = -1;
  if (b.includes('a')) idx = b.indexOf('a');
  else if (b.includes('e')) idx = b.indexOf('e');
  else if (b.includes('ou')) idx = b.indexOf('o');
  else {
    for (let i = b.length - 1; i >= 0; i--) if ('iouü'.includes(b[i])) { idx = i; break; }
  }
  if (idx < 0) return b;
  return b.slice(0, idx) + MARKS[b[idx]][s.tone - 1] + b.slice(idx + 1);
}

export function toneOfNumbered(numbered) { const s = split(numbered); return s ? s.tone : 0; }

/**
 * Build a Seg from a word and numbered pinyin: seg('飯到了', 'fan4 dao4 le5', 'food has arrived', ['rice, meal','arrive','(particle)'])
 */
export function seg(w, numbered, en, charEns) {
  const syl = numbered.trim().split(/\s+/);
  const cs = [...w];
  const chars = cs.map((c, i) => ({
    c,
    py: syl[i] ? syllableMark(syl[i]) : '',
    zy: syl[i] ? syllableZy(syl[i]) : '',
    tone: syl[i] ? toneOfNumbered(syl[i]) : 0,
    en: charEns ? charEns[i] : undefined,
  }));
  return {
    w,
    py: chars.map(c => c.py).join(cs.length > 2 ? ' ' : ''),
    zy: chars.map(c => c.zy).join(' '),
    en,
    chars,
  };
}
