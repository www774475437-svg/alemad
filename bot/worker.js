// The search bot of the sheikh's recordings and articles (Telegram).
// A person writes what he looks for; the bot answers with buttons: the
// recording, its written-out text, both, or the words said at that minute.
// Data: the D1 database filled by tool/bot_index.py.

const SPAN = 2000;
const STOP = new Set(('في من على عن الى إلى ما هل هو هي هذا هذه ذلك التي الذي ان أن إن او أو ثم مع كل قد لا لم لن يا ' +
  'اريد أريد ابغى أبغى ابحث أبحث اعطني أعطني هات ارسل أرسل لي كلام شيخ شيخنا سلمان عماد صوتيه مقاله تفريغ ' +
  'حول بخصوص موضوع قال قول ماذا كيف متى اين حكم رد ردود').split(' ').map(w => norm(w)).filter(Boolean));

function norm(text) {
  let t = (text || '').toLowerCase()
    .replace(/[ؐ-ًؚ-ٰٟۖ-ۭـ]/g, '')
    .replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 0x660))
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ي').replace(/ة/g, 'ه')
    .replace(/ؤ/g, 'و').replace(/ئ/g, 'ي')
    .replace(/[^0-9a-zء-ي]+/g, ' ').trim();
  return t.split(' ').filter(Boolean)
    .map(w => w.replace(/^(?:[وفبكل]?ال|لل)(?=.{3})/, '')).join(' ');
}

const clock = s => {
  s = Math.max(0, s | 0);
  const h = (s / 3600) | 0, m = ((s % 3600) / 60) | 0, x = s % 60;
  const p = n => String(n).padStart(2, '0');
  return h ? `${h}:${p(m)}:${p(x)}` : `${p(m)}:${p(x)}`;
};
const cut = (t, n) => (t.length > n ? t.slice(0, n - 1).trimEnd() + '…' : t);
const bare = t => t.replace(/[\u064b-\u065f\u0670\u0640]/g, '');
const ICON = { a: '🎧', p: '📝', s: '📝' };

async function tg(env, method, body) {
  const r = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/${method}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  const j = await r.json().catch(() => ({}));
  if (!j.ok) console.log('telegram', method, j.description);
  return j.ok ? j.result : null;
}
const say = (env, chat, text, keyboard) => tg(env, 'sendMessage', {
  chat_id: chat, text, disable_web_page_preview: true,
  ...(keyboard ? { reply_markup: { inline_keyboard: keyboard } } : {}),
});

// ---- search ---------------------------------------------------------------

function matches(tokens) {
  const qs = [];
  const quoted = tokens.map(t => `"${t}"`);
  const wide = tokens.map(t => (t.length >= 4 ? `"${t}"*` : `"${t}"`));
  if (tokens.length > 1) qs.push(`"${tokens.join(' ')}"`);
  qs.push(quoted.join(' AND '));
  if (wide.join() !== quoted.join()) qs.push(wide.join(' AND '));
  if (tokens.length > 2) qs.push(`NEAR(${quoted.join(' ')}, 30)`);
  if (tokens.length > 1) qs.push(wide.join(' OR '));
  return [...new Set(qs)];
}

// The model that words things: Gemini when its key is added, otherwise the
// model that runs on Cloudflare itself (no key needed).
async function llm(env, prompt, max = 700) {
  try {
    if (env.GEMINI_KEY) {
      const model = env.GEMINI_MODEL || 'gemini-2.5-flash';
      const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY },
        signal: AbortSignal.timeout(25000),
        body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], generationConfig: { temperature: 0.2 } }),
      });
      const j = await r.json();
      const t = j.candidates && j.candidates[0].content.parts.map(x => x.text || '').join('');
      if (t) return t;
      console.log('gemini', JSON.stringify(j).slice(0, 300));
    }
    if (env.AI) {
      const r = await env.AI.run(env.AI_MODEL || '@cf/meta/llama-3.3-70b-instruct-fp8-fast', {
        messages: [{ role: 'user', content: prompt }], max_tokens: max, temperature: 0.2,
      });
      const t = r && (r.response || (r.choices && r.choices[0] && r.choices[0].message && r.choices[0].message.content));
      if (t) return typeof t === 'string' ? t : JSON.stringify(t);
    }
  } catch (e) {
    console.log('llm', String(e));
  }
  return '';
}

async function ask(env, text) {
  // The question is also turned into other short wordings.
  if (!env.GEMINI_KEY && !env.AI) return [];
  const t = await llm(env,
    'شخص يبحث في دروس وخطب ومقالات شيخ سلفي يمني. حوّل طلبه إلى عبارات بحث قصيرة (كلمتان إلى أربع) ' +
    'يُحتمل أن ترد بلفظها في كلام الشيخ، بمرادفات وصيغ مختلفة. أعد مصفوفة JSON فيها أربع عبارات على الأكثر ولا شيء غيرها.\n' +
    'الطلب: ' + text, 200);
  try {
    const m = t.match(/\[[\s\S]*\]/);
    const out = JSON.parse(m ? m[0] : t);
    return Array.isArray(out) ? out.filter(x => typeof x === 'string').slice(0, 4) : [];
  } catch (e) {
    return [];
  }
}

function tokensOf(text) {
  const all = norm(text).split(' ').filter(w => w.length > 1);
  const kept = all.filter(w => !STOP.has(w));
  return (kept.length ? kept : all).slice(0, 8);
}

async function search(env, text, limit = 8) {
  const found = new Map(); // item n -> {n, at, id}
  const run = async tokens => {
    for (const m of matches(tokens)) {
      if (found.size >= limit) return;
      let rows = [];
      try {
        rows = (await env.DB.prepare(
          'SELECT ft.rowid AS id, c.item AS n, c.at AS at FROM ft JOIN chunk c ON c.id = ft.rowid ' +
          'WHERE ft MATCH ?1 ORDER BY bm25(ft, 12.0, 1.0) LIMIT 80').bind(m).all()).results;
      } catch (e) { console.log('match', m, String(e)); }
      for (const r of rows) {
        const old = found.get(r.n);
        if (!old) { if (found.size < limit) found.set(r.n, { ...r }); }
        // The title matched first: still remember where the words are said.
        else if (old.at < 0 && r.at >= 0 && old.q === undefined) { old.at = r.at; old.id = r.id; old.q = 1; }
      }
    }
  };
  const tokens = tokensOf(text);
  if (!tokens.length) return [];
  await run(tokens);
  if (found.size < limit) {
    for (const other of await ask(env, text)) {
      const t = tokensOf(other);
      if (t.length && t.join(' ') !== tokens.join(' ')) await run(t);
    }
  }
  if (!found.size) return [];
  const ns = [...found.keys()];
  const items = (await env.DB.prepare(
    `SELECT n, id, kind, title, sec, dur, url, date FROM item WHERE n IN (${ns.map(() => '?').join(',')})`).bind(...ns).all()).results;
  const by = new Map(items.map(i => [i.n, i]));
  return ns.filter(n => by.has(n)).map(n => { const f = found.get(n), b = by.get(n); return { ...b, ...f, ref: b.id, id: f.id }; });
}

// The second where the words are said inside a piece.
function spot(raw, tokens) {
  let best = null, score = 0;
  let segs = [];
  try { segs = JSON.parse(raw); } catch (e) { return null; }
  for (let i = 0; i < segs.length; i++) {
    const near = norm(segs.slice(i, i + 2).map(s => s[1]).join(' '));
    const n = tokens.filter(t => near.includes(t)).length;
    if (n > score) { score = n; best = segs[i]; }
  }
  return best ? { at: best[0], text: segs.slice(segs.indexOf(best), segs.indexOf(best) + 3).map(s => s[1]).join(' ') } : null;
}

async function onText(env, chat, text) {
  if (norm(text).length < 2) return say(env, chat, 'اكتب ما تبحث عنه، مثل: حكم الأضحية، أو: الرد على الرافضة.');
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const hits = await search(env, text);
  if (!hits.length) {
    return say(env, chat, `لم أجد شيئًا عن «${cut(text, 80)}».\nجرّب كلمات أقل أو لفظًا آخر.`);
  }
  const tokens = tokensOf(text);
  const rows = [];
  for (const h of hits) {
    let at = -1;
    if (h.kind === 'a' && h.at >= 0) {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE id = ?1').bind(h.id).first();
      const s = c && spot(c.raw, tokens);
      at = s ? s.at : h.at;
    }
    const tail = at >= 0 ? ` ⏱ ${clock(at)}` : '';
    rows.push([{ text: `${ICON[h.kind]} ${cut(bare(h.title), 54 - tail.length)}${tail}`, callback_data: `o|${h.n}|${at}` }]);
  }
  if (env.GEMINI_KEY || env.AI) rows.push([{ text: '💡 اجمع لي ما قاله الشيخ', callback_data: 'g|0' }]);
  return say(env, chat,
    `نتائج البحث عن «${cut(text, 80)}»:\n🎧 صوتية   📝 مقالة   ⏱ الدقيقة التي ورد فيها الكلام\nاضغط على ما تريد.`, rows);
}

// ---- one item -------------------------------------------------------------

const getItem = (env, n) => env.DB.prepare('SELECT * FROM item WHERE n = ?1').bind(n).first();

async function open(env, chat, n, at) {
  const it = await getItem(env, n);
  if (!it) return say(env, chat, 'لم يعد هذا موجودًا. ابحث من جديد.');
  if (it.kind !== 'a') return article(env, chat, it);
  let text = `🎧 ${it.title}\n📂 ${it.sec}` + (it.dur ? `\n⏱ المدة: ${clock(it.dur)}` : '');
  const keys = [];
  if (at >= 0) {
    const c = await env.DB.prepare(
      'SELECT raw FROM chunk WHERE item = ?1 AND at <= ?2 AND at >= 0 ORDER BY at DESC LIMIT 1').bind(n, at).first();
    let segs = [];
    try { segs = JSON.parse(c.raw); } catch (e) { /* no text */ }
    const i = Math.max(0, segs.findIndex(s => s[0] >= at));
    const words = segs.slice(i, i + 4).map(s => s[1]).join(' ');
    if (words) text += `\n\n📍 عند الدقيقة ${clock(at)}:\n«${cut(words, 500)}»`;
    keys.push([{ text: `📖 قراءة الكلام عند ${clock(at)}`, callback_data: `r|${n}|${at}` }]);
  }
  keys.push([{ text: '🎧 الصوتية', callback_data: `a|${n}` },
    ...(it.pieces ? [{ text: '📄 التفريغ', callback_data: `t|${n}` }] : [])]);
  if (it.pieces) keys.push([{ text: '🎧📄 الصوتية مع التفريغ', callback_data: `b|${n}` }]);
  if (it.pieces && at < 0) keys.push([{ text: '📖 قراءة التفريغ هنا', callback_data: `r|${n}|0` }]);
  return say(env, chat, text, keys);
}

async function channel(env) {
  const r = await env.DB.prepare("SELECT v FROM meta WHERE k = 'chat'").first();
  return r && r.v;
}

async function audio(env, chat, it) {
  const from = await channel(env);
  if (from && it.a) {
    const ok = await tg(env, 'copyMessage', { chat_id: chat, from_chat_id: from, message_id: it.a });
    if (ok) return;
  }
  const caption = `🎧 ${it.title}\n📂 ${it.sec}`;
  const ok = await tg(env, 'sendAudio', { chat_id: chat, audio: it.url, caption: cut(caption, 1000),
    title: cut(it.title, 120), performer: 'الشيخ سلمان العماد' });
  if (!ok) await say(env, chat, `${caption}\n\nالملف كبير، استمع إليه من هنا:\n${it.url}`);
}

async function fileText(env, it) {
  const rows = (await env.DB.prepare(
    'SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id').bind(it.n).all()).results;
  const lines = [it.title, 'الشيخ سلمان بن صالح العماد — ' + it.sec, 'المدة: ' + clock(it.dur),
    'تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.', ''];
  for (const r of rows) lines.push(...lined(r.raw), '');
  return lines.join('\n');
}

function lined(raw) {
  const out = [];
  let segs = [];
  try { segs = JSON.parse(raw); } catch (e) { return out; }
  let start = 0, buf = '';
  for (const [sec, text] of segs) {
    if (!buf) start = sec;
    buf = (buf + ' ' + text.trim()).trim();
    if (buf.length >= 220) { out.push(`[${clock(start)}] ${buf}`, ''); buf = ''; }
  }
  if (buf) out.push(`[${clock(start)}] ${buf}`);
  return out;
}

async function transcript(env, chat, it) {
  if (!it.pieces) return say(env, chat, 'هذه الصوتية لم تُفرَّغ بعد.');
  const from = await channel(env);
  if (from && it.d) {
    const ok = await tg(env, 'copyMessage', { chat_id: chat, from_chat_id: from, message_id: it.d });
    if (ok) return;
  }
  const form = new FormData();
  form.append('chat_id', String(chat));
  form.append('caption', cut('📄 ' + it.title, 1000));
  form.append('document', new Blob([await fileText(env, it)], { type: 'text/plain' }),
    cut(it.title.replace(/[\\/:*?"<>|\n]+/g, ' '), 60) + '.txt');
  await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/sendDocument`, { method: 'POST', body: form });
}

async function read(env, chat, n, at) {
  const it = await getItem(env, n);
  if (!it) return;
  const c = await env.DB.prepare(
    'SELECT id, at, raw FROM chunk WHERE item = ?1 AND at >= 0 AND at <= ?2 ORDER BY at DESC LIMIT 1')
    .bind(n, Math.max(0, at)).first() ||
    await env.DB.prepare('SELECT id, at, raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY at LIMIT 1').bind(n).first();
  if (!c) return say(env, chat, 'هذه الصوتية لم تُفرَّغ بعد.');
  const prev = await env.DB.prepare('SELECT at FROM chunk WHERE id = ?1 AND item = ?2 AND at >= 0').bind(c.id - 1, n).first();
  const next = await env.DB.prepare('SELECT at FROM chunk WHERE id = ?1 AND item = ?2 AND at >= 0').bind(c.id + 1, n).first();
  const nav = [];
  if (next) nav.push({ text: 'التالي ◀', callback_data: `r|${n}|${next.at}` });
  if (prev) nav.push({ text: '▶ السابق', callback_data: `r|${n}|${prev.at}` });
  const keys = [];
  if (nav.length) keys.push(nav);
  keys.push([{ text: '🎧 الصوتية', callback_data: `a|${n}` }, { text: '📄 التفريغ كاملًا', callback_data: `t|${n}` }]);
  return say(env, chat, cut(`📖 ${it.title}\n\n${lined(c.raw).join('\n')}`, 4000), keys);
}

async function article(env, chat, it) {
  const rows = (await env.DB.prepare(
    'SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id').bind(it.n).all()).results;
  const head = `📝 ${it.title}\n📂 ${it.sec}` + (it.date ? `\n🗓 ${it.date}` : '') + '\n\n';
  const parts = [];
  let buf = head;
  for (const r of rows) {
    if (buf.length + r.raw.length > 3900) { parts.push(buf); buf = ''; }
    buf += (buf && buf !== head ? '\n\n' : '') + r.raw;
  }
  parts.push(buf);
  for (let i = 0; i < parts.length; i++) {
    const last = i === parts.length - 1;
    await say(env, chat, cut(parts[i], 4090),
      last && it.url ? [[{ text: it.kind === 'p' ? '🔗 المقالة في قناة الشيخ' : '🔗 المقالة في موقع الشيخ', url: it.url }]] : null);
  }
}


// ---- the app's search (JSON) ------------------------------------------------
const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET, OPTIONS',
  'access-control-allow-headers': '*',
};
const json = (obj, status = 200) => new Response(JSON.stringify(obj), {
  status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=300', ...CORS },
});

async function collect(env, q, alts = []) {
  const found = new Map();
  for (const text of [q, ...alts]) {
    for (const h of await search(env, text, 10)) if (!found.has(h.n)) found.set(h.n, { h, text });
    if (found.size >= 14) break;
  }
  const out = [];
  for (const { h, text } of [...found.values()].slice(0, 14)) {
    const tokens = tokensOf(text);
    let at = -1, snippet = '';
    if (h.id !== undefined && h.at !== undefined && h.at >= 0) {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE id = ?1').bind(h.id).first();
      if (c) {
        if (h.kind === 'a') { const s = spot(c.raw, tokens); if (s) { at = s.at; snippet = s.text; } }
        else snippet = c.raw;
      }
    }
    if (!snippet && h.kind !== 'a') {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id LIMIT 1').bind(h.n).first();
      if (c) snippet = c.raw;
    }
    out.push({ n: h.n, ref: h.ref, kind: h.kind, title: h.title, sec: h.sec, dur: h.dur, url: h.url, at, text: cut(snippet, 420) });
  }
  return out;
}

async function apiSearch(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  const alts = url.searchParams.getAll('alt').map(x => x.trim().slice(0, 120)).filter(Boolean).slice(0, 4);
  if (norm(q).length < 2) return json({ results: [] });
  return json({ results: await collect(env, q, alts) });
}

// A short answer written only from what was found; each sentence points to
// the number of its passage.
async function gather(env, q, hits) {
  const top = hits.slice(0, 8);
  if (!top.length) return '';
  const t = await llm(env,
    'أنت تساعد طالب علم. أجب عن السؤال بما ورد في المقاطع التالية من كلام الشيخ سلمان العماد فقط، دون إضافة حكم أو معلومة من عندك.\n' +
    '- إن لم تجب المقاطع عن السؤال فاكتب: لا جواب.\n' +
    '- اذكر بعد كل جملة رقم المقطع الذي أخذتها منه بين قوسين مثل [2].\n' +
    '- اكتب بالعربية الفصحى بإيجاز، من ثلاثة أسطر إلى ستة، بلا مقدمة ولا خاتمة.\n' +
    'السؤال: ' + q + '\nالمقاطع:\n' +
    top.map((h, i) => `[${i + 1}] ${h.title}${h.at >= 0 ? ' (الدقيقة ' + clock(h.at) + ')' : ''}: ${h.text}`).join('\n\n'), 700);
  const a = t.trim();
  return !a || /^لا جواب/.test(a) ? '' : a;
}

async function apiAnswer(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  if (norm(q).length < 2) return json({ answer: '', results: [] });
  const hits = await collect(env, q);
  return json({ answer: await gather(env, q, hits), results: hits });
}

// ---- telegram -------------------------------------------------------------

const HELLO = 'السلام عليكم ورحمة الله وبركاته\n\n' +
  'هذا بوت البحث في صوتيات ومقالات الشيخ سلمان بن صالح العماد حفظه الله.\n\n' +
  'اكتب ما تبحث عنه بكلمات قليلة، مثل:\n• الرد على الرافضة\n• حكم الأضحية\n• صلاة العيد\n\n' +
  'فتظهر لك النتائج أزرارًا، ومع كل صوتية الدقيقة التي ورد فيها الكلام. اضغط على النتيجة ثم اختر: الصوتية، أو التفريغ، أو الاثنين معًا.\n\n' +
  'تنبيه: التفريغ آلي وقد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.';

async function update(env, u) {
  const m = u.message;
  if (m && m.chat && m.chat.type === 'private') {
    const text = (m.text || '').trim();
    if (!text) return say(env, m.chat.id, 'اكتب ما تبحث عنه كتابةً.');
    if (/^\/(start|help)/.test(text)) return say(env, m.chat.id, HELLO);
    return onText(env, m.chat.id, text.replace(/^\/\S+\s*/, '') || text);
  }
  const c = u.callback_query;
  if (c && c.message) {
    await tg(env, 'answerCallbackQuery', { callback_query_id: c.id });
    const chat = c.message.chat.id;
    const [op, a, b] = String(c.data || '').split('|');
    const n = parseInt(a, 10), at = parseInt(b, 10);
    if (!Number.isFinite(n)) return;
    if (op === 'g') {
      const m = (c.message.text || '').match(/«([^»]+)»/);
      if (!m) return;
      await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
      const hits = await collect(env, m[1].replace(/…$/, ''));
      const a = await gather(env, m[1], hits);
      if (!a) return say(env, chat, 'لم أجد في المقاطع جوابًا واضحًا. افتح النتائج واقرأها بنفسك.');
      const refs = hits.slice(0, 8).map((h, i) => `[${i + 1}] ${cut(bare(h.title), 60)}${h.at >= 0 ? ' ⏱ ' + clock(h.at) : ''}`).join('\n');
      return say(env, chat, cut(`💡 من كلام الشيخ عن «${m[1]}»:\n\n${a}\n\n${refs}\n\nهذا جمع آلي، والمرجع كلام الشيخ نفسه.`, 4000),
        hits.slice(0, 8).map((h, i) => [{ text: `[${i + 1}] ${ICON[h.kind]} ${cut(bare(h.title), 44)}`, callback_data: `o|${h.n}|${h.at}` }]));
    }
    if (op === 'o') return open(env, chat, n, Number.isFinite(at) ? at : -1);
    if (op === 'r') return read(env, chat, n, Number.isFinite(at) ? at : 0);
    const it = await getItem(env, n);
    if (!it) return say(env, chat, 'لم يعد هذا موجودًا. ابحث من جديد.');
    if (op === 'a' || op === 'b') await audio(env, chat, it);
    if (op === 't' || op === 'b') await transcript(env, chat, it);
  }
}

export default {
  async fetch(request, env, ctx) {
    const u = new URL(request.url);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    if (request.method === 'GET' && u.pathname === '/api/search') {
      try { return await apiSearch(env, u); } catch (e) { return json({ results: [], error: String(e) }, 500); }
    }
    if (request.method === 'GET' && u.pathname === '/api/answer') {
      try { return await apiAnswer(env, u); } catch (e) { return json({ answer: '', results: [], error: String(e) }, 500); }
    }
    if (request.method !== 'POST') return new Response('ok');
    if (!env.HOOK || request.headers.get('x-telegram-bot-api-secret-token') !== env.HOOK) {
      return new Response('no', { status: 403 });
    }
    const upd = await request.json().catch(() => null);
    if (upd) ctx.waitUntil(update(env, upd).catch(e => console.log('error', String(e && e.stack || e))));
    return new Response('ok');
  },
};

