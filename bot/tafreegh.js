// What the server's transcription job (tool/tafreegh.py) needs from here: the
// Gemini key and the bot's token stay in this worker, the server only sends
// the sound and gets the text back. Every call carries TRKEY.
const G = 'https://generativelanguage.googleapis.com';
const MODELS = ['gemini-3.8-flash', 'gemini-3.7-flash', 'gemini-3.6-flash', 'gemini-3.5-flash', 'gemini-flash-latest', 'gemini-3.5-flash-lite'];
const TG_METHODS = ['sendAudio', 'sendDocument', 'sendMessage', 'editMessageMedia'];
const SPAN = 2000;
const J = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json' } });
const nap = ms => new Promise(r => setTimeout(r, ms));

const PROMPT = `هذا مقطع من درس شرعي بالعربية للشيخ سلمان العماد (من اليمن). اكتب كل ما يُقال فيه حرفيًّا كما نُطق، من أوله إلى آخره.
- لا تلخّص ولا تحذف ولا تشرح، ولا تزد كلمة لم تُسمع. لا تُكمل آية ولا حديثًا لم يُكمله المتكلم.
- اكتب بالإملاء الصحيح مع علامات الترقيم، بلا تشكيل إلا ما يرفع اللبس.
- قسّم الكلام جملًا قصيرة متتابعة، ومع كل جملة وقت بدايتها من أول هذا المقطع بصيغة MM:SS.
- ما لم يُفهم من الصوت فاكتب مكانه [غير واضح]. وإن خلا المقطع من الكلام فأرجع قائمة فارغة.`;

async function chatId(env) {
  const r = await env.DB.prepare("SELECT v FROM meta WHERE k = 'chat'").first();
  return r && r.v;
}
const tgCall = async (env, method, body) => (await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/${method}`, {
  method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
})).json().catch(() => ({ ok: false, description: 'no answer' }));

/** The sound goes straight through to Gemini's file store, never held in memory. */
async function upload(env, body, len, type) {
  const key = { 'x-goog-api-key': env.GEMINI_KEY };
  const a = await fetch(`${G}/upload/v1beta/files`, {
    method: 'POST',
    headers: { ...key, 'content-type': 'application/json', 'x-goog-upload-protocol': 'resumable', 'x-goog-upload-command': 'start',
      'x-goog-upload-header-content-length': String(len), 'x-goog-upload-header-content-type': type },
    body: '{"file":{"display_name":"lesson"}}',
  });
  const to = a.headers.get('x-goog-upload-url');
  if (!to) throw new Error('upload start ' + a.status);
  const { readable, writable } = new FixedLengthStream(Number(len));
  const pipe = body.pipeTo(writable);
  const b = await fetch(to, { method: 'POST', headers: { 'x-goog-upload-offset': '0', 'x-goog-upload-command': 'upload, finalize' }, body: readable });
  await pipe;
  let f = ((await b.json().catch(() => ({}))) || {}).file;
  if (!f) throw new Error('upload ' + b.status);
  for (let i = 0; i < 30 && f.state === 'PROCESSING'; i++) { await nap(2000); f = await (await fetch(`${G}/v1beta/${f.name}`, { headers: key })).json(); }
  if (f.state !== 'ACTIVE') throw new Error('file ' + f.state);
  return f;
}

/** Asks the models one after another to write out the sound [part] (a file they hold, or the sound itself). */
async function ask(env, part, skip = []) {
  const why = [];
  for (const model of MODELS) {
    if (skip.includes(model)) continue;
    const r = await fetch(`${G}/v1beta/models/${model}:generateContent`, {
      method: 'POST', headers: { 'x-goog-api-key': env.GEMINI_KEY, 'content-type': 'application/json' }, signal: AbortSignal.timeout(150000),
      body: JSON.stringify({
        contents: [{ parts: [part, { text: PROMPT }] }],
        generationConfig: { temperature: 0, maxOutputTokens: 32000, thinkingConfig: { thinkingLevel: 'low' }, responseMimeType: 'application/json',
          responseSchema: { type: 'ARRAY', items: { type: 'OBJECT', properties: { t: { type: 'STRING' }, x: { type: 'STRING' } }, required: ['t', 'x'], propertyOrdering: ['t', 'x'] } } },
      }),
    }).catch(e => ({ json: async () => ({ error: { code: 0, message: String(e) } }) }));
    const j = await r.json().catch(() => ({}));
    const c = j.candidates && j.candidates[0];
    const text = c && c.content && c.content.parts ? c.content.parts.filter(p => !p.thought).map(p => p.text || '').join('') : '';
    if (text && c.finishReason === 'STOP') return { ok: true, model, text };
    why.push(`${model}: ${j.error ? j.error.code + ' ' + String(j.error.message).slice(0, 90) : (c && c.finishReason) || 'empty'}`);
  }
  return { ok: false, why };
}

async function write(env, request, u) {
  const type = u.searchParams.get('type') || 'audio/mpeg', skip = (u.searchParams.get('skip') || '').split(',');
  const f = await upload(env, request.body, request.headers.get('content-length'), type);
  try { return await ask(env, { file_data: { file_uri: f.uri, mime_type: type } }, skip); } finally {
    await fetch(`${G}/v1beta/${f.name}`, { method: 'DELETE', headers: { 'x-goog-api-key': env.GEMINI_KEY } }).catch(() => {});
  }
}

/** For the broadcasts: the sound in hand, its lines back [{t, x}], or null when none of the models gave a sound answer. */
export async function listen(env, sound, type, secs) {
  if (!env.GEMINI_KEY) return null;
  const f = await upload(env, new Response(sound).body, sound.length, type), skip = [];
  try {
    for (let i = 0; i < 3; i++) {
      const r = await ask(env, { file_data: { file_uri: f.uri, mime_type: type } }, skip);
      if (!r.ok) { console.log('listen', r.why.join(' · ')); return null; }
      const l = JSON.parse(r.text).filter(x => x.x && x.x.trim()), n = l.reduce((a, x) => a + x.x.length, 0);
      if (n <= secs * 32 + 200 && !(l.length > 12 && new Set(l.map(x => x.x)).size < l.length * .6)) return l;
      skip.push(r.model);
    }
    return null;
  } finally { await fetch(`${G}/v1beta/${f.name}`, { method: 'DELETE', headers: { 'x-goog-api-key': env.GEMINI_KEY } }).catch(() => {}); }
}

/** Puts one recording into the search index, the way tool/bot_index.py does. */
async function index(env, it) {
  const old = await env.DB.prepare('SELECT n FROM item WHERE id = ?1').bind(it.id).first();
  const n = old ? old.n : ((await env.DB.prepare('SELECT max(n) AS m FROM item').first()).m || 0) + 1;
  const base = n * SPAN, q = [], add = (s, ...v) => q.push(env.DB.prepare(s).bind(...v));
  add('DELETE FROM ft WHERE rowid BETWEEN ?1 AND ?2', base, base + SPAN - 1);
  add('DELETE FROM chunk WHERE id BETWEEN ?1 AND ?2', base, base + SPAN - 1);
  add('DELETE FROM item WHERE n = ?1', n);
  add('INSERT INTO item(n,id,kind,title,sec,url,dur,a,d,date,pieces,h) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
    n, it.id, 'a', it.title, it.sec, it.url, it.dur, it.a, it.d, '', it.pieces.length, it.h);
  add("INSERT INTO chunk(id,item,at,raw) VALUES(?,?,-1,'')", base, n);
  add("INSERT INTO ft(rowid,t,b) VALUES(?,?,'')", base, it.w);
  it.pieces.forEach(([at, raw, w], i) => {
    add('INSERT INTO chunk(id,item,at,raw) VALUES(?,?,?,?)', base + 1 + i, n, at, raw);
    add("INSERT INTO ft(rowid,t,b) VALUES(?,'',?)", base + 1 + i, w);
  });
  await env.DB.batch(q);
  return { ok: true, n };
}

export async function tafreegh(request, env, ctx, live) {
  if (!env.TRKEY || request.headers.get('x-key') !== env.TRKEY) return J({ ok: false, why: 'key' }, 403);
  const u = new URL(request.url), what = u.pathname.slice(4);
  try {
    if (what === 'state') {
      const chat = await chatId(env), r = chat ? await tgCall(env, 'getChat', { chat_id: chat }) : {};
      let post = false;
      if (r.ok) {
        const me = await tgCall(env, 'getMe', {});
        const m = await tgCall(env, 'getChatMember', { chat_id: chat, user_id: me.result && me.result.id });
        post = !!(m.ok && m.result.can_post_messages);
      }
      return J({ ok: true, chat, channel: post, why: r.ok ? (post ? '' : 'not allowed to post') : r.description || 'no channel' });
    }
    if (what === 'live') return live(new Request(new URL('/live/out', request.url), request), env, true);
    if (request.method !== 'POST') return J({ ok: false }, 405);
    if (what === 'tg') {
      const method = u.searchParams.get('m');
      if (!TG_METHODS.includes(method)) return J({ ok: false }, 400);
      const { readable, writable } = new FixedLengthStream(Number(request.headers.get('content-length')));
      const pipe = request.body.pipeTo(writable);
      const r = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/${method}?chat_id=${encodeURIComponent(await chatId(env))}`, {
        method: 'POST', headers: { 'content-type': request.headers.get('content-type') }, body: readable });
      await pipe.catch(() => {});
      return J(await r.json().catch(() => ({ ok: false, description: 'status ' + r.status })));
    }
    if (what === 'index') return J(await index(env, await request.json()));
    if (what === 'write') {
      // Spaces keep the line open while Gemini listens; the answer comes last.
      const { readable, writable } = new TransformStream(), w = writable.getWriter(), enc = new TextEncoder();
      const tick = setInterval(() => w.write(enc.encode(' ')).catch(() => {}), 15000);
      ctx.waitUntil(write(env, request, u).catch(e => ({ ok: false, why: [String(e)] })).then(async o => {
        clearInterval(tick);
        await w.write(enc.encode(JSON.stringify(o)));
        await w.close();
      }).catch(() => {}));
      return new Response(readable, { headers: { 'content-type': 'application/json' } });
    }
  } catch (e) { return J({ ok: false, why: String(e) }, 500); }
  return J({ ok: false }, 404);
}

/** The bot was made an admin of a channel by one of the staff: when the old
 *  recordings channel is out of reach, this is the one to go on with. */
export async function channelJoined(env, m, staff) {
  const s = m.new_chat_member || {};
  if (!staff || m.chat.type !== 'channel' || s.status !== 'administrator' || !/تفريغ|مفرغ|تسجيلات/.test(m.chat.title || '')) return;
  const chat = await chatId(env);
  if (String(chat) === String(m.chat.id)) return;
  if (chat && (await tgCall(env, 'getChat', { chat_id: chat })).ok) return;
  await env.DB.prepare("INSERT OR REPLACE INTO meta(k,v) VALUES('chat',?1)").bind(String(m.chat.id)).run();
}
