// The words of a broadcast, with the time of each. Two listen to it: Whisper, which knows when every word was
// said, and Gemini, which knows better what was said. The words are Gemini's, the times are Whisper's.
import { listen } from './tafreegh.js';

const plain = w => w.replace(/[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]/g, '').replace(/[أإآٱ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/[^0-9a-zء-ي]+/gi, '');
const b64 = b => { let s = ''; for (let i = 0; i < b.length; i += 24000) s += String.fromCharCode(...b.subarray(i, i + 24000)); return btoa(s); };
const clock = t => String(t).split(':').reduce((a, x) => a * 60 + (parseFloat(x) || 0), 0);

async function whisper(env, sound) {
  if (!env.AI) return null;
  for (let i = 0; i < 2; i++) {
    try {
      const r = await env.AI.run('@cf/openai/whisper-large-v3-turbo', { audio: b64(sound), language: 'ar', vad_filter: false });
      const words = (r.segments || []).flatMap(s => s.words || []).map(w => [plain(w.word || ''), w.start, w.end, (w.word || '').trim()]).filter(w => w[3]);
      if (words.length) return { words, segs: (r.segments || []).map(s => [s.start, s.end, (s.text || '').trim()]).filter(s => s[2]) };
    } catch (e) { console.log('whisper', String(e).slice(0, 200)); }
  }
  return null;
}

/** Finds each word of [a] in [b] (both in order): the place in b, or -1. Looks a little ahead, as one listens. */
export function match(a, b) {
  const at = new Array(a.length).fill(-1), W = 60;
  // the longest common run of words inside a band around the straight line between the two
  const n = a.length, m = b.length;
  if (!n || !m) return at;
  let prev = new Map(), cur;
  const back = [];
  for (let i = 0; i < n; i++) {
    const mid = Math.round(i * m / n), lo = Math.max(0, mid - W), hi = Math.min(m - 1, mid + W);
    cur = new Map();
    const row = new Uint8Array(hi - lo + 1);
    for (let j = lo; j <= hi; j++) {
      const d = prev.get(j - 1) || 0, up = prev.get(j) || 0, left = cur.get(j - 1) || 0;
      const same = a[i] === b[j] ? 2 : a[i].length > 3 && b[j].length > 3 && (a[i].includes(b[j]) || b[j].includes(a[i])) ? 1.2 : 0;
      let v = up, k = 1;
      if (left > v) { v = left; k = 2; }
      if (same && d + same > v) { v = d + same; k = 3; }
      cur.set(j, v);
      row[j - lo] = k;
    }
    back.push([lo, row]);
    // what is past the band keeps the best seen, so the next row can go on from it
    for (let j = hi + 1; j <= Math.min(m - 1, hi + 3); j++) cur.set(j, cur.get(hi));
    prev = cur;
  }
  let i = n - 1, j = back[i][0] + back[i][1].length - 1;
  while (i >= 0 && j >= 0) {
    const [lo, row] = back[i];
    if (j < lo) { i--; continue; }
    if (j >= lo + row.length) { j = lo + row.length - 1; }
    const k = row[j - lo];
    if (k === 3) { at[i] = j; i--; j--; } else if (k === 2) j--; else i--;
  }
  return at;
}

/** [[from, to, line, [time of each word]], …] in seconds, or null to be tried again. */
export async function hear(env, sound, secs) {
  const [w, g] = await Promise.all([whisper(env, sound), listen(env, sound, 'audio/aac', secs).catch(e => { console.log('gemini', String(e)); return null; })]);
  if (!w && !g) return null;
  if (!g) return w.segs.map(([a, b, x]) => [a, b, x, null]);
  if (!g.length) return [];
  const lines = g.map(r => r.x.split(/\s+/).filter(Boolean));
  if (!w) return g.map((r, i) => [clock(r.t), i + 1 < g.length ? Math.max(clock(g[i + 1].t), clock(r.t) + .3) : secs, lines[i].join(' '), null]);
  return stitch(lines, w.words, secs);
}

export function stitch(lines, words, secs) {
  const flat = lines.flat(), at = match(flat.map(plain), words.map(x => x[0]));
  const t = flat.map((_, i) => at[i] < 0 ? null : words[at[i]][1]);
  // a word that was not found stands between its neighbours
  for (let i = 0; i < t.length; i++) {
    if (t[i] !== null) continue;
    let j = i;
    while (j < t.length && t[j] === null) j++;
    const a = i ? t[i - 1] : 0, b = j < t.length ? t[j] : Math.min(secs, a + (j - i + 1) * .45);
    for (let k = i; k < j; k++) t[k] = a + (b - a) * (k - i + 1) / (j - i + 1);
    i = j;
  }
  for (let i = 1; i < t.length; i++) if (t[i] < t[i - 1]) t[i] = t[i - 1];
  const out = [];
  let k = 0;
  for (const l of lines) {
    if (!l.length) continue;
    const tt = t.slice(k, k + l.length).map(x => +x.toFixed(2)), last = k + l.length - 1;
    k += l.length;
    const end = at[last] >= 0 ? words[at[last]][2] : k < t.length ? t[k] : Math.min(secs, tt[tt.length - 1] + .5);
    out.push([tt[0], +Math.max(end, tt[tt.length - 1] + .1).toFixed(2), l.join(' '), tt]);
  }
  return out;
}

/** The headings of a lesson: [[second, name], …]. */
export async function chapters(env, l, title) {
  if (!env.GEMINI_KEY || l[l.length - 1][1] < 240) return [];
  const text = l.map((x, i) => `${i}| ${x[2]}`).join('\n').slice(0, 200000);
  const prompt = `هذا تفريغ درس للشيخ سلمان العماد عنوانه «${title}»، وكل سطر يسبقه رقمه. قسّمه إلى فقرات بحسب مسائله، من 3 إلى 14 فقرة على قدر طوله.
لكل فقرة: رقم أول سطر فيها، وعنوان قصير واضح (من كلمتين إلى سبع) بلفظ قريب من كلام الشيخ، بلا مبالغة ولا زيادة على ما قاله. أول فقرة تبدأ من السطر 0.`;
  for (const model of ['gemini-3.8-flash', 'gemini-3.6-flash', 'gemini-3.5-flash', 'gemini-3.5-flash-lite']) {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST', headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY }, signal: AbortSignal.timeout(90000),
      body: JSON.stringify({ contents: [{ parts: [{ text: `${prompt}\n\n${text}` }] }], generationConfig: { temperature: 0.1, thinkingConfig: { thinkingLevel: 'low' }, responseMimeType: 'application/json',
        responseSchema: { type: 'ARRAY', items: { type: 'OBJECT', properties: { n: { type: 'INTEGER' }, x: { type: 'STRING' } }, required: ['n', 'x'] } } } }),
    }).then(x => x.json()).catch(() => ({}));
    const t = r.candidates?.[0]?.content?.parts?.filter(p => !p.thought).map(p => p.text || '').join('');
    try {
      const c = JSON.parse(t).filter(x => l[x.n] && x.x).sort((a, b) => a.n - b.n).map(x => [l[x.n][0], x.x.trim().slice(0, 90)]);
      if (c.length > 1) return c;
    } catch { /* the next one */ }
  }
  return [];
}
