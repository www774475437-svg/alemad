import { runPush } from './push.js';
import { live } from './live.js';
import { tafreegh, channelJoined } from './tafreegh.js';
export { LiveRoom } from './live.js';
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

// لا إيموجي في نصوص الرسائل (وجوه أو نجوم أو قلوب أو علامات)، ويُسمح فقط بالريشة والورقة
const EMOJI_RE = /(?!\u{1FAB6}|\u{1F33F})[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{2300}-\u{23FF}\u{25A0}-\u{25FF}\u{3030}\u{303D}\u{3297}\u{3299}\u{00A9}\u{00AE}\u{2122}\u{2139}\u{203C}\u{2049}\u{24C2}][\u{FE0F}\u{FE0E}\u{20E3}\u{200D}\u{1F3FB}-\u{1F3FF}]*/gu;
const noEmoji = t => String(t).replace(/[0-9#*]\u{FE0F}?\u{20E3}/gu, '').replace(EMOJI_RE, '').replace(/\u{200D}/gu, '')
  .replace(/[ \t]+\n/g, '\n').replace(/\n[ \t]+/g, '\n').replace(/ {2,}/g, ' ').trim();
// صور ذوات الأرواح (وجوه وأشخاص وأيدٍ وحيوانات) لا تظهر حتى في الأزرار
const LIVING_RE = /[\u{1F400}-\u{1F43F}\u{1F440}-\u{1F487}\u{1F48F}-\u{1F491}\u{1F4AA}\u{1F574}\u{1F575}\u{1F57A}\u{1F590}-\u{1F596}\u{1F600}-\u{1F64F}\u{1F6A3}\u{1F6B4}-\u{1F6B6}\u{1F6C0}\u{1F6CC}\u{1F90C}-\u{1F93E}\u{1F970}-\u{1F97A}\u{1F980}-\u{1F9AE}\u{1F9B0}-\u{1F9B9}\u{1F9BB}\u{1F9CC}-\u{1F9DF}\u{1FAC0}-\u{1FAC5}\u{1FAE0}-\u{1FAF8}\u{263A}\u{2639}\u{26F9}\u{270A}-\u{270D}\u{1F385}\u{1F3C2}-\u{1F3C4}\u{1F3C7}\u{1F3CA}-\u{1F3CC}][\u{FE0F}\u{1F3FB}-\u{1F3FF}]*(?:\u{200D}[\u{2000}-\u{3300}\u{1F000}-\u{1FAFF}]\u{FE0F}?)*/gu;
const noLiving = t => String(t).replace(LIVING_RE, '').replace(/ {2,}/g, ' ').trim() || '•';
function cleanKeys(m) {
  if (!m || !Array.isArray(m.inline_keyboard)) return m;
  return { ...m, inline_keyboard: m.inline_keyboard.map(r => r.map(b => ({ ...b, text: noLiving(b.text) }))) };
}
function clean(method, body) {
  if (body && body.reply_markup) body = { ...body, reply_markup: cleanKeys(body.reply_markup) };
  if (body && (method === 'sendMessage' || method === 'editMessageText') && typeof body.text === 'string') body = { ...body, text: noEmoji(body.text) || '…' };
  if (body && typeof body.caption === 'string') body = { ...body, caption: noEmoji(body.caption) };
  return body;
}
// مثل tg لكن يعيد جواب تيليجرام كاملًا (ok و description)
async function tgr(env, method, body) {
  try {
    const r = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/${method}`, {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(clean(method, body || {})),
    });
    return await r.json();
  } catch (e) { return { ok: false, description: String(e) }; }
}
async function tg(env, method, body) {
  body = clean(method, body);
  if (env.OUT) { env.OUT.push({ method, text: body.text || '', keys: ((body.reply_markup || {}).inline_keyboard || []).map(r => r.map(b => b.text)) }); return { message_id: 1 }; }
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
// The strongest Gemini first; when its daily share runs out, the lighter
// ones; then Cloudflare's model; and with none, the bot gives plain results.
// Strongest first; the names Google offers this key (checked through /api/models).
const GEMINI_MODELS = ['gemini-pro-latest', 'gemini-3.1-pro-preview', 'gemini-3.8-flash', 'gemini-3.7-flash',
  'gemini-3.6-flash', 'gemini-3.5-flash', 'gemini-flash-latest', 'gemini-3.5-flash-lite', 'gemini-flash-lite-latest'];
const LIGHT_MODELS = ['gemini-3.5-flash-lite', 'gemini-flash-lite-latest', 'gemini-3.1-flash-lite'];
// A model that refused (no quota, or not offered) is skipped for a while.
const DOWN = new Map();

async function llm(env, prompt, max = 700, light = false, cfOnly = false) {
  const t0 = Date.now();
  const t = await llm0(env, prompt, max, light, cfOnly);
  if (t) { env.aiMs = (env.aiMs || 0) + (Date.now() - t0); env.aiN = (env.aiN || 0) + 1; }
  return t;
}
async function llm0(env, prompt, max = 700, light = false, cfOnly = false) {
  // Every reply must be sent within about 25 seconds; leave time for Cloudflare.
  const left = () => (env.END || Date.now() + 60000) - Date.now();
  env.LAST = '';
  if (env.GEMINI_KEY && !cfOnly) {
    const models = env.GEMINI_MODEL ? [env.GEMINI_MODEL] : light ? LIGHT_MODELS : GEMINI_MODELS;
    for (const model of models) {
      if ((DOWN.get(model) || 0) > Date.now()) continue;
      if (left() < (light ? 6000 : 11000)) break;
      try {
        const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
          method: 'POST',
          headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY },
          signal: AbortSignal.timeout(Math.max(3000, Math.min(light ? 8000 : 20000, left() - (light ? 3000 : 8000)))),
          body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], generationConfig: { temperature: 0.2 } }),
        });
        const j = await r.json();
        const c = j.candidates && j.candidates[0];
        const t = c && c.content && c.content.parts ? c.content.parts.filter(x => !x.thought).map(x => x.text || '').join('') : '';
        if (t) { env.LAST = model; if (env.OUT) env.OUT.push({ method: 'model', text: model, keys: [] }); return t; }
        const code = j.error && j.error.code;
        DOWN.set(model, Date.now() + (code === 404 ? 86400000 : code === 429 ? 300000 : 60000));
        console.log('gemini', model, JSON.stringify(j).slice(0, 200));
        if (env.OUT) env.OUT.push({ method: 'model-error', text: model + ': ' + JSON.stringify(j).slice(0, 160), keys: [] });
      } catch (e) {
        DOWN.set(model, Date.now() + 120000);
        console.log('gemini', model, String(e));
      }
    }
  }
  if (env.AI && left() > 3000) {
    try {
      env.LAST = 'cloudflare';
      if (env.OUT) env.OUT.push({ method: 'model', text: 'cloudflare', keys: [] });
      const r = await env.AI.run(env.AI_MODEL || '@cf/meta/llama-3.3-70b-instruct-fp8-fast', {
        messages: [{ role: 'user', content: prompt }], max_tokens: max, temperature: 0.2,
      });
      const t = r && (r.response || (r.choices && r.choices[0] && r.choices[0].message && r.choices[0].message.content));
      if (t) return typeof t === 'string' ? t : JSON.stringify(t);
    } catch (e) {
      console.log('cf', String(e));
    }
  }
  return '';
}

async function ask(env, text) {
  // The question is also turned into other short wordings.
  if (!env.GEMINI_KEY && !env.AI) return [];
  const t = await llm(env,
    'شخص يبحث في دروس وخطب ومقالات شيخ سلفي يمني. حوّل طلبه إلى عبارات بحث قصيرة (كلمتان إلى أربع) ' +
    'يُحتمل أن ترد بلفظها في كلام الشيخ، بمرادفات وصيغ مختلفة. أعد مصفوفة JSON فيها أربع عبارات على الأكثر ولا شيء غيرها.\n' +
    'الطلب: ' + text, 200, true);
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

// ---- greetings and small talk, answered without searching ----------------------
const SMALL = [
  [/^(ال)?سلام عليكم|^السلام$/, 'وعليكم السلام ورحمة الله وبركاته 🌿\nأهلًا بك. اكتب سؤالك أو ما تبحث عنه في كلام الشيخ، أو اختر من القائمة.'],
  [/^(هلا|اهلا|أهلا|مرحبا|مرحبًا|هاي|صباح|مساء)/, 'أهلًا وسهلًا بك 🌿\nاكتب سؤالك أو ما تبحث عنه في كلام الشيخ، أو اختر من القائمة.'],
  [/^(كيف حالك|كيف الحال|كيفك|شلونك|كيف انت|كيف أنت|كيف حالكم)/, 'الحمد لله بخير، وأسأل الله أن تكون بخير 🌿\nبماذا أخدمك؟ اكتب سؤالك أو ما تبحث عنه في كلام الشيخ.'],
  [/^(شكرا|شكرًا|جزاك الله|جزاكم الله|بارك الله|الله يجزاك|يعطيك العافيه|يعطيك العافية)/, 'وإياك، بارك الله فيك 🌿\nإن احتجت شيئًا آخر فاكتبه.'],
  [/^(من انت|من أنت|ما انت|ما أنت|وش انت|ايش انت)/, 'أنا بوت البحث في دروس الشيخ سلمان بن صالح العماد حفظه الله وصوتياته ومقالاته.\nأبحث لك في كلامه، وأجمع لك ما قاله بالذكاء الاصطناعي مع الصوتية والدقيقة.'],
];
function smallTalk(text) {
  const t = text.replace(/[؟?!.،,]+/g, ' ').replace(/\s+/g, ' ').trim();
  if (t.split(' ').length > 6) return null;
  for (const [re, reply] of SMALL) if (re.test(t)) return reply;
  return null;
}

const ABOUT_RE = /(من هو|نبذة|ترجمة|تعريف|عرفني|عرّفني).{0,25}(الشيخ|سلمان|العماد)/;
const ABOUT = 'الشيخ سلمان بن صالح العماد حفظه الله.\n\n' +
  'تجد في هذا البوت دروسه وشروحه وخطبه ومقالاته، مرتبة على الأبواب والسلاسل.\n\n' +
  '🌐 موقعه: https://sh-salman.com\n📣 قناته في تيليجرام: https://t.me/salmansalehalemad';

// The sheikh's own biography, as he wrote it on sh-salman.com («الترجمة»).
const BIO = "بسم الله الرحمن الرحيم\n الحمد لله، وأشهد ألا إله إلا الله وحده لا شريك له، وأشهد أن محمداً عبده ورسوله صلى الله عليه وسلم.\nأما بعد:\n فقد تكرَّر الطلب من بعض المحبِّين - حفظهم الله - أن أُعرِّف باسمي وبلدتي وطلبي للعلم وما يتَّصل بذلك، وقد اعتذرتُ مراراً\nفاستجابةً لطلب الإخوة، ورغبةً في بيان نعمة الله عليَّ في طلب العلم، أذكر هذا باختصار لما سبق، ومن باب التحدّث بنعمة الله، والله المستعان.\nفأقول وبالله التوفيق:\nأنا الفقير إلى الله: سلمان بن صالح بن حسين بن أحمد العماد - غفر الله له ولوالديه ولجميع المسلمين -، من محافظة ذمار - وصاب العالي - مخلاف جعفر - قرية (دِي شُراحة).\nانتقل جدي حسين بن أحمد العماد - رحمه الله - إلى بني حفص قرية (القُوبل)، وفيها وُلدتُ عام 1408هـ الموافق 1988م،\nوتلقَّيت الدراسة في مرحلة الابتدائي والمتوسط،\nثم شاء الله بفضله أن ألتحق بطلب العلم، ولم أكمل الدراسة النظامية،\nفرحلت بإذن وتشجيع من والدي - رحمه الله رحمة واسعة وأسكنه الفردوس الأعلى من الجنة -، وبرفقة أخي الأكبر فؤاد - حفظه الله ورعاه -، وقد كان السبب بعد الله في طلبي للعلم، وشجَّعني برأيه وماله،\nفأخذني إلى معبر عام 1423هـ – زمن العافية –، نسأل الله أن يردَّهم إلى الحق والسُّنة ردًّا جميلاً.\n وفيها حفظتُ القرآن، وأخذتُ بعض الدروس، وتعلَّمتُ الخِطابة،\nثم انتقلتُ بعد موت الإمام المصلح الكبير مقبل بن هادي الوادعي - رحمه الله - إلى دار الحديث بدماج برفقة أخي الأكبر أيضاً حفظه الله.\n حضرتُ دروس شيخنا العلامة المحدث يحيى بن علي الحجوري - حفظه الله - العامة والخاصَّة، وأكملنا معه عدداً من الكتب بحمد الله، وكان بي ودوداً رحيماً، جزاه الله عني خير الجزاء.\n إضافةً إلى ما نتلقّاه في الدار من الدروس الخاصة عن المشايخ الأجلاء جزاهم الله خيراً، وعامة مشايخنا الذين لديهم الآن دور حديث عامرة هم ممن استفدتُ منهم، حفظهم الله تعالى.\n يسر الله وله الحمد والمنة في تلك الدار المباركة (دار الحديث بدماج )حفظ بعض المتون الحديثية والعلميةنسأل الله القبول والمزيد من فضله .\n فبقيتُ في دار الحديث بدماج إلى بعد الحصار الأول عام 1433هـ.\n ثم يسَّر الله لي الدخول إلى المملكة العربية السعودية عام 1439هـ، فالتحقت بدروس بعض المشايخ والعلماء في الحرم المكي، ومن أشهرهم وأجلهم فضيلة شيخنا العلامة المتفنِّن محمد بن علي آدم الإتيوبي – رحمه الله –، وهو أكثر من حضرتُ له، وأجازني بثبته المسمى: \"مواهب الصمد لعبده محمد في أسانيد كتب العلم الممَجَّد\"، عليها ختمه وتوقيعه في (١٤٤٠/٢/٧هـ).\n وفضيلة الشيخ العلامة سعد بن ناصر الشثري – حفظه الله –، وفضيلة الشيخ عبد الرحمن العجلان – رحمه الله –، وسماحة الشيخ صالح بن عبد الله بن حميد إمام وخطيب المسجد الحرام - حفظه الله -، كانت له دروس في مؤخرة صحن المطاف بعد صلاة الفجر، وغيرهم.\n وهكذا يسَّر الله بحضور عدد من الدروس للعلامة الإمام (المفتي حاليا)صالح بن فوزان الفوزان - حفظه الله - في مسجد سماحة الشيخ عبد العزيز بن باز رحمه الله بالعزيزة، والتقيت به في الرياض أيضاً في زيارة مع بعض طلبة العلم.\n وفي المدينة النبوية بقيتُ فترة، وحضرتُ لعدد من العلماء والمشايخ، أجلُّهم محدث المدينة وعالمها العلامة عبد المحسن العباد البدر – حفظه الله –، وشيخنا المقرئ علي بن عبد الرحمن الحذيفي - حفظه الله -، وشيخنا العلامة عبد العزيز الراجحي – حفظه الله –، حضرتُ له درس فتح المجيد شرح كتاب التوحيد، وحضرتُ لغيرهم.\n والتحقتُ بحلقات المتون العلمية في المسجد النبوي الشريف، فحفظتها وأُجِزت فيها بحمد الله.\n وفي هذه الفترة، لما فتح شيخنا العلامة يحيى بن علي الحجوري - حفظه الله - دروساً في مسجد التقوى ببطحاء قريش، حضرتُ كثيراً منها، في شرح المنتقى لابن الجارود، وتفسير ابن كثير - رحمه الله -،\nوقرأتُ عليه في هذه الفترة منظومتي \"الألفية المكيَّة في المهمات الفقهية\" كاملة إلا ما زدتُه فيها بعد ذلك، وبعض المنظومات الأخرى، وقد أفادني كثيراً وأكرمني بوقته، حفظه الله تعالى.\n ومن مشايخي الأجلاء الذين التقيتُ بهم واستفدتُ منهم كثيراً ولا زلتُ، فضيلة الشيخ العلامة المحدث سليم بن عيد الهلالي - حفظه الله ورعاه -.\n والتقيتُ وحضرتُ لفضيلة الشيخ إبراهيم بن أحمد بن عبد الله ظفراني - حفظه الله - في مسجده وبيته في جازان عام (1446هـ)، وكتب لي إجازة عليها ختمه بأسانيد الكتب الستة إلى مصنفيها، عن شيخه العلامة أحمد بن يحيى النجمي - رحمه الله -.\n هذا مجمل ما يتعلق باسمي ونسبي وطلبي للعلم، ولا زلتُ في الطلب وبحاجة ماسَّة إليه.\n نسأل الله أن يكرمني بالعلم النافع والعمل الصالح، وأن يغفر لي ولوالدي ولمشايخي، ويجزيهم جميعاً عني خير الجزاء،\nوأسأل الله الثبات على الإسلام والسُّنة حتى الممات، وأن يجعل ما مضى خالصًا لوجهه الكريم، وأن يعفو عن التقصير والزلل، وصلى الله على نبينا محمد وعلى آله وصحبه أجمعين، والحمد لله رب العالمين.\nوكتبه/\nأبو سليمان سلمان بن صالح العماد\nالخميس (24 / ربيع الآخر / 1447هـ)";

// Questions about the sheikh himself are answered only from his biography.
async function aboutAnswer(env, q) {
  if (!env.GEMINI_KEY && !env.AI) return '';
  const t = await llm(env,
    'هذه ترجمة الشيخ سلمان بن صالح العماد كتبها بنفسه. كلمة «الشيخ» في السؤال يُقصد بها الشيخ سلمان العماد نفسه، لا أحد مشايخه. أجب عن سؤال السائل منها فقط، بالعربية الفصحى، بجواب قصير واضح (من سطر إلى ستة أسطر).\n' +
    '- لا تضف أي معلومة ليست في الترجمة، ولا تخمّن.\n' +
    '- إن لم يكن الجواب في الترجمة فاكتب فقط: لا جواب\n' +
    '- اذكر المشايخ بأسمائهم كما في الترجمة، مع الدعاء لهم كما فيها (حفظه الله / رحمه الله).\n' +
    'الترجمة:\n' + BIO + '\n\nالسؤال: ' + q, 600);
  const a = (t || '').trim();
  return !a || /لا جواب/.test(a.slice(0, 30)) ? '' : a;
}

// What the person wants, before any search: a greeting, something about the
// sheikh, something about the bot, a question, a word to search for, or not clear.
async function intent(env, text) {
  if (!env.GEMINI_KEY && !env.AI) return { kind: 'search', words: [] };
  const t = await llm(env,
    'أنت تفهم رسائل المستخدمين لبوت يبحث في دروس الشيخ سلمان بن صالح العماد (شيخ سلفي يمني) وصوتياته ومقالاته.\n' +
    'صنّف الرسالة إلى نوع واحد:\n' +
    'greet: تحية أو شكر أو كلام عادي لا يُبحث عنه (مثل: كيف حالك، السلام عليكم، جزاك الله خيرا، تمام).\n' +
    'sheikh: سؤال عن الشيخ نفسه: من هو، اسمه، نسبه، بلده، مولده، مشايخه ومن درس عندهم، طلبه للعلم، رحلاته، إجازاته (مثل: من الشيخ، من هو الشيخ، من مشايخه، هل درس عند الحجوري).\n' +
    'bot: سؤال عن البوت وكيف يُستعمل.\n' +
    'question: سؤال علمي أو شرعي يريد جوابه من كلام الشيخ (مثل: ما حكم الأضحية، كيف يرد على الصوفية).\n' +
    'search: كلمة أو عبارة يريد البحث عنها في الدروس (مثل: الرد على الرافضة، صلاة العيد، شرح الأربعين).\n' +
    'unclear: رسالة لا يتبيّن مقصودها.\n' +
    'وأعطِ أيضاً حتى أربع عبارات بحث قصيرة (كلمتان إلى أربع) بمرادفات يُحتمل أن ترد في كلام الشيخ، إن كان النوع question أو search.\n' +
    'أعد JSON فقط بهذا الشكل: {"kind":"...","words":["..."]}\n' +
    'الرسالة: ' + text, 200, true);
  try {
    const m = (t || '').match(/\{[\s\S]*\}/);
    const j = JSON.parse(m ? m[0] : t);
    const kinds = ['greet', 'sheikh', 'bot', 'question', 'search', 'unclear'];
    return { kind: kinds.includes(j.kind) ? j.kind : 'search',
      words: Array.isArray(j.words) ? j.words.filter(x => typeof x === 'string' && x.trim()).slice(0, 4) : [] };
  } catch (e) {
    return { kind: 'search', words: [] };
  }
}

// A button that searches the lessons for the person's own words.
function findKey(text) {
  let q = text.replace(/\|/g, ' ').trim();
  while (new TextEncoder().encode('q|' + q).length > 64) q = q.slice(0, -1);
  return 'q|' + q;
}

const HOME = [{ text: '🏠 القائمة والأبواب', callback_data: 'M|0' }];
const WHO = [{ text: '🔹 التعريف بالشيخ', callback_data: 'W|0' }];
const SHORT_BIO = 'الشيخ أبو سليمان سلمان بن صالح بن حسين العماد حفظه الله، من محافظة ذمار في اليمن، وُلد عام 1408هـ (1988م).\n\n' +
  'حفظ القرآن في معبر، ثم انتقل إلى دار الحديث بدماج فحضر دروس شيخه العلامة يحيى بن علي الحجوري حفظه الله العامة والخاصة، وبقي فيها إلى عام 1433هـ.\n\n' +
  'ثم حضر في الحرمين لعدد من العلماء، أكثرهم العلامة محمد بن علي آدم الإتيوبي رحمه الله وأجازه بثبته، ومنهم العلامة صالح الفوزان، والعلامة عبد المحسن العباد، والشيخ سعد الشثري، والشيخ عبد العزيز الراجحي، وغيرهم. ومن مشايخه أيضاً الشيخ سليم بن عيد الهلالي حفظهم الله.\n\n' +
  '🌐 ترجمته كاملة في موقعه: https://sh-salman.com\n📣 قناته في تيليجرام: https://t.me/salmansalehalemad';

const isQuestion = t => /[؟?]/.test(t) || /^(ما|ماذا|هل|كيف|لماذا|متى|أين|اين|حكم|من)\s/.test(t.trim());
const esc = t => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
// The model's **bold** and *italic* marks become Telegram's own bold and italic.
const html = t => esc(t)
  .replace(/^#+\s*/gm, '')
  .replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>')
  .replace(/(^|[^*])\*([^*\n]+)\*/g, '$1<i>$2</i>')
  .replace(/^\s*[-*]\s+/gm, '• ')
  .replace(/^الخلاصة:/m, '<b>الخلاصة:</b>');

async function onText(env, chat, text, forced) {
  const reply = smallTalk(text);
  if (reply && !forced) return say(env, chat, reply, [HOME]);
  if (!forced && !env.OUT) {
    const rr = await ruleReply(env, text);
    if (rr) return say(env, chat, cut(rr, 4000), [HOME]);
  }
  if (norm(text).length < 2) return say(env, chat, 'اكتب ما تبحث عنه، مثل: حكم الأضحية، أو: الرد على الصوفية.');
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const plain = text.replace(/[ًٌٍَُِّْـ]/g, '');
  let it = forced ? { kind: forced, words: [] } : ABOUT_RE.test(plain) ? { kind: 'sheikh', words: [] } : await intent(env, text);
  if (it.kind === 'greet') {
    return say(env, chat, 'أهلًا بك 🌿\nاكتب سؤالك أو ما تبحث عنه في كلام الشيخ، أو اختر من القائمة.', [HOME]);
  }
  if (it.kind === 'bot') return say(env, chat, HELLO, [HOME]);
  if (it.kind === 'sheikh') {
    // «من الشيخ؟» and the like: the fixed introduction, never a guess.
    const general = /^(من|مين|منو|وش|ايش)?\s*(هو)?\s*(الشيخ|سلمان|العماد|عرف(ني)?\s*بالشيخ|التعريف بالشيخ|نبذة عن الشيخ|ترجمة الشيخ)\s*(سلمان)?\s*(العماد)?$/.test(plain.replace(/[؟?!.،]/g, '').trim());
    const a = general ? '' : await aboutAnswer(env, text);
    const body = a ? `🔹 ${a}\n\n🌐 ترجمة الشيخ كاملة في موقعه: https://sh-salman.com` : SHORT_BIO;
    return say(env, chat, body, [[{ text: `🔎 ابحث عن «${cut(text, 24)}» في الدروس`, callback_data: findKey(text) }], HOME]);
  }
  if (it.kind === 'unclear') {
    return say(env, chat, `لم يتبيّن لي مقصودك من «${cut(text, 80)}».\nماذا تريد؟`, [
      [{ text: '🔎 أبحث عن هذا في كلام الشيخ', callback_data: findKey(text) }], WHO, HOME]);
  }
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const hits = await collect(env, text, it.words);
  const whole = await seriesFor(env, text);
  const seriesRows = whole.map(s => [{ text: `📂 سلسلة: ${cut(bare(s.sec), 44)} (${s.c})`, callback_data: `S|${s.j}|0` }]);
  if (!hits.length) {
    return say(env, chat, `لم أجد شيئًا في دروس الشيخ عن «${cut(text, 80)}».\nجرّب كلمات أقل أو لفظًا آخر، أو اختر من القائمة.`,
      [...seriesRows, [{ text: '🏠 القائمة والأبواب', callback_data: 'M|0' }]]);
  }
  // The AI answer only for a real question (two words or more, or a question).
  let g = { answer: '', used: [] };
  if ((env.GEMINI_KEY || env.AI) && (it.kind === 'question' || isQuestion(text))) {
    await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
    g = await gather(env, text, hits);
  }
  const top = hits.slice(0, 8);
  const rows = [...seriesRows, ...top.map((h, i) => {
    const tail = h.at > 0 ? ` ⏱ ${clock(h.at)}` : '';
    return [{ text: `[${i + 1}] ${ICON[h.kind]} ${cut(bare(h.title), 48 - tail.length)}${tail}`, callback_data: `o|${h.n}|${h.at}` }];
  }), [{ text: '🏠 القائمة والأبواب', callback_data: 'M|0' }]];
  if (!g.answer) {
    return say(env, chat,
      `نتائج البحث عن «${cut(text, 80)}» في دروس الشيخ:\n🎧 صوتية   📝 مقالة   ⏱ الدقيقة التي ورد فيها الكلام\nاضغط على ما تريد، ثم اختر: الصوتية، أو التفريغ، أو كليهما.`, rows);
  }
  const warn = '<b>⚠️ تنبيه: هذا جمعٌ آليّ بالذكاء الاصطناعي من كلام الشيخ، وقد يخطئ؛ والمرجع كلام الشيخ نفسه في الدروس أدناه.</b>';
  const refs = top.map((h, i) => `[${i + 1}] ${cut(bare(h.title), 60)}${h.at > 0 ? ' ⏱ ' + clock(h.at) : ''}`).join('\n');
  const body = `💡 <b>من كلام الشيخ عن «${esc(cut(text, 80))}»:</b>\n\n${html(cut(g.answer, 2600))}\n\n${esc(refs)}\n\n${warn}\n\nهل تريد أحد هذه الدروس؟ اضغط عليه، ثم اختر: الصوتية، أو التفريغ، أو كليهما.`;
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text: body, parse_mode: 'HTML', disable_web_page_preview: true,
    reply_markup: { inline_keyboard: rows } });
  if (!ok) return say(env, chat, cut(`💡 من كلام الشيخ عن «${cut(text, 80)}»:\n\n${g.answer}\n\n${refs}\n\n⚠️ تنبيه: هذا جمع آلي بالذكاء الاصطناعي، وقد يخطئ.`, 4000), rows);
}

// ---- one item -------------------------------------------------------------

// A video of the same lesson on the sheikh's YouTube channel, when there is one.
async function videoOf(env, title) {
  let rows = [];
  try { rows = (await env.DB.prepare('SELECT k, url FROM vid').all()).results; } catch (e) { return null; }
  const k = norm(title);
  if (k.length < 6) return null;
  const hit = rows.find(r => r.k === k) || rows.find(r => r.k.length >= 12 && (k.includes(r.k) || r.k.includes(k)));
  return hit ? hit.url : null;
}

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
  if (it.pieces) keys.push([{ text: '🎧📄 كلاهما: الصوتية والتفريغ', callback_data: `b|${n}` }]);
  if (it.pieces && at < 0) keys.push([{ text: '📖 قراءة التفريغ هنا', callback_data: `r|${n}|0` }]);
  const v = await videoOf(env, it.title);
  if (v) keys.push([{ text: '🎬 الفيديو في يوتيوب', url: v }]);
  if (!it.pieces) text += '\n\nهذه الصوتية لم تُفرَّغ بعد.';
  if (await role(env, chat)) keys.push([{ text: '📅 أضفه لقائمة الدرس اليومي', callback_data: `x:dl:qadd:${n}` }]);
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
  form.append('caption', cut('📄 ' + it.title, 900) + '\n\n⚠️ هذا تفريغ آلي قد يخطئ، والمرجع صوت الشيخ في الصوتية.');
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
  keys.push([{ text: '🎧 اضغط هنا لاستماع الصوتية', callback_data: `a|${n}` }]);
  keys.push([{ text: '📄 التفريغ كاملًا', callback_data: `t|${n}` }, { text: '🏠 القائمة', callback_data: 'M|0' }]);
  const listen = it.url ? `\n\n🔵 <a href="${esc(it.url)}">اضغط هنا لاستماع الصوتية</a> (من الدقيقة ${clock(c.at)})` : '';
  const text = `📖 <b>${esc(it.title)}</b>\n\n${esc(cut(lined(c.raw).join('\n'), 3300))}${listen}\n\n` +
    '<b>⚠️ هذا تفريغ آلي قد يخطئ، والمرجع صوت الشيخ في الصوتية.</b>';
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text, parse_mode: 'HTML', disable_web_page_preview: true,
    reply_markup: { inline_keyboard: keys } });
  if (ok) return ok;
  return say(env, chat, cut(`📖 ${it.title}\n\n${lined(c.raw).join('\n')}`, 3800) + '\n\n⚠️ هذا تفريغ آلي قد يخطئ، والمرجع صوت الشيخ في الصوتية.', keys);
}

async function article(env, chat, it) {
  if (await role(env, chat)) await say(env, chat, 'للمشرفين:', [[{ text: '📅 أضفه لقائمة الدرس اليومي', callback_data: `x:dl:qadd:${it.n}` }]]);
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


// ---- the topics menu (/start) --------------------------------------------

// Each series (list) of the sheikh's recordings belongs to one topic.
const TOPICS = [
  ['العقيدة والتوحيد', /توحيد|الإيمان|اعتقاد|إعتقاد|عقيد|السنه|السنة|الجاهليه|الجاهلية|صريح|أصول|اصول|القواعد الأربع|اللامية|الفتن/],
  ['الردود', /الردود|الرد على|ردود/],
  ['الفقه وأحكامه', /الفقه|الفقهي|صلاة|الصلاة|الوضوء|الصيام|الصائمين|الزكاة|الحج|الجنائز|احكام|أحكام/],
  ['التفسير وعلوم القرآن', /تفسير|القرآن|الآيات|تلاوة|الجزري|المصحف|تحفة الأطفال/],
  ['الحديث وشروحه', /الأربعين|الأربيعن|النووية|بلوغ المرام|الحديث/],
  ['الآداب والرقائق', /أدب|ادب|الآداب|الاداب|الأخلاق|الداء والدواء|الوابل|الكبائر|روضة|تائية|غرر/],
  ['السيرة والتاريخ', /سيره|سيرة|الخلفاء|البريه|البرية|أعلام النبلاء/],
  ['اللغة العربية', /الأجرومي|الاجرومي|الآجرومي|بلاغة|بلاغه|النحو|متممة|التصريف/],
  ['الخطب', /^الخطب/],
  ['المحاضرات والكلمات', /المحاضرات|الكلمات|النصائح|كلمة/],
];
const OTHER = 'دروس أخرى';
const WRITTEN = 'المقالات والفتاوى';
function topicOf(sec, kind) {
  if (kind !== 'a') return WRITTEN;
  for (const [name, re] of TOPICS) if (re.test(sec)) return name;
  return OTHER;
}
const TOPIC_NAMES = [...TOPICS.map(t => t[0]), WRITTEN, OTHER];
const TOPIC_ICON = ['📘', '🛡', '⚖️', '📖', '📜', '🌿', '🕌', '✏️', '🎙', '💬', '📝', '📚'];

async function series(env) {
  const rows = (await env.DB.prepare(
    "SELECT sec, kind, count(*) AS c FROM item WHERE sec != '' GROUP BY sec, kind ORDER BY sec").all()).results;
  return rows.map((r, j) => ({ j, sec: r.sec, kind: r.kind, c: r.c, topic: topicOf(r.sec, r.kind) }));
}

const MENU_TEXT = 'السلام عليكم ورحمة الله وبركاته\n\n' +
  'هذا بوت دروس الشيخ سلمان بن صالح العماد حفظه الله وصوتياته ومقالاته.\n\n' +
  '• اختر بابًا من الأبواب لتصل إلى دروسه.\n' +
  '• أو اكتب سؤالك أو ما تبحث عنه، مثل: «الرد على الصوفية» أو «حكم الأضحية»، فيأتيك الجواب من كلام الشيخ، ' +
  'ثم الدروس التي تكلّم فيها مع الدقيقة.\n\n' +
  'التفريغ آلي وقد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.';

// The series whose names hold the words asked about (e.g. «الردود على الصوفية»).
async function seriesFor(env, text) {
  const tokens = tokensOf(text).filter(t => !/^(ال)?(رد|ردود|درس|دروس|شرح)$/.test(t));
  if (!tokens.length) return [];
  return (await series(env)).filter(s => {
    const name = norm(s.sec);
    return tokens.every(t => name.includes(t));
  }).slice(0, 3);
}

async function menuKeys(env) {
  await loadLayout(env);
  return topicKeys();
}

// All the sheikh's series of lessons (his courses), the longest first.
async function allSeries(env, chat, msg, page) {
  const list = (await series(env)).filter(s => s.kind === 'a' && s.c >= 3 && !/^(الخطب|المحاضرات|الكلمات)/.test(s.sec))
    .sort((a, b) => b.c - a.c);
  const per = 10, pages = Math.max(1, Math.ceil(list.length / per));
  page = Math.min(Math.max(0, page), pages - 1);
  const keys = list.slice(page * per, page * per + per)
    .map(s => [{ text: `${cut(bare(s.sec), 48)} (${s.c})`, callback_data: `S|${s.j}|0` }]);
  const nav = [];
  if (page < pages - 1) nav.push({ text: 'التالي ◀', callback_data: `A|${page + 1}` });
  if (page > 0) nav.push({ text: '▶ السابق', callback_data: `A|${page - 1}` });
  if (nav.length) keys.push(nav);
  keys.push([{ text: '🏠 الأبواب', callback_data: 'M|0' }]);
  return show(env, chat, msg, `📚 السلاسل العلمية والدورات (${list.length})\nالصفحة ${page + 1} من ${pages} · بين القوسين عدد الدروس\n\nاختر السلسلة:`, keys);
}

// Shows a page in the same message when it came from a button.
async function show(env, chat, msg, text, keys) {
  if (msg) {
    const ok = await tg(env, 'editMessageText', {
      chat_id: chat, message_id: msg, text, disable_web_page_preview: true,
      reply_markup: { inline_keyboard: keys },
    });
    if (ok) return ok;
  }
  return say(env, chat, text, keys);
}

async function menu(env, chat, msg) {
  return show(env, chat, msg, await welcomeText(env), await menuKeys(env));
}

async function topic(env, chat, msg, t) {
  const name = TOPIC_NAMES[t];
  if (!name) return menu(env, chat, msg);
  const list = (await series(env)).filter(s => s.topic === name);
  if (list.length === 1) return lessons(env, chat, msg, list[0].j, 0);
  const keys = list.map(s => [{ text: `${cut(bare(s.sec), 50)} (${s.c})`, callback_data: `S|${s.j}|0` }]);
  keys.push([{ text: '🏠 الأبواب', callback_data: 'M|0' }]);
  return show(env, chat, msg, `${TOPIC_ICON[t]} ${name}\n\nاختر السلسلة:`, keys);
}

// The number of a lesson in its title, to keep a series in order.
function lessonNo(title) {
  const m = (title || '').replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 0x660)).match(/\d+/);
  return m ? parseInt(m[0], 10) : 1e9;
}

// A lesson's title without the series name it repeats («الدرس ( 3 ) من شرح …»).
function shortTitle(title, sec) {
  const t = bare(title).trim();
  const i = t.lastIndexOf(' من ');
  if (i < 6) return t;
  const rest = norm(t.slice(i + 4)).split(' ').filter(w => w.length > 2);
  const own = new Set(norm(sec).split(' '));
  const shared = rest.filter(w => own.has(w)).length;
  return rest.length >= 2 && shared / rest.length >= 0.6 ? t.slice(0, i).replace(/[\s(]+$/, '') : t;
}

const PAGE = 8;
async function lessons(env, chat, msg, j, page) {
  const s = (await series(env)).find(x => x.j === j);
  if (!s) return menu(env, chat, msg);
  let rows = (await env.DB.prepare('SELECT n, kind, title FROM item WHERE sec = ?1 AND kind = ?2')
    .bind(s.sec, s.kind).all()).results;
  const numbered = rows.filter(r => lessonNo(r.title) < 1e9).length > rows.length / 2;
  rows.sort(numbered ? (a, b) => lessonNo(a.title) - lessonNo(b.title) || a.n - b.n : (a, b) => b.n - a.n);
  const pages = Math.max(1, Math.ceil(rows.length / PAGE));
  page = Math.min(Math.max(0, page), pages - 1);
  const keys = rows.slice(page * PAGE, page * PAGE + PAGE)
    .map(r => [{ text: `${ICON[r.kind]} ${cut(shortTitle(r.title, s.sec), 56)}`, callback_data: `o|${r.n}|-1` }]);
  const nav = [];
  if (page < pages - 1) nav.push({ text: 'التالي ◀', callback_data: `S|${j}|${page + 1}` });
  if (page > 0) nav.push({ text: '▶ السابق', callback_data: `S|${j}|${page - 1}` });
  if (nav.length) keys.push(nav);
  const t = TOPIC_NAMES.indexOf(s.topic);
  if (s.kind === 'a' && await role(env, chat)) {
    const gi = (await series(env)).filter(x => x.kind === 'a' && x.c >= 2).findIndex(x => x.sec === s.sec);
    if (gi >= 0) keys.push([{ text: '📅 أرسلها يوميًا للقنوات والمجموعات', callback_data: `x:dl:set:${gi}` }]);
  }
  keys.push([{ text: `↩ ${s.topic}`, callback_data: `T|${t}` }, { text: '🏠 الأبواب', callback_data: 'M|0' }]);
  return show(env, chat, msg,
    `📂 ${s.sec}\n${rows.length} ${s.kind === 'a' ? 'درسًا' : 'مقالة'} · الصفحة ${page + 1} من ${pages}\n\nاختر الدرس:`, keys);
}

// ---- the app's search (JSON) ------------------------------------------------
const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET, POST, OPTIONS',
  'access-control-allow-headers': 'authorization, content-type, range, *',
};
const json = (obj, status = 200) => new Response(JSON.stringify(obj), {
  status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=300', ...CORS },
});

// Passages inside one series where the words are said (or its first lessons).
async function searchIn(env, text, sec, limit) {
  const tokens = tokensOf(text);
  const found = new Map();
  for (const m of matches(tokens)) {
    let rows = [];
    try {
      rows = (await env.DB.prepare(
        'SELECT ft.rowid AS id, c.item AS n, c.at AS at FROM ft JOIN chunk c ON c.id = ft.rowid JOIN item i ON i.n = c.item ' +
        'WHERE ft MATCH ?1 AND i.sec = ?2 AND c.at >= 0 ORDER BY bm25(ft, 12.0, 1.0) LIMIT 40').bind(m, sec).all()).results;
    } catch (e) { console.log('in', String(e)); }
    for (const r of rows) if (!found.has(r.n) && found.size < limit) found.set(r.n, r);
    if (found.size >= limit) break;
  }
  if (!found.size) {
    const rows = (await env.DB.prepare(
      'SELECT c.id AS id, c.item AS n, c.at AS at FROM chunk c JOIN item i ON i.n = c.item ' +
      'WHERE i.sec = ?1 AND c.at >= 0 AND c.id % 2000 = 1 ORDER BY c.item LIMIT ?2').bind(sec, limit).all()).results;
    for (const r of rows) found.set(r.n, r);
  }
  if (!found.size) return [];
  const ns = [...found.keys()];
  const items = (await env.DB.prepare(
    `SELECT n, id, kind, title, sec, dur, url, date FROM item WHERE n IN (${ns.map(() => '?').join(',')})`).bind(...ns).all()).results;
  const by = new Map(items.map(i => [i.n, i]));
  return ns.filter(n => by.has(n)).map(n => { const f = found.get(n), b = by.get(n); return { ...b, ...f, ref: b.id, id: f.id }; });
}

async function collect(env, q, alts = []) {
  const found = new Map();
  for (const s of await seriesFor(env, q)) {
    for (const h of await searchIn(env, q, s.sec, 4)) if (!found.has(h.n)) found.set(h.n, { h, text: q });
  }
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
    out.push({ n: h.n, cid: h.id, ref: h.ref, kind: h.kind, title: h.title, sec: h.sec, dur: h.dur, url: h.url, at, text: cut(snippet, 420) });
  }
  return out;
}

async function apiSearch(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  const alts = url.searchParams.getAll('alt').map(x => x.trim().slice(0, 120)).filter(Boolean).slice(0, 4);
  if (norm(q).length < 2) return json({ results: [] });
  return json({ results: await collect(env, q, alts) });
}

// The answer: written only from the passages found in the sheikh's lessons
// and articles. Each sentence points to the number of its passage; the
// passages it rests on are then quoted word for word with their minute.
async function fuller(env, h) {
  // A wider piece of the lesson around the found words, for a fuller answer.
  if (h.cid === undefined) return h.text;
  const c = await env.DB.prepare('SELECT raw FROM chunk WHERE id = ?1').bind(h.cid).first();
  if (!c || !c.raw) return h.text;
  if (h.kind !== 'a') return cut(c.raw, 1500);
  let segs = [];
  try { segs = JSON.parse(c.raw); } catch (e) { return h.text; }
  const i = Math.max(0, segs.findIndex(x => x[0] >= h.at) - 3);
  return cut(segs.slice(i, i + 22).map(x => x[1]).join(' '), 1500);
}

async function gather(env, q, hits) {
  const top = hits.slice(0, 8);
  if (!top.length) return { answer: '', used: [] };
  const texts = [];
  for (const h of top) texts.push(await fuller(env, h));
  const prompt = (
    (await rulesText(env)) +
    'أنت باحث شرعي متقن، تكتب لطالب علم خلاصة ما قرره الشيخ سلمان بن صالح العماد في السؤال، من المقاطع التالية فقط. افهم السؤال جيداً قبل أن تجيب.\n' +
    'تنبيه: المقاطع الصوتية تفريغ آلي لكلام مسموع، فيها كلام السائل وكلام الشيخ معاً، وفيها أخطاء في الألفاظ.\n' +
    '- إن لم يكن السؤال سؤالاً عن مسألة علمية أو دينية (مثل التحية أو الكلام العادي)، أو لم يتبيّن من المقاطع قول الشيخ فيه، فاكتب: لا جواب\n' +
    '- افهم مراد الشيخ نفسه، وفرّق بين ما يحكيه السائل أو ما ينقله الشيخ عن غيره ليردّ عليه، وبين القول الذي يقرره الشيخ. لا تنسب إلى الشيخ قولاً حكاه ليردّه.\n' +
    '- ابدأ بسطر «الخلاصة:» فيه قول الشيخ في جملة واضحة (وبالحكم إن كان السؤال عن حكم)، ثم أدلته وتعليله وتفصيله كما ذكرها.\n' +
    '- استعمل المقاطع التي يتكلم فيها الشيخ عن هذه المسألة نفسها فقط، وأهمل كل مقطع في موضوع آخر ولو ورد فيه لفظ من السؤال.\n' +
    '- اكتب بالعربية الفصحى فقرات متصلة مفهومة من فقرتين إلى ست فقرات، ولا تنسخ أسطر التفريغ كما هي، ولا تجعل كل جملة في سطر.\n' +
    '- اترك كل عبارة مضطربة أو غير مفهومة من التفريغ، ولا تذكرها.\n' +
    '- لا تضف حكماً أو معلومة أو دليلاً من عندك. انقل الآيات والأحاديث بلفظها الصحيح المعروف إن ذكرها الشيخ.\n' +
    '- ضع في آخر كل فقرة رقم المقطع الذي أخذتها منه بين قوسين مثل [2].\n' +
    '- لا تنسب كلام الشيخ إلى النبي ﷺ، ولا تنسب إلى النبي ﷺ إلا حديثاً نقله الشيخ.\n' +
    '- إن لم تجد في المقاطع كلاماً صريحاً واضحاً للشيخ في هذه المسألة نفسها، أو كانت المقاطع مضطربة لا يُفهم منها قوله، فلا تلخّص ولا تجمع أجزاء متفرقة، واكتب فقط: لا جواب\n' +
    '- الخطأ في نسبة قول إلى الشيخ أسوأ من ترك الجواب؛ فإن شككت فاكتب: لا جواب\n' +
    '- إن كان في كلامه ما يكفي لبعض الجواب فاكتبه، واختم بسطر: «وللتفصيل استمع إلى الدروس أدناه».\n' +
    'السؤال: ' + q + '\nالمقاطع:\n' +
    top.map((h, i) => `[${i + 1}] ${h.title}${h.at >= 0 ? ' (الدقيقة ' + clock(h.at) + ')' : ''}:\n${texts[i]}`).join('\n\n'));
  let t = await llm(env, prompt, 1400);
  // A light model often gives up; then the bigger Cloudflare model tries once.
  if (/لا جواب/.test((t || '').slice(0, 60)) && /lite/.test(env.LAST || '')) t = (await llm(env, prompt, 1400, false, true)) || t;
  const answer = (t || '').trim();
  if (env.OUT) env.OUT.push({ method: 'raw', text: answer.slice(0, 1500), keys: [] });
  // «لا جواب», even after «الخلاصة:», or an answer that points to no passage: no answer.
  const head = answer.replace(/[*#\s]/g, '').replace(/^الخلاصة:?/, '').slice(0, 20);
  if (!answer || /^لاجواب/.test(head) || /لا جواب/.test(answer.slice(0, 60)) || !/\[\d+\]/.test(answer) || answer.length < 60) {
    return { answer: '', used: [] };
  }
  const used = [...new Set((answer.match(/\[(\d+)\]/g) || []).map(x => parseInt(x.slice(1), 10) - 1))]
    .filter(i => i >= 0 && i < top.length);
  return { answer, used };
}

async function apiAnswer(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  if (norm(q).length < 2) return json({ answer: '', results: [] });
  const hits = await collect(env, q);
  // ai=0: the app writes the answer itself with Gemini; send it the
  // fuller passages instead.
  if (url.searchParams.get('ai') === '0') {
    const passages = [];
    for (const h of hits.slice(0, 8)) passages.push(await fuller(env, h));
    return json({ passages, results: hits });
  }
  const g = await gather(env, q, hits);
  return json({ answer: g.answer, used: g.used, results: hits });
}

// ---- telegram -------------------------------------------------------------

const HELLO = 'السلام عليكم ورحمة الله وبركاته\n\n' +
  'هذا بوت البحث في صوتيات ومقالات الشيخ سلمان بن صالح العماد حفظه الله.\n\n' +
  'اكتب ما تبحث عنه بكلمات قليلة، مثل:\n• الرد على الرافضة\n• حكم الأضحية\n• صلاة العيد\n\n' +
  'فتظهر لك النتائج أزرارًا، ومع كل صوتية الدقيقة التي ورد فيها الكلام. اضغط على النتيجة ثم اختر: الصوتية، أو التفريغ، أو الاثنين معًا.\n\n' +
  'وللأبواب والسلاسل اكتب /start\n\n' +
  'تنبيه: التفريغ آلي وقد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.';


// السلاسل للدرس اليومي: [اسم السلسلة، معرّفات دروسها بالترتيب]
async function groups(env) {
  const list = (await series(env)).filter(x => x.kind === 'a' && x.c >= 2);
  const rows = (await env.DB.prepare("SELECT id, title, sec FROM item WHERE kind='a'").all()).results;
  const by = new Map();
  for (const r of rows) { if (!by.has(r.sec)) by.set(r.sec, []); by.get(r.sec).push(r); }
  return list.map(x => [x.sec, (by.get(x.sec) || []).sort((a, b) => lessonNo(a.title) - lessonNo(b.title)).map(r => r.id)]);
}
// الأزرار بالترتيب الذي يختاره المشرفون: القائمة الرئيسية، والباقي في «المزيد»
function pairRows(list) {
  const rows = [];
  let row = [];
  for (const id of list) {
    const b = btnOf(id);
    if (!b) continue;
    if (id === 'ser' || b.text.length > 22) { if (row.length) { rows.push(row); row = []; } rows.push([b]); continue; }
    row.push(b);
    if (row.length === 2) { rows.push(row); row = []; }
  }
  if (row.length) rows.push(row);
  return rows;
}
const topicKeys = () => {
  const rows = pairRows(LAYOUT.main || DEFAULT_LAYOUT.main);
  rows.push([{ text: '📂 المزيد من الأبواب والخدمات', callback_data: 'x:more' }]);
  return rows;
};

// ---- the general search (opened with a code) ---------------------------------
// Only a scrambled form of the code is kept here, since the code is public.

const OPEN_DAYS = 30;
async function sha(t) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t));
  return [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');
}
async function getState(env, chat) {
  try { return await env.DB.prepare('SELECT mode, at FROM state WHERE chat = ?1').bind(chat).first(); } catch (e) { return null; }
}
const setState = (env, chat, mode) => env.DB.prepare(
  'INSERT OR REPLACE INTO state(chat, mode, at) VALUES(?1, ?2, ?3)').bind(chat, mode, Date.now()).run();
const clearState = (env, chat) => env.DB.prepare('DELETE FROM state WHERE chat = ?1').bind(chat).run();

const OPEN_HELLO = '🌐 فُتح البحث العام.\n\nاسأل عن أي شيء فأبحث لك في الإنترنت كله وأجيبك.\n' +
  'ولتصميم صورة ابدأ رسالتك بكلمة «صمم»، مثل: صمم صورة مسجد عند الغروب.\n\n' +
  'للرجوع إلى البحث في كلام الشيخ اكتب: خروج';

async function generalAnswer(env, chat, q) {
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  let t = '';
  if (env.GEMINI_KEY) {
    for (const model of [env.GEMINI_MODEL || 'gemini-3.5-flash', 'gemini-2.5-flash', 'gemini-3.5-flash-lite', 'gemini-2.5-flash-lite']) {
      try {
        const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
          method: 'POST',
          headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY },
          signal: AbortSignal.timeout(40000),
          body: JSON.stringify({
            contents: [{ parts: [{ text: 'أجب بالعربية الفصحى جواباً واضحاً مرتباً، وابحث في الإنترنت إن احتجت.\n\n' + q }] }],
            tools: [{ google_search: {} }], generationConfig: { temperature: 0.4 },
          }),
        });
        const j = await r.json();
        t = j.candidates && j.candidates[0] && j.candidates[0].content &&
          (j.candidates[0].content.parts || []).map(x => x.text || '').join('');
        if (t) break;
        console.log('open', model, JSON.stringify(j).slice(0, 300));
      } catch (e) { console.log('open', model, String(e)); }
    }
  }
  if (!t) t = await llm(env, 'أجب بالعربية الفصحى جواباً واضحاً مرتباً:\n\n' + q, 1500);
  if (!t) return say(env, chat, 'الذكاء الاصطناعي مشغول الآن، حاول بعد قليل.');
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text: html(cut(t, 3900)), parse_mode: 'HTML', disable_web_page_preview: true });
  if (!ok) await say(env, chat, cut(t, 4000));
}

async function makeImage(env, chat, q) {
  if (!env.AI) return say(env, chat, 'تصميم الصور غير متاح الآن.');
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'upload_photo' });
  // The image model understands English best: the description is put into English first.
  const en = (await llm(env, 'Translate this image description into a short, vivid English prompt. Reply with the prompt only.\n\n' + q, 200)).trim() || q;
  try {
    const r = await env.AI.run('@cf/black-forest-labs/flux-1-schnell', { prompt: cut(en, 2000), steps: 6 });
    const b64 = r && (r.image || (r.result && r.result.image));
    if (!b64) throw new Error('no image');
    const bytes = Uint8Array.from(atob(b64), c => c.charCodeAt(0));
    const form = new FormData();
    form.append('chat_id', String(chat));
    form.append('caption', cut('🎨 ' + q, 1000));
    form.append('photo', new Blob([bytes], { type: 'image/jpeg' }), 'image.jpg');
    const res = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/sendPhoto`, { method: 'POST', body: form });
    if (!(await res.json()).ok) throw new Error('send');
  } catch (e) {
    console.log('image', String(e));
    await say(env, chat, 'لم أستطع تصميم الصورة الآن، حاول بوصف آخر أو بعد قليل.');
  }
}

// Returns true when the message was handled here.
async function openMode(env, chat, text) {
  const t = text.replace(/\s+/g, ' ').trim();
  if (/^ال?بحث ال?عام$/.test(t)) {
    await setState(env, chat, 'code');
    await say(env, chat, '🔐 أرسل الرمز.');
    return true;
  }
  const st = await getState(env, chat);
  if (!st) return false;
  if (st.mode === 'code') {
    if (pinOk(env, t)) {
      await setState(env, chat, 'open');
      await say(env, chat, OPEN_HELLO);
    } else {
      await clearState(env, chat);
      await say(env, chat, 'الرمز غير صحيح.');
    }
    return true;
  }
  if (st.mode === 'open') {
    if (Date.now() - st.at > OPEN_DAYS * 864e5) { await clearState(env, chat); return false; }
    if (/^خروج/.test(t)) {
      await clearState(env, chat);
      await say(env, chat, 'رجعت إلى البحث في كلام الشيخ. اكتب سؤالك أو اختر باباً:', topicKeys());
      return true;
    }
    if (/^\/(start|help)/.test(t)) { await clearState(env, chat); return false; }
    if (/^\//.test(t)) return false;
    if (/^(صمم|ارسم|اصنع صوره|اصنع صورة)/.test(t)) await makeImage(env, chat, t.replace(/^(صمم|ارسم|اصنع)\s*(لي\s*)?/, ''));
    else await generalAnswer(env, chat, t);
    return true;
  }
  return false;
}

// =====================================================================
// الإدارة: المطوّر والمشرفون، اللوحات، الرموز، البلاغات، الرسالة للجميع،
// تعليم البوت، ترتيب الأزرار، الترحيب، صورة البوت، الدرس اليومي، الإحصائيات
// =====================================================================
const DEV_IDS = [9141218428];
const DEV_NAME = 'أبو عبد الرحمن الأثري';
const AR = n => String(n).replace(/\d/g, c => '٠١٢٣٤٥٦٧٨٩'[c]);
const kb = rows => ({ inline_keyboard: rows });
const nowS = () => Math.floor(Date.now() / 1000);
const ymNow = () => new Date(Date.now() + 3 * 3600000);
const ymDate = () => ymNow().toISOString().slice(0, 10);
const ymHour = () => ymNow().getUTCHours();
const digits = t => String(t || '').replace(/[٠-٩]/g, c => '٠١٢٣٤٥٦٧٨٩'.indexOf(c)).replace(/[۰-۹]/g, c => '۰۱۲۳۴۵۶۷۸۹'.indexOf(c));
// رمز الإدارة لا يُكتب في الكود (المستودع عام): يُحفظ في Cloudflare سرًّا باسم STAFF_CODE
const staffCode = env => digits(env.STAFF_CODE || '').replace(/\s/g, '');
const pinOk = (env, text) => !!staffCode(env) && digits(text).replace(/\s/g, '') === staffCode(env);
const inviteCode = async id => String(parseInt((await sha('alemad-inv:' + id)).slice(0, 8), 16) % 900000 + 100000);

const STAFF_SCHEMA = [
  'CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY, name TEXT, username TEXT, first INTEGER, last INTEGER)',
  'CREATE TABLE IF NOT EXISTS admins(id INTEGER PRIMARY KEY)',
  'CREATE TABLE IF NOT EXISTS gadmins(id INTEGER PRIMARY KEY, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS adm_parent(id INTEGER PRIMARY KEY, parent INTEGER)',
  'CREATE TABLE IF NOT EXISTS admin_req(id INTEGER PRIMARY KEY, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS reports(id INTEGER PRIMARY KEY AUTOINCREMENT, user INTEGER, name TEXT, text TEXT, at INTEGER, done INTEGER DEFAULT 0, by_name TEXT)',
  'CREATE TABLE IF NOT EXISTS rules(id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT, by INTEGER, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS log(id INTEGER PRIMARY KEY AUTOINCREMENT, who INTEGER, action TEXT, detail TEXT, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT)',
  'CREATE TABLE IF NOT EXISTS sst(chat INTEGER PRIMARY KEY, s TEXT)',
  'CREATE TABLE IF NOT EXISTS state(chat INTEGER PRIMARY KEY, mode TEXT, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS hist(id INTEGER PRIMARY KEY, h TEXT)',
  'CREATE TABLE IF NOT EXISTS cbtn(id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, kind TEXT, body TEXT, by INTEGER, at INTEGER)',
  'CREATE TABLE IF NOT EXISTS hits(k TEXT PRIMARY KEY, n INTEGER)',
  'CREATE TABLE IF NOT EXISTS jobs(id INTEGER PRIMARY KEY AUTOINCREMENT, admin INTEGER, mid INTEGER, last INTEGER DEFAULT 0, sent INTEGER DEFAULT 0, fail INTEGER DEFAULT 0, done INTEGER DEFAULT 0)',
  'CREATE TABLE IF NOT EXISTS daily_dest(chat INTEGER PRIMARY KEY, title TEXT, by INTEGER)',
  'CREATE TABLE IF NOT EXISTS daily_q(id INTEGER PRIMARY KEY AUTOINCREMENT, n INTEGER, by INTEGER)',
  'CREATE TABLE IF NOT EXISTS daily_slot(id INTEGER PRIMARY KEY AUTOINCREMENT, hour INTEGER, mode TEXT, sname TEXT, pos INTEGER DEFAULT 0, by INTEGER, pick_date TEXT, pick_n INTEGER, cursor INTEGER, done_date TEXT)',
  'CREATE TABLE IF NOT EXISTS daily_sent(n INTEGER PRIMARY KEY)',
  'CREATE TABLE IF NOT EXISTS daily_log(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT, hour INTEGER, slot INTEGER, n INTEGER, sent INTEGER DEFAULT 0, reach INTEGER DEFAULT 0)',
];
let READY = false;
async function ensure(env) {
  if (READY) return;
  await env.DB.batch(STAFF_SCHEMA.map(s => env.DB.prepare(s)));
  READY = true;
}
// يتأكد مرة أن البوت يستقبل منشورات القنوات (لتفعيل الدرس اليومي فيها بـ /daily)
let HOOKED = false;
async function ensureHook(env) {
  if (HOOKED) return;
  HOOKED = true;
  try {
    const w = await tgr(env, 'getWebhookInfo', {});
    const want = ['message', 'callback_query', 'channel_post', 'my_chat_member'];
    const have = (w.result && w.result.allowed_updates) || [];
    if (w.result && w.result.url && env.HOOK && want.some(x => !have.includes(x))) {
      await tgr(env, 'setWebhook', { url: w.result.url, secret_token: env.HOOK, allowed_updates: want });
    }
  } catch (e) { console.log('hook', String(e)); }
}

const getKV = async (env, k) => (await env.DB.prepare('SELECT v FROM kv WHERE k=?').bind(k).first())?.v ?? null;
const setKV = (env, k, v) => v === null
  ? env.DB.prepare('DELETE FROM kv WHERE k=?').bind(k).run()
  : env.DB.prepare('INSERT INTO kv(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v').bind(k, String(v)).run();
const getSt = async (env, chat) => (await env.DB.prepare('SELECT s FROM sst WHERE chat=?').bind(chat).first())?.s || null;
const setSt = (env, chat, s) => s
  ? env.DB.prepare('INSERT INTO sst(chat,s) VALUES(?,?) ON CONFLICT(chat) DO UPDATE SET s=excluded.s').bind(chat, s).run()
  : env.DB.prepare('DELETE FROM sst WHERE chat=?').bind(chat).run();
const bump = (env, k, n = 1) => env.DB.prepare('INSERT INTO hits(k,n) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET n=n+excluded.n').bind(k, n);

async function role(env, id) {
  id = Number(id);
  if (DEV_IDS.includes(id)) return 'dev';
  if (await env.DB.prepare('SELECT 1 FROM gadmins WHERE id=?').bind(id).first()) return 'gen';
  if (await env.DB.prepare('SELECT 1 FROM admins WHERE id=?').bind(id).first()) return 'adm';
  return null;
}
const isLead = async (env, id) => ['dev', 'gen'].includes(await role(env, id));
async function staffIds(env) {
  const ids = new Set(DEV_IDS);
  for (const r of (await env.DB.prepare('SELECT id FROM admins UNION SELECT id FROM gadmins').all()).results) ids.add(Number(r.id));
  return [...ids];
}
const logIt = (env, who, action, detail) => env.DB.prepare('INSERT INTO log(who,action,detail,at) VALUES(?,?,?,?)')
  .bind(Number(who), action, String(detail || '').slice(0, 600), nowS()).run();
async function nameOf(env, id) {
  const r = await env.DB.prepare('SELECT name, username FROM users WHERE id=?').bind(Number(id)).first();
  return r ? (r.name || 'بلا اسم') + (r.username ? ' @' + r.username : '') : String(id);
}
async function seen(env, m) {
  const f = m.from || {};
  const name = [f.first_name, f.last_name].filter(Boolean).join(' ').slice(0, 60);
  await env.DB.batch([
    env.DB.prepare('INSERT INTO users(id,name,username,first,last) VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, username=excluded.username, last=excluded.last')
      .bind(m.chat.id, name, f.username || null, nowS(), nowS()),
    bump(env, `d:${ymDate()}:msg`),
  ]);
}

// ---- تعليم البوت (أوامر يعمل بها) ----
let RULES = { list: [], at: 0 };
async function rulesList(env) {
  if (Date.now() - RULES.at > 120000) {
    RULES = { list: (await env.DB.prepare('SELECT text FROM rules ORDER BY id LIMIT 60').all()).results.map(r => r.text), at: Date.now() };
  }
  return RULES.list;
}
async function rulesText(env) {
  const l = await rulesList(env);
  return l.length ? 'تعليمات أضافها مشرفو البوت في الأسلوب والأجوبة (اتبعها ما لم تخالف ما سبق من الأمانة في نقل كلام الشيخ):\n' + l.map(t => '- ' + t).join('\n') + '\n\n' : '';
}
// إذا كان أحد الأوامر يطلب ردًّا معيّنًا على رسالة الشخص، يرد به البوت
async function ruleReply(env, text) {
  const l = await rulesList(env);
  if (!l.length) return '';
  const t = await llm(env, 'أنت بوت «بوت دروس الشيخ سلمان العماد». هذه أوامر وضعها مشرفو البوت:\n' + l.map(x => '- ' + x).join('\n') +
    '\n\nرسالة المستخدم: «' + text.slice(0, 500) + '»\n\nإن كان أحد هذه الأوامر يطلب صراحةً ردًّا معيّنًا على مثل هذه الرسالة فاكتب ذلك الرد فقط بالعربية. وإلا فاكتب: NONE', 400);
  const a = (t || '').trim();
  return !a || /NONE/i.test(a.slice(0, 12)) ? '' : a;
}

// ---- رسالة الترحيب ----
let WEL = { t: null, at: 0 };
async function welcomeText(env) {
  if (Date.now() - WEL.at > 60000) WEL = { t: await getKV(env, 'welcome'), at: Date.now() };
  return WEL.t || MENU_TEXT;
}

// ---- ترتيب أزرار القائمة ----
const EXTRA = {
  ser: { text: '📚 السلاسل العلمية والدورات', callback_data: 'A|0' },
  new: { text: '🆕 أحدث ما نُشر', callback_data: 'x:new' },
  about: { text: 'ℹ️ التعريف بالشيخ', callback_data: 'x:about' },
  how: { text: '💡 كيف أبحث؟', callback_data: 'x:how' },
  stats: { text: '📊 الإحصائيات', callback_data: 'x:st' },
  site: { text: '🌐 موقع الشيخ', url: 'https://sh-salman.com' },
  chan: { text: '📣 قناة الشيخ في تيليجرام', url: 'https://t.me/salmansalehalemad' },
  report: { text: '✉️ راسل الإدارة أو أبلغ عن خطأ', callback_data: 'x:rep' },
};
const BASE_IDS = () => [...TOPIC_NAMES.map((_, i) => 'T' + i), ...Object.keys(EXTRA)];
const DEFAULT_LAYOUT = {
  main: ['ser', 'T0', 'T1', 'T2', 'T3', 'T4', 'T5', 'T8', 'T9', 'new'],
  more: ['T6', 'T7', 'T10', 'T11', 'about', 'how', 'stats', 'site', 'chan', 'report'],
};
let LAYOUT = { main: null, more: [], hidden: [], custom: [], topics: new Set(), at: 0 };
async function loadLayout(env, force) {
  if (!force && LAYOUT.main && Date.now() - LAYOUT.at < 60000) return LAYOUT;
  const custom = (await env.DB.prepare('SELECT id,title,kind,body FROM cbtn ORDER BY id').all()).results;
  const topics = new Set((await series(env)).map(x => TOPIC_NAMES.indexOf(x.topic)));
  let v = {};
  try { v = JSON.parse(await getKV(env, 'layout') || '{}'); } catch (e) { v = {}; }
  const all = [...BASE_IDS(), ...custom.map(c => 'c' + c.id)];
  const valid = new Set(all);
  const hidden = (v.hidden || []).filter(x => valid.has(x));
  const base = Array.isArray(v.main) ? v : DEFAULT_LAYOUT;
  const main = base.main.filter(x => valid.has(x) && !hidden.includes(x));
  const more = (base.more || []).filter(x => valid.has(x) && !hidden.includes(x) && !main.includes(x));
  for (const x of all) if (!main.includes(x) && !more.includes(x) && !hidden.includes(x)) more.push(x);  // كل زر جديد يذهب إلى «المزيد»
  LAYOUT = { main, more, hidden, custom, topics, at: Date.now() };
  return LAYOUT;
}
const saveLayout = async (env, L) => { await setKV(env, 'layout', JSON.stringify({ main: L.main, more: L.more, hidden: L.hidden })); LAYOUT.at = 0; await loadLayout(env, true); };
function btnOf(id) {
  if (EXTRA[id]) return EXTRA[id];
  if (/^T\d+$/.test(id)) {
    const i = +id.slice(1);
    if (!TOPIC_NAMES[i] || (LAYOUT.topics && LAYOUT.topics.size && !LAYOUT.topics.has(i))) return null;
    return { text: `${TOPIC_ICON[i]} ${TOPIC_NAMES[i]}`, callback_data: `T|${i}` };
  }
  const c = LAYOUT.custom.find(x => 'c' + x.id === id);
  if (!c) return null;
  return c.kind === 'url' ? { text: c.title, url: c.body } : { text: c.title, callback_data: 'x:cb:' + c.id };
}
const placeOf = id => LAYOUT.main.includes(id) ? 'الرئيسية' : LAYOUT.more.includes(id) ? 'المزيد' : 'مخفي';

// ---- صورة البوت واسمه ووصفه ----
async function setBotPhoto(env, fileId) {
  const f = await tgr(env, 'getFile', { file_id: fileId });
  if (!f.ok) return f;
  const img = await (await fetch(`https://api.telegram.org/file/bot${env.BOT_TOKEN}/${f.result.file_path}`)).arrayBuffer();
  const fd = new FormData();
  fd.append('photo', JSON.stringify({ type: 'static', photo: 'attach://pic' }));
  fd.append('pic', new Blob([img], { type: 'image/jpeg' }), 'pic.jpg');
  return (await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/setMyProfilePhoto`, { method: 'POST', body: fd })).json().catch(e => ({ ok: false, description: String(e) }));
}
const PROFILE = {
  desc: { method: 'setMyDescription', field: 'description', max: 512, name: 'الوصف (يظهر لمن يفتح البوت أول مرة)' },
  about: { method: 'setMyShortDescription', field: 'short_description', max: 120, name: 'النبذة (تظهر في صفحة البوت)' },
  name: { method: 'setMyName', field: 'name', max: 64, name: 'اسم البوت' },
};
async function setProfileText(env, chat, k, text) {
  const c = PROFILE[k];
  const r = await tgr(env, c.method, { [c.field]: String(text).slice(0, c.max) });
  if (r.ok) await logIt(env, chat, 'غيّر ' + c.name, text);
  return r;
}

// ---- الدليل ----
function guideText(rl, invite, code) {
  code = code || '(الرمز)';
  const common =
    '٢) تعليم البوت وتطويره 📌\n' +
    '• من «📌 الأوامر» ← «➕ أمر جديد»، أو اكتب للبوت مباشرة كأنك تكلّم إنسانًا، مثل:\n' +
    '  - «إذا سألك أحد عن درس الشيخ الأسبوعي فقل له: كل خميس بعد المغرب»\n' +
    '  - «اجعل أجوبتك أقصر وابدأ بالسلام»\n' +
    '• قبل أن ينفّذ البوت أي شيء يسرد لك ما فهمه ويسألك: هل تريد أن أنفّذ لك هذا؟ فتقول «نعم».\n' +
    '• يعمل البوت بالأمر فورًا، وتستطيع حذفه متى شئت.\n\n';
  const full =
    '٣) الأزرار والقائمة 🔀\n' +
    '• «ترتيب الأزرار»: ↑ و↓ لتحريك الزر، و«للمزيد» و«للرئيسية» لنقله بينهما، و«إخفاء» و«إظهار»، و«➕ زر جديد» يظهر منه نص أو يفتح رابطًا، و«♻️ الترتيب الأصلي».\n' +
    '• أو اكتب: «اجعل زر الصلاة في أول القائمة»، «انقل زر الزكاة إلى المزيد».\n\n' +
    '٤) رسالة الترحيب ✏️: من اللوحة، أو اكتب: «غيّر رسالة الترحيب إلى: …».\n\n' +
    '٥) صورة البوت واسمه ووصفه 🖼: من «🖼 صورة البوت ووصفه» في اللوحة، أو اكتب: «غيّر صورة البوت» ثم أرسل الصورة، أو «غيّر وصف البوت إلى: …»، أو «غيّر النبذة إلى: …».\n\n';
  const bc =
    `📣 رسالة لجميع المستخدمين: اضغط الزر، ثم أرسل رسالتك (نصًّا أو صورة أو صوتًا أو فيديو)، فتظهر معاينة، ثم أدخل رمز التأكيد ${code}. أو اكتب: «أرسل للجميع: …».\n\n` +
    '🚩 البلاغات: تصلك رسائل الناس وبلاغاتهم، فاضغط «رد عليه» فيصله ردك داخل البوت، أو «تمّ».\n\n' +
    `🔎 البحث العام: اكتب «البحث العام» ثم الرمز ${code}، فيجيب البوت عن أي سؤال خارج كلام الشيخ، وللخروج اكتب «خروج».\n\n` +
    '📈 الإحصائيات وسرعة البوت: من اللوحة، أو اسأل البوت عنها.\n\n' +
    '📅 الدرس اليومي للقنوات والمجموعات:\n' +
    '• أضف البوت مشرفًا في أي قناة أو مجموعة، ثم اكتب فيها /daily، فيرسل إليها كل يوم (ولإيقافه /stopdaily). أو من اللوحة «➕ أضف قناة».\n' +
    '• من «📅 الدرس اليومي» في اللوحة: أضف مواعيد كثيرة بتوقيت مكة، ولكل موعد: سلسلة تُرسل بالترتيب درسًا درسًا (وينبّهك البوت إذا انتهت)، أو صوتيات متفرقة قديمة وجديدة بلا تكرار ولا انقطاع حتى تمرّ على كل صوتيات البوت ثم تبدأ دورة جديدة (والمواعيد كلها تشترك في هذا فلا يتكرر درس بينها). وفيها قائمة دروس محددة (افتح أي درس واضغط «📅 أضفه لقائمة الدرس اليومي»)، و«أرسل درسًا الآن»، و«📊 الإحصائيات».\n' +
    '• أو اكتب للبوت: «انشر في القنوات كل يوم درسًا الساعة التاسعة مساءً بتوقيت مكة من سلسلة …، وإذا انتهت نبّهني»، «أرسل دروسًا متفرقة الساعة الخامسة فجرًا يوميًا»، «أوقف موعد الخامسة»، «أعطني إحصائيات الدرس اليومي».\n\n';
  const fol =
    '📋 المشرفون:\n' +
    '• «➕ إضافة مشرف برقم حسابه».\n' +
    `• أو مشرف تابع لك: قل له أن يكتب للبوت «أريد أصير مشرف تابع»، ثم يدخل رمزك الخاص ${invite}، فيصير مشرفًا تابعًا لك، وترى ما يعمله في «📜 سجلّ تابعيك».\n` +
    '• «📝 طلبات الإشراف»: قبول أو رفض.\n\n';
  const limits = 'ما لا يمكن: إيقاف البوت، أو تغيير كوده ورموزه، أو حذف البيانات، أو إزالة المطوّر أو مشرف عام آخر. وكل ما يُعمل يُسجَّل عند المطوّر.\n\n';
  if (rl === 'adm') return '📘 دليل المشرف\n\nأهلًا بك، صرت مشرفًا في «بوت دروس الشيخ سلمان العماد».\n\n١) لوحتك: «📂 المزيد» ← «🛡 لوحة المشرف»، أو اكتب /panel\n\n' + common + bc +
    `ملاحظة: كل ما تعمله يراه المشرف العام الذي أضافك والمطوّر.\n\nالرموز (احفظها ولا تنشرها):\n• تأكيد الرسالة للجميع: ${code}\n• البحث العام: ${code}`;
  if (rl === 'gen') return '📘 دليل المشرف العام\n\nأهلًا بك، صرت مشرفًا عامًا في «بوت دروس الشيخ سلمان العماد»، وهذا كل ما تستطيعه:\n\n١) لوحتك: «📂 المزيد» ← «🎖 لوحة المشرف العام»، أو اكتب /panel\n\n' +
    common + full + bc + fol + limits +
    `الرموز (احفظها ولا تنشرها):\n• تأكيد الرسالة للجميع: ${code}\n• البحث العام: ${code}\n• رمز تابعيك: ${invite}`;
  return '📘 دليل المطوّر\n\n١) خانتك: «📂 المزيد» ← «🛠 خانة المطوّر»، أو اكتب /panel\n\n' + common + full + bc + fol +
    '📜 سجلّ المشرفين وأوامرهم: كل ما عمله المشرفون ومتى، ولك إزالة أي مشرف.\n\n' +
    `الرموز (احفظها):\n• المشرف العام («أريد أصير مشرف عام»): ${code}\n• طلب إشراف بموافقتك («أريد أصير مشرف»): ${code}\n• تأكيد الرسالة للجميع: ${code}\n• البحث العام: ${code}\n• رمز تابعيك: ${invite}`;
}
async function sendGuide(env, chat) {
  const rl = await role(env, chat);
  if (!rl) return;
  return say(env, chat, guideText(rl, await inviteCode(chat), staffCode(env)));
}

// ---- الإحصائيات وسرعة البوت ----
async function statsText(env) {
  const d = ymDate();
  const g = async k => (await env.DB.prepare('SELECT n FROM hits WHERE k=?').bind(k).first())?.n || 0;
  const users = (await env.DB.prepare('SELECT count(*) c FROM users').first()).c;
  const act = (await env.DB.prepare('SELECT count(*) c FROM users WHERE last>=?').bind(nowS() - 86400).first()).c;
  const nw = (await env.DB.prepare('SELECT count(*) c FROM users WHERE first>=?').bind(nowS() - 86400).first()).c;
  const items = (await env.DB.prepare('SELECT kind, count(*) c FROM item GROUP BY kind').all()).results;
  const kn = k => items.find(x => x.kind === k)?.c || 0;
  const msg = await g(`d:${d}:msg`), ms = await g(`d:${d}:ms`), cnt = await g(`d:${d}:cnt`), aims = await g(`d:${d}:aims`), ain = await g(`d:${d}:ain`);
  let t0 = Date.now(); const me = await tgr(env, 'getMe', {}); const tgMs = Date.now() - t0;
  t0 = Date.now(); await env.DB.prepare('SELECT 1').first(); const dbMs = Date.now() - t0;
  const dests = (await env.DB.prepare('SELECT count(*) c FROM daily_dest').first()).c;
  return '📈 الإحصائيات\n\n' +
    `📋 المستخدمون: ${AR(users)}\n🟢 نشطون آخر ٢٤ ساعة: ${AR(act)}\n🆕 جدد آخر ٢٤ ساعة: ${AR(nw)}\n✉️ رسائل اليوم: ${AR(msg)}\n\n` +
    `📚 المحتوى: ${AR(kn('a'))} صوتية، ${AR(kn('p') + kn('s'))} جواب ومقالة، ${AR(kn('k'))} كتاب\n📡 قنوات ومجموعات الدرس اليومي: ${AR(dests)}\n\n` +
    '⚡ السرعة:\n' +
    `• متوسط الرد اليوم: ${cnt ? AR((ms / cnt / 1000).toFixed(1)) + ' ثانية' : '—'}\n` +
    `• متوسط الذكاء الاصطناعي اليوم: ${ain ? AR((aims / ain / 1000).toFixed(1)) + ' ثانية' : '—'}\n` +
    `• الاتصال بتيليجرام الآن (بنج): ${me.ok ? AR(tgMs) + ' جزء من الثانية' : 'متعذّر'}\n` +
    `• قاعدة البيانات الآن: ${AR(dbMs)} جزء من الثانية`;
}

// ---- الدرس اليومي ----
const hourName = h => {
  h = Number(h);
  if (h === 5) return '٥ فجرًا';
  if (h === 0) return '١٢ ليلًا';
  if (h < 5) return `${AR(h)} ليلًا`;
  if (h < 12) return `${AR(h)} صباحًا`;
  if (h === 12) return '١٢ ظهرًا';
  if (h < 16) return `${AR(h - 12)} ظهرًا`;
  if (h < 19) return `${AR(h - 12)} عصرًا`;
  return `${AR(h - 12)} مساءً`;
};
function findSeries(gs, q) {
  const qt = norm(q || '').split(' ').filter(w => w.length > 1);
  if (!qt.length) return [];
  return gs.map((g, i) => {
    const n = norm(g[0]);
    const s = qt.filter(w => n.includes(w)).length;
    return { i, name: g[0], s, len: g[1].length };
  }).filter(x => x.s > 0).sort((a, b) => b.s - a.s || b.len - a.len);
}
async function addSlot(env, by, hour, mode, sname) {
  hour = Math.max(0, Math.min(23, Number(hour) || 0));
  const done = hour <= ymHour() ? ymDate() : null;   // إن فات وقته اليوم يبدأ من الغد
  await env.DB.prepare('INSERT INTO daily_slot(hour,mode,sname,pos,by,done_date) VALUES(?,?,?,0,?,?)').bind(hour, mode, sname || null, by, done).run();
  await logIt(env, by, 'أضاف موعدًا للدرس اليومي', `${hour}:00 — ${mode === 'series' ? sname : 'دروس متفرقة'}`);
}
async function notifyEnd(env, slot) {
  const ids = new Set([...DEV_IDS, ...(slot.by ? [Number(slot.by)] : [])]);
  for (const id of ids) await say(env, id, `انتهت سلسلة «${slot.sname}» في الدرس اليومي (الساعة ${hourName(slot.hour)} بتوقيت مكة).\nأوقفتُ هذا الموعد، فاختر ما يُرسل بعدها من «📅 الدرس اليومي»، أو اكتب لي مثلًا: «أرسل دروسًا متفرقة الساعة ٩ مساءً».`);
}
// المتفرقة: صوتيات بلا تكرار حتى تمرّ على كل صوتيات البوت، ثم تبدأ دورة جديدة (مشتركة بين كل المواعيد)
const RAND_SQL = "SELECT * FROM item WHERE kind='a' AND (a IS NOT NULL OR url IS NOT NULL) AND n NOT IN (SELECT n FROM daily_sent) ORDER BY random() LIMIT 1";
async function randomItem(env) {
  let it = await env.DB.prepare(RAND_SQL).first();
  if (!it) {
    const left = (await env.DB.prepare("SELECT count(*) c FROM item WHERE kind='a'").first()).c;
    if (!left) return env.DB.prepare("SELECT * FROM item WHERE kind IN ('p','s') ORDER BY random() LIMIT 1").first();
    await env.DB.prepare('DELETE FROM daily_sent').run();   // تمّت الدورة كاملة
    for (const d of DEV_IDS) await say(env, d, 'تمّت دورة كاملة على كل صوتيات البوت في الدرس اليومي، وبدأت دورة جديدة.');
    it = await env.DB.prepare(RAND_SQL).first();
  }
  return it;
}
const markSent = (env, n) => env.DB.prepare('INSERT OR IGNORE INTO daily_sent(n) VALUES(?)').bind(n).run();
async function queueItem(env) {
  const q = await env.DB.prepare('SELECT q.id, q.n FROM daily_q q JOIN item i ON i.n=q.n ORDER BY q.id LIMIT 1').first();
  if (!q) return null;
  await env.DB.prepare('DELETE FROM daily_q WHERE id=?').bind(q.id).run();
  return q.n;
}
async function slotPick(env, slot, today) {
  if (slot.pick_date === today && slot.pick_n) return slot.pick_n;
  let n = await queueItem(env), pos = slot.pos || 0;
  if (!n && slot.mode === 'series') {
    const g = (await groups(env)).find(x => x[0] === slot.sname);
    if (!g || pos >= g[1].length) {
      await env.DB.prepare("UPDATE daily_slot SET mode='ended' WHERE id=?").bind(slot.id).run();
      await notifyEnd(env, slot);
      return null;
    }
    const it = await env.DB.prepare('SELECT n FROM item WHERE id=?').bind(g[1][pos]).first();
    pos++;
    if (it) n = it.n;
  }
  if (!n) n = (await randomItem(env))?.n;
  await env.DB.prepare('UPDATE daily_slot SET pick_date=?, pick_n=?, pos=?, cursor=NULL WHERE id=?').bind(today, n || null, pos, slot.id).run();
  if (n) { await env.DB.prepare('INSERT INTO daily_log(date,hour,slot,n) VALUES(?,?,?,?)').bind(today, slot.hour, slot.id, n).run(); await markSent(env, n); }
  return n;
}
async function sendItemTo(env, chat, it) {
  const head = 'درس اليوم\n\n';
  if (it.kind === 'a') {
    const from = await channel(env);
    if (from && it.a) {
      const r = await tgr(env, 'copyMessage', { chat_id: chat, from_chat_id: from, message_id: it.a, caption: cut(head + it.title + '\n' + (it.sec || ''), 1000) });
      if (r.ok || /chat not found|kicked|not a member|rights|forbidden/i.test(r.description || '')) return r;
    }
    return tgr(env, 'sendAudio', { chat_id: chat, audio: it.url, caption: cut(head + it.title, 1000), title: cut(it.title, 120), performer: 'الشيخ سلمان بن صالح العماد' });
  }
  const rows = (await env.DB.prepare('SELECT raw FROM chunk WHERE item=?1 AND at>=0 ORDER BY id').bind(it.n).all()).results;
  return tgr(env, 'sendMessage', { chat_id: chat, text: cut(head + it.title + '\n\n' + rows.map(r => r.raw).join('\n\n'), 4000),
    disable_web_page_preview: true, ...(it.url ? { reply_markup: kb([[{ text: 'في قناة الشيخ', url: it.url }]]) } : {}) });
}
const BATCH = 12;
async function sendBatch(env, n, after, logId) {
  const it = await getItem(env, n);
  if (!it) return { n: 0, last: after, sent: 0 };
  const { results } = await env.DB.prepare('SELECT chat FROM daily_dest WHERE (?1 IS NULL OR chat > ?1) ORDER BY chat LIMIT ?2').bind(after, BATCH).all();
  let sent = 0, reach = 0, last = after;
  for (const d of results) {
    last = d.chat;
    const r = await sendItemTo(env, d.chat, it);
    if (!r.ok && (r.error_code === 403 || /chat not found|kicked|not a member|rights/i.test(r.description || ''))) {
      await env.DB.prepare('DELETE FROM daily_dest WHERE chat=?').bind(d.chat).run();
      continue;
    }
    if (r.ok) { sent++; reach += Number((await tgr(env, 'getChatMemberCount', { chat_id: d.chat })).result || 0); }
  }
  if (logId) await env.DB.prepare('UPDATE daily_log SET sent=sent+?, reach=reach+? WHERE id=?').bind(sent, reach, logId).run();
  return { n: results.length, last, sent };
}
async function runDaily(env) {
  const today = ymDate(), h = ymHour();
  const slot = await env.DB.prepare("SELECT * FROM daily_slot WHERE mode<>'ended' AND hour<=? AND (done_date IS NULL OR done_date<>?) ORDER BY hour LIMIT 1").bind(h, today).first();
  if (!slot) return;
  const n = await slotPick(env, slot, today);
  if (!n) return env.DB.prepare('UPDATE daily_slot SET done_date=? WHERE id=?').bind(today, slot.id).run();
  const log = await env.DB.prepare('SELECT id FROM daily_log WHERE date=? AND slot=? ORDER BY id DESC LIMIT 1').bind(today, slot.id).first();
  const b = await sendBatch(env, n, slot.cursor ?? null, log?.id);
  await env.DB.prepare('UPDATE daily_slot SET cursor=?, done_date=? WHERE id=?').bind(b.last, b.n < BATCH ? today : null, slot.id).run();
}
async function sendNow(env, by) {
  const n = (await queueItem(env)) || (await randomItem(env))?.n;
  if (!n) return 0;
  const log = await env.DB.prepare('INSERT INTO daily_log(date,hour,slot,n) VALUES(?,?,0,?) RETURNING id').bind(ymDate(), ymHour(), n).first();
  await markSent(env, n);
  let after = null, sent = 0;
  for (let k = 0; k < 2; k++) {          // حتى ٢٤ قناة فورًا، والباقي في موعده
    const b = await sendBatch(env, n, after, log.id);
    sent += b.sent; after = b.last;
    if (b.n < BATCH) break;
  }
  await logIt(env, by, 'أرسل درسًا الآن للقنوات والمجموعات', `${sent} قناة/مجموعة`);
  return sent;
}
async function dailyStatsText(env) {
  const tot = await env.DB.prepare('SELECT count(*) c, coalesce(sum(sent),0) s, coalesce(sum(reach),0) r FROM daily_log').first();
  const dn = (await env.DB.prepare('SELECT count(*) c FROM daily_dest').first()).c;
  const { results } = await env.DB.prepare('SELECT l.*, i.title FROM daily_log l LEFT JOIN item i ON i.n=l.n ORDER BY l.id DESC LIMIT 10').all();
  const rows = results.map(r => `▪️ ${r.date} — ${hourName(r.hour)}: ${cut(bare(r.title || 'درس'), 45)}\n   وصل إلى ${AR(r.sent)} قناة/مجموعة، فيها ${AR(r.reach)} عضوًا`);
  const cyc = (await env.DB.prepare('SELECT count(*) c FROM daily_sent').first()).c;
  const all = (await env.DB.prepare("SELECT count(*) c FROM item WHERE kind='a'").first()).c;
  return '📊 إحصائيات الدرس اليومي\n\n' +
    `🔁 الدورة الحالية: أُرسل ${AR(cyc)} من ${AR(all)} صوتية بلا تكرار\n📡 القنوات والمجموعات المفعّلة: ${AR(dn)}\n📤 مرات الإرسال: ${AR(tot.c)}\n✉️ مجموع ما وصل: ${AR(tot.s)} رسالة\n📋 مجموع الأعضاء الذين وصلهم: ${AR(tot.r)}\n\n` +
    'آخر ما أُرسل:\n' + (rows.join('\n') || 'لا شيء بعد.') +
    '\n\n(تيليجرام لا يُطلع البوتات على عدد مشاهدات كل صوتية، فالمعروض عدد أعضاء القنوات والمجموعات التي وصلها الدرس)';
}
async function slotsText(env) {
  const { results } = await env.DB.prepare('SELECT * FROM daily_slot ORDER BY hour').all();
  return { list: results, text: results.map(r => `⏰ ${hourName(r.hour)} — ` + (r.mode === 'series' ? `📚 ${r.sname} (أُرسل منها ${AR(r.pos)})` : r.mode === 'ended' ? `⏹ انتهت سلسلة ${r.sname}` : '🎲 دروس متفرقة')).join('\n') };
}
async function registerDest(env, chat, title, by) {
  await env.DB.prepare('INSERT INTO daily_dest(chat,title,by) VALUES(?,?,?) ON CONFLICT(chat) DO UPDATE SET title=excluded.title').bind(chat, title || '', by || null).run();
  if (by) await logIt(env, by, 'فعّل الدرس اليومي في', title || String(chat));
  const { results } = await env.DB.prepare("SELECT hour FROM daily_slot WHERE mode<>'ended' ORDER BY hour").all();
  const times = results.length ? results.map(r => hourName(r.hour)).join(' و') : 'في الوقت الذي يحدده المشرف';
  return tgr(env, 'sendMessage', { chat_id: chat, text: `فُعّل «الدرس اليومي» هنا بإذن الله: يُرسل درس من دروس الشيخ سلمان بن صالح العماد حفظه الله كل يوم ${times} بتوقيت مكة.\nلإيقافه: /stopdaily` });
}
async function onGroupMessage(env, m) {
  const t = (m.text || '').trim();
  const isOn = /^\/daily(@\w+)?$/.test(t) || t === 'تفعيل الدرس اليومي';
  const isOff = /^\/stopdaily(@\w+)?$/.test(t) || t === 'إيقاف الدرس اليومي';
  if (!isOn && !isOff) return;
  const by = m.from && m.from.id;
  let ok = !!(await role(env, by));
  if (!ok) { const mem = await tgr(env, 'getChatMember', { chat_id: m.chat.id, user_id: by }); ok = ['creator', 'administrator'].includes(mem.result && mem.result.status); }
  if (!ok) return say(env, m.chat.id, 'هذا الأمر لمديري المجموعة فقط.');
  if (isOn) return registerDest(env, m.chat.id, m.chat.title, by);
  await env.DB.prepare('DELETE FROM daily_dest WHERE chat=?').bind(m.chat.id).run();
  await logIt(env, by, 'أوقف الدرس اليومي في', m.chat.title || '');
  return say(env, m.chat.id, 'أُوقف الدرس اليومي هنا.');
}
async function onChannelPost(env, p) {
  const t = (p.text || '').trim();
  if (/^\/daily(@\w+)?$/.test(t)) {
    await tgr(env, 'deleteMessage', { chat_id: p.chat.id, message_id: p.message_id });
    return registerDest(env, p.chat.id, p.chat.title, null);
  }
  if (/^\/stopdaily(@\w+)?$/.test(t)) {
    await tgr(env, 'deleteMessage', { chat_id: p.chat.id, message_id: p.message_id });
    await env.DB.prepare('DELETE FROM daily_dest WHERE chat=?').bind(p.chat.id).run();
  }
}
const hourGrid = prefix => {
  const rows = [];
  for (let h = 0; h < 24; h += 4) rows.push([0, 1, 2, 3].map(k => ({ text: hourName(h + k), callback_data: `${prefix}:${h + k}` })));
  return rows;
};

// ---- الرسالة للجميع (تُرسل على دفعات كل دقيقة) ----
async function runJobs(env) {
  const j = await env.DB.prepare('SELECT * FROM jobs WHERE done=0 ORDER BY id LIMIT 1').first();
  if (!j) return false;
  const { results } = await env.DB.prepare('SELECT id FROM users WHERE id > ? ORDER BY id LIMIT 30').bind(j.last).all();
  let sent = 0, fail = 0, last = j.last;
  for (const u of results) {
    last = u.id;
    const r = await tgr(env, 'copyMessage', { chat_id: u.id, from_chat_id: j.admin, message_id: j.mid });
    if (r.ok) sent++; else fail++;
  }
  const done = results.length < 30 ? 1 : 0;
  await env.DB.prepare('UPDATE jobs SET last=?, sent=sent+?, fail=fail+?, done=? WHERE id=?').bind(last, sent, fail, done, j.id).run();
  if (done) await say(env, j.admin, `تمّ إرسال رسالتك للجميع: وصلت إلى ${AR(j.sent + sent)} مستخدم، وتعذّرت عند ${AR(j.fail + fail)} (حظروا البوت).`);
  return results.length > 0;
}

// ---- اللوحات ----
const PANEL_TITLE = { dev: '🛠 خانة المطوّر', gen: '🎖 لوحة المشرف العام', adm: '🛡 لوحة المشرف' };
async function panel(env, chat, rl) {
  const reps = (await env.DB.prepare('SELECT count(*) c FROM reports WHERE done=0').first()).c;
  const reqs = (await env.DB.prepare('SELECT count(*) c FROM admin_req').first()).c;
  const rows = [
    [{ text: `🚩 البلاغات والرسائل (${AR(reps)})`, callback_data: 'x:op:rep' }, { text: '📈 الإحصائيات', callback_data: 'x:op:stats' }],
    [{ text: '📅 الدرس اليومي', callback_data: 'x:dl:home' }, { text: '📣 رسالة للجميع', callback_data: 'x:op:bc' }],
    [{ text: '📌 الأوامر', callback_data: 'x:op:rules' }, { text: '📘 دليل المشرف', callback_data: 'x:op:guide' }],
  ];
  if (rl !== 'adm') {
    rows.push([{ text: '🔀 ترتيب الأزرار', callback_data: 'x:lo:home' }, { text: '✏️ رسالة الترحيب', callback_data: 'x:wl:show' }]);
    rows.push([{ text: '🖼 صورة البوت ووصفه', callback_data: 'x:pf:home' }, { text: `📋 المشرفون${reqs && rl === 'dev' ? ` (${AR(reqs)} طلب)` : ''}`, callback_data: 'x:op:adm' }]);
    rows.push([{ text: rl === 'dev' ? '📜 سجلّ المشرفين' : '📜 سجلّ تابعيك', callback_data: rl === 'dev' ? 'x:op:log' : 'x:op:flog' }]);
  }
  rows.push([{ text: '📚 الأبواب', callback_data: 'm|99' }]);
  return [PANEL_TITLE[rl] + '\n\nاختر ما تريد، أو اكتب لي ما تريد كأنك تكلّم إنسانًا، فأفهمه وأسألك قبل أن أنفّذ.', kb(rows)];
}
async function dailyPanel(env) {
  const n = (await env.DB.prepare('SELECT count(*) c FROM daily_dest').first()).c;
  const qn = (await env.DB.prepare('SELECT count(*) c FROM daily_q').first()).c;
  const sl = await slotsText(env);
  const t = '📅 الدرس اليومي (بتوقيت مكة)\n\nيُرسل البوت في كل موعد درسًا إلى كل القنوات والمجموعات المفعّلة.\n\n' +
    `📡 القنوات والمجموعات: ${AR(n)}\n🗒 دروس محددة في القائمة: ${AR(qn)} (تُرسل قبل غيرها)\n\nالمواعيد:\n` + (sl.text || 'لا مواعيد بعد، أضف موعدًا.') +
    '\n\nلإضافة قناة أو مجموعة: أضف البوت مشرفًا فيها، ثم اكتب فيها /daily، أو اضغط «➕ أضف قناة».';
  const rows = sl.list.map(r => [{ text: `🗑 حذف موعد ${hourName(r.hour)}`, callback_data: `x:dl:sdel:${r.id}` }]);
  rows.push([{ text: '➕ موعد جديد', callback_data: 'x:dl:new' }, { text: '📊 الإحصائيات', callback_data: 'x:dl:st' }]);
  rows.push([{ text: `📡 القنوات والمجموعات (${AR(n)})`, callback_data: 'x:dl:dest' }, { text: '➕ أضف قناة', callback_data: 'x:dl:addch' }]);
  rows.push([{ text: `🗒 قائمة الدروس (${AR(qn)})`, callback_data: 'x:dl:q' }, { text: '📤 أرسل درسًا الآن', callback_data: 'x:dl:now' }]);
  rows.push([{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]);
  return [t, kb(rows)];
}
async function layoutPanel(env) {
  const L = await loadLayout(env, true);
  const row = (id, where, i) => [
    { text: cut((btnOf(id) || {}).text || id, 22), callback_data: 'x:noop' },
    { text: '↑', callback_data: `x:lo:u:${where}:${i}` }, { text: '↓', callback_data: `x:lo:d:${where}:${i}` },
    { text: where === 'm' ? 'للمزيد' : 'للرئيسية', callback_data: `x:lo:x:${id}` }, { text: 'إخفاء', callback_data: `x:lo:h:${id}` }];
  const list = (arr, w) => arr.map((id, i) => [id, i]).filter(([id]) => btnOf(id)).map(([id, i]) => row(id, w, i));
  const rows = [[{ text: '— القائمة الرئيسية —', callback_data: 'x:noop' }], ...list(L.main, 'm'),
    [{ text: '— المزيد —', callback_data: 'x:noop' }], ...list(L.more, 'r')];
  for (const id of L.hidden) rows.push([{ text: 'مخفي: ' + cut((btnOf(id) || {}).text || id, 26), callback_data: 'x:noop' }, { text: 'إظهار', callback_data: `x:lo:s:${id}` }]);
  for (const c of L.custom) rows.push([{ text: '🗑 حذف زر ' + cut(c.title, 24), callback_data: `x:lo:del:${c.id}` }]);
  rows.push([{ text: '➕ زر جديد', callback_data: 'x:lo:new' }, { text: '♻️ الترتيب الأصلي', callback_data: 'x:lo:reset' }]);
  rows.push([{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]);
  return ['ترتيب الأزرار (تظهر هكذا لكل الناس)\n\n↑ و↓ لتحريك الزر، و«للمزيد» لنقله إلى «المزيد»، و«للرئيسية» لنقله إلى القائمة الرئيسية، و«إخفاء» لإخفائه.', kb(rows)];
}
async function profilePanel(env) {
  const d = (await tgr(env, 'getMyDescription', {})).result?.description || '—';
  const a = (await tgr(env, 'getMyShortDescription', {})).result?.short_description || '—';
  const n = (await tgr(env, 'getMyName', {})).result?.name || '—';
  return [`🖼 صورة البوت واسمه ووصفه\n\nالاسم: ${n}\nالنبذة: ${a}\nالوصف: ${d}`, kb([
    [{ text: '🖼 تغيير الصورة', callback_data: 'x:pf:photo' }, { text: '✏️ الاسم', callback_data: 'x:pf:name' }],
    [{ text: 'ℹ️ النبذة', callback_data: 'x:pf:about' }, { text: '📝 الوصف', callback_data: 'x:pf:desc' }],
    [{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])];
}

// ---- محادثة المشرف مع البوت (كأنه ذكاء اصطناعي، ويسأل قبل التنفيذ) ----
const ADM_OPS = ['rule', 'broadcast', 'daily_add', 'daily_stop', 'daily_now'];
async function getHist(env, chat) {
  try { return JSON.parse((await env.DB.prepare('SELECT h FROM hist WHERE id=?').bind(chat).first())?.h || '[]'); } catch (e) { return []; }
}
async function addHist(env, chat, hist, q, a) {
  const h = [...hist, [q.slice(0, 400), String(a).slice(0, 600)]].slice(-6);
  await env.DB.prepare('INSERT INTO hist(id,h) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET h=excluded.h').bind(chat, JSON.stringify(h)).run();
}
async function staffChat(env, chat, text, rl) {
  const hist = await getHist(env, chat);
  const L = await loadLayout(env);
  const list = [...L.main, ...L.more, ...L.hidden].map(id => `${id} | ${(btnOf(id) || {}).text} | ${placeOf(id)}`).join('\n');
  const rules = (await env.DB.prepare('SELECT text FROM rules ORDER BY id DESC LIMIT 25').all()).results.map(r => '- ' + r.text).join('\n') || 'لا شيء';
  const gs = await groups(env);
  const sl = await slotsText(env);
  const allowed = rl === 'adm' ? ADM_OPS : null;
  const ops =
    '{"op":"rule","text":"تعليمة يتعلّمها البوت ويعمل بها"}\n' +
    (allowed ? '' :
      '{"op":"welcome","text":"نص رسالة الترحيب الجديدة كاملًا"}\n' +
      '{"op":"move","id":"معرّف الزر","to":"main أو more","pos":"first أو last أو رقم من 1"}\n' +
      '{"op":"hide","id":"معرّف الزر"}\n{"op":"show","id":"معرّف الزر"}\n' +
      '{"op":"add_button","title":"اسم الزر","body":"نص يظهر عند ضغطه أو رابط https"}\n' +
      '{"op":"remove_button","id":"معرّف زر يبدأ بحرف c فقط"}\n' +
      '{"op":"bot_photo"}  (تغيير صورة البوت أو خلفيته: سيطلب منه إرسال الصورة)\n' +
      '{"op":"bot_description","text":"وصف البوت الذي يراه من يفتحه أول مرة"}\n' +
      '{"op":"bot_about","text":"نبذة قصيرة تظهر في صفحة البوت"}\n' +
      '{"op":"bot_name","text":"اسم البوت"}\n') +
    '{"op":"broadcast","text":"نص الرسالة لجميع المستخدمين"}\n' +
    '{"op":"daily_add","hour":21,"mode":"series أو random","query":"اسم السلسلة إن كانت series"}  (موعد يومي للقنوات والمجموعات؛ الساعة من 0 إلى 23 بتوقيت مكة، فالتاسعة مساءً 21 والخامسة فجرًا 5)\n' +
    '{"op":"daily_stop","hour":21}  (إيقاف موعد تلك الساعة، أو بلا hour لإيقاف كل المواعيد)\n' +
    '{"op":"daily_now"}  (أرسل درسًا الآن للقنوات والمجموعات)\n';
  const prompt =
    'أنت المساعد الذكي لإدارة بوت تيليجرام «بوت دروس الشيخ سلمان العماد» (دروس وصوتيات ومقالات الشيخ سلمان بن صالح العماد حفظه الله)، مطوّره ' + DEV_NAME + '. ' +
    'تحاور الآن أحد مشرفي البوت (' + { dev: 'المطوّر نفسه', gen: 'مشرف عام', adm: 'مشرف' }[rl] + ') بالعربية، بأسلوب مساعد ذكاء اصطناعي متقدم: ' +
    'ذكي، ودود، تفهم قصده ولو كان عاميًا، وتتفاعل وتشرح وتقترح، وتتذكر ما سبق في المحادثة. لا تستعمل الإيموجي.\n\n' +
    'ما يستطيعه هذا المشرف في البوت:\n' + guideText(rl, '(رمزه الخاص)', staffCode(env)) + '\n\n' +
    'الإعدادات الحالية:\n• أوامر البوت المتعلَّمة:\n' + rules + '\n• الأزرار (المعرّف | الاسم | مكانه):\n' + list +
    '\n• السلاسل الموجودة: ' + gs.map(g => g[0]).join('، ').slice(0, 1500) +
    '\n• مواعيد الدرس اليومي (بتوقيت مكة):\n' + (sl.text || 'لا مواعيد') + '\n• ' + (await dailyStatsText(env)) + '\n• ' + (await statsText(env)) + '\n\n' +
    'العمليات التي تستطيع تنفيذها له:\n' + ops +
    'لا توجد غيرها: لا إيقاف للبوت، ولا حذف للبيانات، ولا تغيير للرموز.\n\n' +
    'التعليمات:\n' +
    '- إن طلب تعديلًا أو تنفيذًا مما سبق، فأعد type=ops مع العمليات، و confirm: نص قصير مرتّب يسرد بوضوح ما فهمته وما ستفعله بالضبط (نقاطًا)، لأنك ستسأله قبل التنفيذ.\n' +
    '- إن كان يسأل أو يتحدث أو يستشير أو يطلب إحصائيات أو يريد فهم شيء عن البوت أو غيره، فأجبه إجابة ذكية مفيدة: type=chat مع reply.\n' +
    '- إن طلب شيئًا لا تستطيعه، فقل له ذلك بلطف، واقترح عليه أن يطلبه من المطوّر ' + DEV_NAME + '.\n' +
    '- إن كان يبحث عن كلام الشيخ في مسألة أو يسأل سؤالًا شرعيًا أو يطلب درسًا، فأعد type=user.\n\n' +
    'أعد JSON فقط بإحدى الصيغ:\n{"type":"chat","reply":"..."}\n{"type":"ops","ops":[...],"confirm":"..."}\n{"type":"user"}\n\n' +
    (hist.length ? 'المحادثة السابقة:\n' + hist.map(([q, a]) => `المشرف: ${q}\nأنت: ${a}`).join('\n') + '\n\n' : '') +
    'كلام المشرف: «' + text.slice(0, 2000) + '»';
  const raw = await llm(env, prompt, 1500);
  let d = null;
  try { const m = raw.match(/\{[\s\S]*\}/); d = JSON.parse(m ? m[0] : raw); } catch (e) { d = null; }
  if (!d || d.type === 'user') return false;
  if (d.type === 'chat' && d.reply) {
    await addHist(env, chat, hist, text, d.reply);
    await say(env, chat, cut(String(d.reply), 4000));
    return true;
  }
  if (d.type === 'ops' && Array.isArray(d.ops) && d.ops.length) {
    const okOps = d.ops.filter(o => o && (!allowed || allowed.includes(o.op))).slice(0, 10);
    if (!okOps.length) return false;
    await setSt(env, chat, 'ops:' + JSON.stringify(okOps).slice(0, 3500));
    await addHist(env, chat, hist, text, d.confirm || '');
    await say(env, chat, 'فهمت أنك تريد:\n\n' + cut(String(d.confirm || okOps.map(o => '• ' + o.op).join('\n')), 3000) + '\n\nهل تريد أن أنفّذ لك هذا؟',
      [[{ text: 'نعم، نفّذ', callback_data: 'x:ox:yes' }, { text: 'لا', callback_data: 'x:ox:no' }]]);
    return true;
  }
  return false;
}
async function execOps(env, chat, opsList) {
  const L0 = await loadLayout(env, true);
  const L = { main: [...L0.main], more: [...L0.more], hidden: [...L0.hidden] };
  const drop = id => { for (const k of ['main', 'more', 'hidden']) L[k] = L[k].filter(x => x !== id); };
  let lay = false;
  const did = [];
  for (const o of opsList.slice(0, 10)) {
    if (o.op === 'rule' && o.text) {
      await env.DB.prepare('INSERT INTO rules(text,by,at) VALUES(?,?,?)').bind(String(o.text).slice(0, 500), chat, nowS()).run();
      RULES.at = 0; await logIt(env, chat, 'أضاف أمرًا (بالمحادثة)', o.text); did.push('تعلّمتُ: ' + cut(String(o.text), 80));
    } else if (o.op === 'welcome' && o.text) {
      await setKV(env, 'welcome', String(o.text).slice(0, 3500)); WEL.at = 0;
      await logIt(env, chat, 'عدّل رسالة الترحيب (بالمحادثة)', o.text); did.push('غيّرتُ رسالة الترحيب');
    } else if (o.op === 'move' && btnOf(o.id)) {
      drop(o.id);
      const arr = o.to === 'more' ? L.more : L.main;
      const at = o.pos === 'first' ? 0 : o.pos === 'last' || !Number(o.pos) ? arr.length : Math.min(arr.length, Number(o.pos) - 1);
      arr.splice(at, 0, o.id); lay = true;
      const where = o.to === 'more' ? '«المزيد»' : 'القائمة الرئيسية';
      await logIt(env, chat, 'نقل زرًا (بالمحادثة)', `${btnOf(o.id).text} → ${where} (${o.pos})`); did.push(`نقلتُ زر «${btnOf(o.id).text}» إلى ${where}`);
    } else if (o.op === 'hide' && btnOf(o.id)) {
      drop(o.id); L.hidden.push(o.id); lay = true;
      await logIt(env, chat, 'أخفى زرًا (بالمحادثة)', btnOf(o.id).text); did.push(`أخفيتُ زر «${btnOf(o.id).text}»`);
    } else if (o.op === 'show' && btnOf(o.id)) {
      drop(o.id); L.more.push(o.id); lay = true;
      await logIt(env, chat, 'أظهر زرًا (بالمحادثة)', btnOf(o.id).text); did.push(`أظهرتُ زر «${btnOf(o.id).text}»`);
    } else if (o.op === 'add_button' && o.title && o.body) {
      const isUrl = /^https:\/\/\S+$/.test(String(o.body).trim());
      await env.DB.prepare('INSERT INTO cbtn(title,kind,body,by,at) VALUES(?,?,?,?,?)').bind(String(o.title).slice(0, 40), isUrl ? 'url' : 'text', String(o.body).trim().slice(0, 3500), chat, nowS()).run();
      LAYOUT.at = 0; await logIt(env, chat, 'أضاف زرًا (بالمحادثة)', `${o.title}: ${o.body}`); did.push(`أضفتُ زر «${o.title}» في «المزيد»`);
    } else if (o.op === 'remove_button' && /^c\d+$/.test(o.id || '')) {
      await env.DB.prepare('DELETE FROM cbtn WHERE id=?').bind(Number(o.id.slice(1))).run();
      LAYOUT.at = 0; await logIt(env, chat, 'حذف زرًا (بالمحادثة)', o.id); did.push('حذفتُ الزر');
    } else if (o.op === 'bot_photo') {
      await setSt(env, chat, 'botphoto'); did.push('أرسل لي الآن الصورة الجديدة للبوت، وأغيّرها فورًا');
    } else if (['bot_description', 'bot_about', 'bot_name'].includes(o.op) && o.text) {
      const k = { bot_description: 'desc', bot_about: 'about', bot_name: 'name' }[o.op];
      const r = await setProfileText(env, chat, k, o.text);
      did.push(r.ok ? `غيّرتُ ${PROFILE[k].name}` : `لم يتغيّر ${PROFILE[k].name}: ${r.description || ''}`);
    } else if (o.op === 'daily_add' && o.hour !== undefined) {
      if (o.mode === 'series') {
        const f = findSeries(await groups(env), o.query || '')[0];
        if (f) { await addSlot(env, chat, o.hour, 'series', f.name); did.push(`كل يوم ${hourName(o.hour)} بتوقيت مكة: «${f.name}» بالترتيب، وأنبّهك إذا انتهت`); }
        else did.push(`لم أجد سلسلة باسم «${o.query}»`);
      } else { await addSlot(env, chat, o.hour, 'random'); did.push(`كل يوم ${hourName(o.hour)} بتوقيت مكة: صوتيات متفرقة بلا تكرار ولا انقطاع حتى تمرّ على كل الصوتيات`); }
    } else if (o.op === 'daily_stop') {
      if (o.hour !== undefined && o.hour !== null) await env.DB.prepare('DELETE FROM daily_slot WHERE hour=?').bind(Number(o.hour)).run();
      else await env.DB.prepare('DELETE FROM daily_slot').run();
      await logIt(env, chat, 'أوقف موعد الدرس اليومي (بالمحادثة)', String(o.hour ?? 'الكل'));
      did.push(o.hour !== undefined && o.hour !== null ? `أوقفتُ موعد ${hourName(o.hour)}` : 'أوقفتُ كل مواعيد الدرس اليومي');
    } else if (o.op === 'daily_now') {
      did.push(`أُرسل درس الآن إلى ${AR(await sendNow(env, chat))} قناة ومجموعة`);
    } else if (o.op === 'broadcast' && o.text) {
      const r = await tgr(env, 'sendMessage', { chat_id: chat, text: String(o.text).slice(0, 4000) });
      if (r.ok) {
        await setSt(env, chat, 'bcp:' + r.result.message_id);
        await say(env, chat, 'هذه معاينة الرسالة للجميع.', [[{ text: 'أرسل للجميع', callback_data: 'x:bc:ok' }, { text: 'إلغاء', callback_data: 'x:bc:no' }]]);
        did.push('جهّزتُ الرسالة للجميع، وتحتاج تأكيدك بالرمز');
      }
    }
  }
  if (lay) await saveLayout(env, L);
  const rl = await role(env, chat);
  return say(env, chat, did.length ? 'تمّ:\n' + did.map(x => '• ' + x).join('\n') : 'لم أنفّذ شيئًا.',
    rl === 'adm' ? null : [[{ text: '🔀 ترتيب الأزرار', callback_data: 'x:lo:home' }, { text: '📌 الأوامر', callback_data: 'x:op:rules' }]]);
}

// ---- رسائل المشرفين والرموز (يرجع true إن عولجت هنا) ----
const DEV_Q = /(من|مين|منو|ومن|وش|ايش)\s*(الذي|اللي|الي)?\s*(طورك|طوّرك|صنعك|برمجك|سواك|عملك|انشاك|أنشأك|صممك|مطورك|مطوّرك|مبرمجك)/;
async function staffText(env, m) {
  const chat = m.chat.id;
  const text = (m.text || m.caption || '').trim();
  const st = await getSt(env, chat);
  // صورة البوت
  if (st === 'botphoto' && m.photo && m.photo.length) {
    await setSt(env, chat, null);
    if (!(await isLead(env, chat))) return true;
    const r = await setBotPhoto(env, m.photo[m.photo.length - 1].file_id);
    if (r.ok) await logIt(env, chat, 'غيّر صورة البوت', '');
    await say(env, chat, r.ok ? 'تغيّرت صورة البوت.' : 'لم تتغيّر الصورة: ' + (r.description || ''));
    return true;
  }
  // الرسالة للجميع: أي نوع من الرسائل
  if (st === 'bc' && !/^\//.test(text)) {
    await setSt(env, chat, null);
    if (!(await role(env, chat))) return true;
    await setSt(env, chat, 'bcp:' + m.message_id);
    await tgr(env, 'copyMessage', { chat_id: chat, from_chat_id: chat, message_id: m.message_id });
    await say(env, chat, 'هذه معاينة الرسالة كما تصل للجميع.', [[{ text: 'أرسل للجميع', callback_data: 'x:bc:ok' }, { text: 'إلغاء', callback_data: 'x:bc:no' }]]);
    return true;
  }
  if (!text) return false;
  const bareT = bare(text);
  if (DEV_Q.test(bareT) && text.length < 80) { await say(env, chat, `طوّرني ${DEV_NAME} 🌿`); return true; }
  if (st && !/^\//.test(text)) {
    const fin = () => setSt(env, chat, null);
    if (st === 'rep') {
      await fin();
      const name = await nameOf(env, chat);
      const r = await env.DB.prepare('INSERT INTO reports(user,name,text,at) VALUES(?,?,?,?) RETURNING id').bind(chat, name, text.slice(0, 3000), nowS()).first();
      for (const id of await staffIds(env)) {
        await say(env, id, `🚩 رسالة من ${name} (${chat}):\n\n${cut(text, 3500)}`, [[{ text: 'رد عليه', callback_data: `x:rv:${r.id}` }, { text: 'تمّ', callback_data: `x:rd:${r.id}` }]]);
      }
      await say(env, chat, 'وصلت رسالتك إلى الإدارة، جزاك الله خيرًا، وسيصلك الرد هنا إن شاء الله.');
      return true;
    }
    if (st.startsWith('reply:')) {
      await fin();
      const r = await env.DB.prepare('SELECT * FROM reports WHERE id=?').bind(Number(st.slice(6))).first();
      if (!r) return true;
      const sent = await tgr(env, 'sendMessage', { chat_id: r.user, text: `رد الإدارة على رسالتك:\n\n${text}` });
      await env.DB.prepare('UPDATE reports SET done=1, by_name=? WHERE id=?').bind(await nameOf(env, chat), r.id).run();
      await logIt(env, chat, 'رد على رسالة', `رسالة ${r.id} من ${r.name}: ${text.slice(0, 300)}`);
      await say(env, chat, sent.ok ? `أُرسل ردك إلى ${r.name}.` : 'تعذّر الإرسال، ربما حظر البوت.');
      return true;
    }
    if (st.startsWith('bcpin:')) {
      await fin();
      if (!(await pinOk(env, text))) { await say(env, chat, 'الرمز غير صحيح، فلم تُرسل الرسالة لأحد.'); return true; }
      await env.DB.prepare('INSERT INTO jobs(admin, mid) VALUES(?,?)').bind(chat, Number(st.slice(6))).run();
      await logIt(env, chat, 'أرسل رسالة للجميع', 'رقم الرسالة ' + st.slice(6));
      const n = (await env.DB.prepare('SELECT count(*) c FROM users').first()).c;
      await say(env, chat, `جارٍ الإرسال إلى ${AR(n)} مستخدم… تصل إلى الجميع خلال دقائق، وتأتيك رسالة عند الانتهاء.`);
      return true;
    }
    if (st === 'genpin' || st === 'admpin' || st === 'folpin') {
      await fin();
      const tries = `d:${ymDate()}:pin:${chat}`;
      if (((await env.DB.prepare('SELECT n FROM hits WHERE k=?').bind(tries).first())?.n || 0) >= 5) { await say(env, chat, 'تجاوزت عدد المحاولات اليوم، حاول غدًا.'); return true; }
      const wrong = async () => { await bump(env, tries).run(); await say(env, chat, 'الرمز غير صحيح.'); return true; };
      const who = await nameOf(env, chat);
      if (st === 'genpin') {
        if (!(await pinOk(env, text))) return wrong();
        await env.DB.prepare('INSERT OR IGNORE INTO gadmins(id,at) VALUES(?,?)').bind(chat, nowS()).run();
        await logIt(env, chat, 'صار مشرفًا عامًا', who);
        for (const d of DEV_IDS) await say(env, d, `صار ${who} (${chat}) مشرفًا عامًا بالرمز.\nتستطيع إزالته من «خانة المطوّر» ← المشرفون.`);
        await say(env, chat, 'صرت مشرفًا عامًا. وهذا دليلك:');
        await sendGuide(env, chat);
        return true;
      }
      if (st === 'admpin') {
        if (!(await pinOk(env, text))) return wrong();
        await env.DB.prepare('INSERT OR IGNORE INTO admin_req(id,at) VALUES(?,?)').bind(chat, nowS()).run();
        for (const d of DEV_IDS) await say(env, d, `📝 ${who} (${chat}) يطلب أن يكون مشرفًا.`, [[{ text: 'قبول', callback_data: `x:ad:ok:${chat}` }, { text: 'رفض', callback_data: `x:ad:no:${chat}` }]]);
        await say(env, chat, 'وصل طلبك إلى المطوّر، وتصلك رسالة عند الموافقة إن شاء الله.');
        return true;
      }
      const code = digits(text).replace(/\D/g, '');
      const leaders = [...DEV_IDS, ...(await env.DB.prepare('SELECT id FROM gadmins').all()).results.map(r => Number(r.id))];
      let parent = null;
      for (const g of leaders) if (await inviteCode(g) === code) { parent = g; break; }
      if (!parent) return wrong();
      await env.DB.batch([env.DB.prepare('INSERT OR IGNORE INTO admins(id) VALUES(?)').bind(chat),
        env.DB.prepare('INSERT INTO adm_parent(id,parent) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET parent=excluded.parent').bind(chat, parent)]);
      const pname = await nameOf(env, parent);
      await logIt(env, chat, 'صار مشرفًا تابعًا', `لـ ${pname}`);
      await say(env, parent, `انضم ${who} مشرفًا تابعًا لك.\nترى ما يعمله في «📜 سجلّ تابعيك».`);
      await say(env, chat, `صرت مشرفًا تابعًا لـ ${pname}. وهذا دليلك:`);
      await sendGuide(env, chat);
      return true;
    }
    const rl = await role(env, chat);
    if (rl) {
      if (st === 'rule') {
        await fin();
        if ((await env.DB.prepare('SELECT count(*) c FROM rules').first()).c >= 60) { await say(env, chat, 'وصلت الأوامر إلى ٦٠، احذف بعضها أولًا.'); return true; }
        await env.DB.prepare('INSERT INTO rules(text,by,at) VALUES(?,?,?)').bind(text.slice(0, 500), chat, nowS()).run();
        RULES.at = 0; await logIt(env, chat, 'أضاف أمرًا', text.slice(0, 500));
        await say(env, chat, 'تعلّمه البوت، ويعمل به من الآن.', [[{ text: '📌 الأوامر', callback_data: 'x:op:rules' }]]);
        return true;
      }
      if (st === 'addch') {
        await fin();
        const ref = m.forward_from_chat ? m.forward_from_chat.id : (text.match(/(?:t\.me\/|@)([A-Za-z0-9_]{4,})/) || [])[1];
        if (!ref) { await say(env, chat, 'لم أفهم القناة. أرسل معرّفها مثل @salmansalehalemad أو أعد توجيه منشور منها.'); return true; }
        const c = await tgr(env, 'getChat', { chat_id: typeof ref === 'number' ? ref : '@' + ref });
        if (!c.ok) { await say(env, chat, 'لم أجد القناة، أو البوت ليس فيها. أضف البوت مشرفًا فيها أولًا.'); return true; }
        const me = await tgr(env, 'getMe', {});
        const mem = await tgr(env, 'getChatMember', { chat_id: c.result.id, user_id: me.result.id });
        if (!['administrator', 'creator'].includes(mem.result && mem.result.status)) { await say(env, chat, `البوت ليس مشرفًا في «${c.result.title}». أضفه مشرفًا مع صلاحية النشر، ثم أعد المحاولة.`); return true; }
        await registerDest(env, c.result.id, c.result.title, chat);
        await say(env, chat, `فُعّل الدرس اليومي في «${c.result.title}».`, [[{ text: '↩️ الدرس اليومي', callback_data: 'x:dl:home' }]]);
        return true;
      }
    }
    if (rl === 'dev' || rl === 'gen') {
      if (st === 'welcome') {
        await fin(); await setKV(env, 'welcome', text.slice(0, 3500)); WEL.at = 0;
        await logIt(env, chat, 'عدّل رسالة الترحيب', text.slice(0, 500));
        await say(env, chat, 'تغيّرت رسالة الترحيب. اضغط /start لتراها.'); return true;
      }
      if (st === 'cbt1') {
        await setSt(env, chat, 'cbt2:' + text.slice(0, 40));
        await say(env, chat, 'الآن اكتب ما يظهر عند الضغط عليه: نصًّا، أو رابطًا يبدأ بـ https://'); return true;
      }
      if (st.startsWith('cbt2:')) {
        await fin();
        const title = st.slice(5), isUrl = /^https:\/\/\S+$/.test(text);
        await env.DB.prepare('INSERT INTO cbtn(title,kind,body,by,at) VALUES(?,?,?,?,?)').bind(title, isUrl ? 'url' : 'text', text.slice(0, 3500), chat, nowS()).run();
        LAYOUT.at = 0; await logIt(env, chat, 'أضاف زرًا', `${title}: ${text.slice(0, 200)}`);
        await say(env, chat, `أُضيف الزر «${title}» في «المزيد». تستطيع نقله من «ترتيب الأزرار».`, [[{ text: '🔀 ترتيب الأزرار', callback_data: 'x:lo:home' }]]); return true;
      }
      if (st.startsWith('pf:')) {
        await fin();
        const r = await setProfileText(env, chat, st.slice(3), text);
        await say(env, chat, r.ok ? 'تمّ التغيير.' : 'لم يتغيّر: ' + (r.description || '')); return true;
      }
      if (st === 'addadm') {
        await fin();
        const id = Number(digits(text).replace(/\D/g, ''));
        if (!id) { await say(env, chat, 'هذا ليس رقم حساب.'); return true; }
        await env.DB.batch([env.DB.prepare('INSERT OR IGNORE INTO admins(id) VALUES(?)').bind(id),
          env.DB.prepare('INSERT INTO adm_parent(id,parent) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET parent=excluded.parent').bind(id, chat)]);
        await logIt(env, chat, 'أضاف مشرفًا', `${await nameOf(env, id)} (${id})`);
        await tgr(env, 'sendMessage', { chat_id: id, text: 'صرت مشرفًا في «بوت دروس الشيخ سلمان العماد». اكتب /guide لترى دليلك، و/panel للوحتك.' });
        await say(env, chat, 'أُضيف المشرف.'); return true;
      }
    }
    if (st.startsWith('ops:') && /^(نعم|ايوه|أيوه|اي|أي|تمام|نفذ|نفّذ|موافق|اوكي|ok)(\s|$|[.!،,])/i.test(text)) {
      await fin();
      try { await execOps(env, chat, JSON.parse(st.slice(4))); } catch (e) { await say(env, chat, 'تعذّر التنفيذ، أعد طلبك.'); }
      return true;
    }
    if (st.startsWith('ops:') || st.startsWith('bcp:')) await fin();
  }
  // طلبات الإشراف بالكتابة
  const nt = norm(text);
  if (text.length < 60 && /(?:^| )(?:اصبح|اصبع|اكون|اصير|صير|اريد|ابغي|ابي) ?(?:ال)?مشرف (?:ال)?عام(?: |$)/.test(nt)) {
    if (await isLead(env, chat)) { await say(env, chat, 'أنت مشرف عام بالفعل. اكتب /guide لترى دليلك.'); return true; }
    await setSt(env, chat, 'genpin'); await say(env, chat, 'أدخل رمز المشرف العام:'); return true;
  }
  if (text.length < 60 && /(?:^| )(?:اصبح|اصبع|اكون|اصير|صير|اريد|ابغي|ابي) ?(?:ال)?مشرف (?:ال)?تابع(?: |$)/.test(nt)) {
    if (await role(env, chat)) { await say(env, chat, 'أنت مشرف بالفعل. اكتب /guide لترى دليلك.'); return true; }
    await setSt(env, chat, 'folpin'); await say(env, chat, 'أدخل الرمز الذي أعطاك إياه المشرف العام:'); return true;
  }
  if (text.length < 50 && /(?:^| )(?:اصبح|اصبع|اكون|اصير|صير|اريد|ابغي|ابي) ?(?:ال)?مشرف$/.test(nt)) {
    if (await role(env, chat)) { await say(env, chat, 'أنت مشرف بالفعل. اكتب /guide لترى دليلك.'); return true; }
    await setSt(env, chat, 'admpin'); await say(env, chat, 'أدخل رمز طلب الإشراف:'); return true;
  }
  if (/^\/guide/.test(text) || /^دليل المشرف$/.test(text)) { await sendGuide(env, chat); return true; }
  if (/^\/panel/.test(text) || /^(لوحة المشرف|خانة المطور|خانة المطوّر)$/.test(text)) {
    const rl = await role(env, chat);
    if (!rl) return false;
    const [t, k] = await panel(env, chat, rl);
    await tg(env, 'sendMessage', { chat_id: chat, text: t, reply_markup: k });
    return true;
  }
  return false;
}

// ---- أزرار الإدارة (تبدأ بـ x:) ----
async function staffCallback(env, c) {
  const chat = c.message.chat.id, mid = c.message.message_id;
  const p = String(c.data).split(':').slice(1);
  const edit = async ([t, k]) => {
    const r = await tgr(env, 'editMessageText', { chat_id: chat, message_id: mid, text: t, reply_markup: k || undefined, disable_web_page_preview: true });
    if (!r.ok && !/not modified/.test(r.description || '')) await tg(env, 'sendMessage', { chat_id: chat, text: t, reply_markup: k || undefined });
  };
  const send = (t, k) => tg(env, 'sendMessage', { chat_id: chat, text: t, reply_markup: k || undefined, disable_web_page_preview: true });
  if (p[0] === 'noop') return;
  if (p[0] === 'cb') {                       // زر أضافه المشرف
    const b = await env.DB.prepare('SELECT * FROM cbtn WHERE id=?').bind(Number(p[1])).first();
    return b && send(b.body);
  }
  if (p[0] === 'more') {
    const rl = await role(env, chat);
    const rows = pairRows(LAYOUT.more);
    if (rl) rows.push([{ text: PANEL_TITLE[rl], callback_data: 'x:op:home' }, { text: '📘 دليل المشرف', callback_data: 'x:op:guide' }]);
    rows.push([{ text: '↩️ القائمة الرئيسية', callback_data: 'm|99' }]);
    return send('المزيد من الأبواب والخدمات:', kb(rows));
  }
  if (p[0] === 'about') return say(env, chat, SHORT_BIO, [HOME]);
  if (p[0] === 'how') return send('كيف تبحث؟\n\n• اكتب سؤالك كما تسأل الشيخ، مثل: ما حكم الاحتفال بالمولد؟ فيجمع لك البوت ما قاله الشيخ، وتحته الصوتيات والأجوبة.\n• أو اكتب كلمات قليلة، مثل: الرد على الصوفية.\n• أو اختر بابًا من الأزرار، أو «السلاسل العلمية والدورات».\n• مع كل صوتية الدقيقة التي ورد فيها الكلام، فتختار: الصوتية، أو التفريغ، أو الاثنين.\n\nإن لم تجد شيئًا فجرّب لفظًا آخر أو كلمات أقل.', kb([[{ text: '↩️ القائمة الرئيسية', callback_data: 'm|99' }]]));
  if (p[0] === 'new') {
    const { results } = await env.DB.prepare("SELECT n, kind, title, dur FROM item WHERE kind IN ('a','p','s') ORDER BY n DESC LIMIT 12").all();
    const rows = results.map(r => [{ text: `${ICON[r.kind]} ${cut(bare(r.title), 48)}`, callback_data: `o|${r.n}|-1` }]);
    rows.push([{ text: '↩️ القائمة الرئيسية', callback_data: 'm|99' }]);
    return send('أحدث ما نُشر من دروس الشيخ ومقالاته:', kb(rows));
  }
  if (p[0] === 'st') {
    const items = (await env.DB.prepare('SELECT kind, count(*) c, coalesce(sum(dur),0) d FROM item GROUP BY kind').all()).results;
    const kn = k => items.find(x => x.kind === k) || { c: 0, d: 0 };
    const users = (await env.DB.prepare('SELECT count(*) c FROM users').first()).c;
    const hours = Math.round(kn('a').d / 3600);
    return send(`إحصائيات البوت\n\n• الصوتيات: ${AR(kn('a').c)} صوتية، نحو ${AR(hours)} ساعة\n• الأجوبة والمقالات: ${AR(kn('p').c + kn('s').c)}\n• الكتب: ${AR(kn('k').c)}\n• المستخدمون: ${AR(users)}`, kb([[{ text: '↩️ القائمة الرئيسية', callback_data: 'm|99' }]]));
  }
  if (p[0] === 'rep') { await setSt(env, chat, 'rep'); return send('اكتب رسالتك أو الخطأ الذي وجدته، وتصل إلى الإدارة:'); }
  const rl = await role(env, chat);
  if (!rl) return;
  const lead = rl !== 'adm';
  switch (p[0]) {
    case 'ox': {
      const st = await getSt(env, chat) || '';
      await setSt(env, chat, null);
      if (p[1] !== 'yes' || !st.startsWith('ops:')) return edit(['تمام، لم أنفّذ شيئًا.', null]);
      await tgr(env, 'editMessageReplyMarkup', { chat_id: chat, message_id: mid, reply_markup: kb([[{ text: 'جارٍ التنفيذ…', callback_data: 'x:noop' }]]) });
      try { return await execOps(env, chat, JSON.parse(st.slice(4))); } catch (e) { return send('تعذّر التنفيذ، أعد طلبك.'); }
    }
    case 'bc': {
      const st = await getSt(env, chat) || '';
      if (p[1] === 'ok' && st.startsWith('bcp:')) { await setSt(env, chat, 'bcpin:' + st.slice(4)); return send('أدخل رمز التأكيد لإرسال الرسالة للجميع:'); }
      await setSt(env, chat, null); return edit(['أُلغي الإرسال.', null]);
    }
    case 'rv': await setSt(env, chat, 'reply:' + p[1]); return send('اكتب ردك، ويصله داخل البوت:');
    case 'rd':
      await env.DB.prepare('UPDATE reports SET done=1, by_name=? WHERE id=?').bind(await nameOf(env, chat), Number(p[1])).run();
      return tgr(env, 'editMessageReplyMarkup', { chat_id: chat, message_id: mid, reply_markup: kb([[{ text: 'تمّ', callback_data: 'x:noop' }]]) });
    case 'op': {
      const what = p[1];
      if (what === 'home') return edit(await panel(env, chat, rl));
      if (what === 'guide') return sendGuide(env, chat);
      if (what === 'stats') return edit([await statsText(env), kb([[{ text: 'تحديث', callback_data: 'x:op:stats' }], [{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])]);
      if (what === 'bc') { await setSt(env, chat, 'bc'); return send('أرسل الآن الرسالة التي تصل لجميع المستخدمين (نصًّا أو صورة أو صوتًا أو فيديو):'); }
      if (what === 'rep') {
        const { results } = await env.DB.prepare('SELECT * FROM reports WHERE done=0 ORDER BY id DESC LIMIT 8').all();
        if (!results.length) return edit(['لا رسائل جديدة.', kb([[{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])]);
        for (const r of results.reverse()) await send(`🚩 من ${r.name} (${r.user}):\n\n${cut(r.text, 3500)}`, kb([[{ text: 'رد عليه', callback_data: `x:rv:${r.id}` }, { text: 'تمّ', callback_data: `x:rd:${r.id}` }]]));
        return;
      }
      if (what === 'rules') {
        const { results } = await env.DB.prepare('SELECT id, text FROM rules ORDER BY id').all();
        const rows = results.map(r => [{ text: '🗑 ' + cut(r.text, 40), callback_data: `x:rl:del:${r.id}` }]);
        rows.push([{ text: '➕ أمر جديد', callback_data: 'x:rl:add' }], [{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]);
        return edit(['📌 الأوامر التي تعلّمها البوت (اضغط لحذف أمر):\n\n' + (results.map((r, i) => `${AR(i + 1)}. ${r.text}`).join('\n') || 'لا أوامر بعد.'), kb(rows)]);
      }
      if (!lead) return;
      if (what === 'adm') {
        const gens = (await env.DB.prepare('SELECT g.id, u.name FROM gadmins g LEFT JOIN users u ON u.id=g.id').all()).results;
        const adms = (await env.DB.prepare('SELECT a.id, u.name, p.parent FROM admins a LEFT JOIN users u ON u.id=a.id LEFT JOIN adm_parent p ON p.id=a.id').all()).results;
        const rows = [];
        for (const r of gens) rows.push([{ text: `🎖 ${r.name || r.id}` + (rl === 'dev' ? ' — إزالة' : ''), callback_data: rl === 'dev' ? `x:ad:gdel:${r.id}` : 'x:noop' }]);
        for (const r of adms) rows.push([{ text: `🛡 ${r.name || r.id} — إزالة`, callback_data: `x:ad:del:${r.id}` }]);
        if (rl === 'dev') {
          const reqs = (await env.DB.prepare('SELECT r.id, u.name FROM admin_req r LEFT JOIN users u ON u.id=r.id').all()).results;
          for (const r of reqs) rows.push([{ text: `📝 ${r.name || r.id}: قبول`, callback_data: `x:ad:ok:${r.id}` }, { text: 'رفض', callback_data: `x:ad:no:${r.id}` }]);
        }
        rows.push([{ text: '➕ إضافة مشرف برقم حسابه', callback_data: 'x:ad:add' }], [{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]);
        return edit([`📋 المشرفون (🎖 مشرف عام، 🛡 مشرف)\n\nرمز تابعيك: ${await inviteCode(chat)}`, kb(rows)]);
      }
      if (what === 'log' || what === 'flog') {
        let q;
        if (rl === 'dev' && what === 'log') q = env.DB.prepare('SELECT * FROM log ORDER BY id DESC LIMIT 25');
        else q = env.DB.prepare('SELECT * FROM log WHERE who=? OR who IN (SELECT id FROM adm_parent WHERE parent=?) ORDER BY id DESC LIMIT 25').bind(chat, chat);
        const { results } = await q.all();
        const lines = [];
        for (const r of results) lines.push(`▪️ ${await nameOf(env, r.who)}: ${r.action}${r.detail ? ' — ' + cut(r.detail, 90) : ''}\n   ${new Date((r.at + 3 * 3600) * 1000).toISOString().slice(0, 16).replace('T', ' ')}`);
        return edit([cut((what === 'log' ? '📜 سجلّ المشرفين\n\n' : '📜 سجلّك وسجلّ تابعيك\n\n') + (lines.join('\n') || 'لا شيء بعد.'), 4000), kb([[{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])]);
      }
      return;
    }
    case 'rl': {
      if (p[1] === 'add') { await setSt(env, chat, 'rule'); return send('اكتب الأمر الذي يتعلّمه البوت ويعمل به:'); }
      if (p[1] === 'del') {
        const r = await env.DB.prepare('SELECT text FROM rules WHERE id=?').bind(Number(p[2])).first();
        await env.DB.prepare('DELETE FROM rules WHERE id=?').bind(Number(p[2])).run(); RULES.at = 0;
        await logIt(env, chat, 'حذف أمرًا', r && r.text);
        return edit(['حُذف الأمر.', kb([[{ text: '📌 الأوامر', callback_data: 'x:op:rules' }]])]);
      }
      return;
    }
    case 'ad': {
      if (!lead) return;
      const id = Number(p[2]);
      if (p[1] === 'add') { await setSt(env, chat, 'addadm'); return send('أرسل رقم حساب المشرف في تيليجرام (أرقام):'); }
      if (p[1] === 'ok' && rl === 'dev') {
        await env.DB.batch([env.DB.prepare('INSERT OR IGNORE INTO admins(id) VALUES(?)').bind(id), env.DB.prepare('DELETE FROM admin_req WHERE id=?').bind(id),
          env.DB.prepare('INSERT INTO adm_parent(id,parent) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET parent=excluded.parent').bind(id, chat)]);
        await logIt(env, chat, 'قبل طلب إشراف', `${await nameOf(env, id)} (${id})`);
        await say(env, id, 'قُبل طلبك، وصرت مشرفًا. وهذا دليلك:');
        await sendGuide(env, id);
        return edit(['قُبل، وصار مشرفًا.', null]);
      }
      if (p[1] === 'no' && rl === 'dev') {
        await env.DB.prepare('DELETE FROM admin_req WHERE id=?').bind(id).run();
        await say(env, id, 'لم يُقبل طلب الإشراف.');
        return edit(['رُفض الطلب.', null]);
      }
      if (p[1] === 'del') {
        await env.DB.batch([env.DB.prepare('DELETE FROM admins WHERE id=?').bind(id), env.DB.prepare('DELETE FROM adm_parent WHERE id=?').bind(id)]);
        await logIt(env, chat, 'أزال مشرفًا', `${await nameOf(env, id)} (${id})`);
        return edit(['أُزيل المشرف.', kb([[{ text: '📋 المشرفون', callback_data: 'x:op:adm' }]])]);
      }
      if (p[1] === 'gdel' && rl === 'dev') {
        await env.DB.prepare('DELETE FROM gadmins WHERE id=?').bind(id).run();
        await logIt(env, chat, 'أزال مشرفًا عامًا', `${await nameOf(env, id)} (${id})`);
        return edit(['أُزيل المشرف العام.', kb([[{ text: '📋 المشرفون', callback_data: 'x:op:adm' }]])]);
      }
      return;
    }
    case 'wl': {
      if (!lead) return;
      if (p[1] === 'show') return edit(['✏️ رسالة الترحيب الحالية:\n\n' + await welcomeText(env), kb([[{ text: 'تعديلها', callback_data: 'x:wl:edit' }, { text: 'الأصلية', callback_data: 'x:wl:reset' }], [{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])]);
      if (p[1] === 'edit') { await setSt(env, chat, 'welcome'); return send('اكتب رسالة الترحيب الجديدة كاملة:'); }
      if (p[1] === 'reset') { await setKV(env, 'welcome', null); WEL.at = 0; await logIt(env, chat, 'أرجع رسالة الترحيب الأصلية', ''); return edit(['رجعت رسالة الترحيب الأصلية.', kb([[{ text: '↩️ اللوحة', callback_data: 'x:op:home' }]])]); }
      return;
    }
    case 'pf': {
      if (!lead) return;
      if (p[1] === 'home') return edit(await profilePanel(env));
      if (p[1] === 'photo') { await setSt(env, chat, 'botphoto'); return send('أرسل الآن الصورة الجديدة للبوت (صورة، لا ملف):'); }
      if (PROFILE[p[1]]) { await setSt(env, chat, 'pf:' + p[1]); return send(`اكتب ${PROFILE[p[1]].name} الجديد (حتى ${AR(PROFILE[p[1]].max)} حرفًا):`); }
      return;
    }
    case 'lo': {
      if (!lead) return;
      const L0 = await loadLayout(env, true);
      const L = { main: [...L0.main], more: [...L0.more], hidden: [...L0.hidden] };
      const drop = id => { for (const k of ['main', 'more', 'hidden']) L[k] = L[k].filter(x => x !== id); };
      if (p[1] === 'u' || p[1] === 'd') {
        const arr = p[2] === 'm' ? L.main : L.more;
        const i = Number(p[3]), j = p[1] === 'u' ? i - 1 : i + 1;
        if (j >= 0 && j < arr.length) { [arr[i], arr[j]] = [arr[j], arr[i]]; await saveLayout(env, L); await logIt(env, chat, 'رتّب الأزرار', (btnOf(arr[j]) || {}).text); }
      } else if (p[1] === 'x') {
        const toMore = L.main.includes(p[2]);
        drop(p[2]); (toMore ? L.more : L.main).push(p[2]); await saveLayout(env, L);
        await logIt(env, chat, 'نقل زرًا', `${(btnOf(p[2]) || {}).text} → ${toMore ? 'المزيد' : 'الرئيسية'}`);
      } else if (p[1] === 'h') { drop(p[2]); L.hidden.push(p[2]); await saveLayout(env, L); await logIt(env, chat, 'أخفى زرًا', (btnOf(p[2]) || {}).text); }
      else if (p[1] === 's') { drop(p[2]); L.more.push(p[2]); await saveLayout(env, L); await logIt(env, chat, 'أظهر زرًا', (btnOf(p[2]) || {}).text); }
      else if (p[1] === 'reset') { await setKV(env, 'layout', null); LAYOUT.at = 0; await logIt(env, chat, 'أرجع ترتيب الأزرار الأصلي', ''); }
      else if (p[1] === 'del') { await env.DB.prepare('DELETE FROM cbtn WHERE id=?').bind(Number(p[2])).run(); LAYOUT.at = 0; await logIt(env, chat, 'حذف زرًا', p[2]); }
      else if (p[1] === 'new') { await setSt(env, chat, 'cbt1'); return send('اكتب اسم الزر الجديد (ويمكن أن تبدأه برمز):'); }
      return edit(await layoutPanel(env));
    }
    case 'dl': {
      const back = [{ text: '↩️ الدرس اليومي', callback_data: 'x:dl:home' }];
      if (p[1] === 'home') return edit(await dailyPanel(env));
      if (p[1] === 'st') return edit([await dailyStatsText(env), kb([[{ text: 'تحديث', callback_data: 'x:dl:st' }], back])]);
      if (p[1] === 'addch') { await setSt(env, chat, 'addch'); return send('أضف البوت مشرفًا في القناة أولًا، ثم أرسل معرّفها مثل @salmansalehalemad، أو أعد توجيه أي منشور منها إلى هنا:'); }
      if (p[1] === 'dest') {
        const { results } = await env.DB.prepare('SELECT chat, title FROM daily_dest ORDER BY title').all();
        const rows = results.map(r => [{ text: `🗑 ${cut(r.title || String(r.chat), 35)}`, callback_data: `x:dl:rm:${r.chat}` }]);
        rows.push(back);
        return edit([results.length ? 'القنوات والمجموعات (اضغط لإيقاف الدرس اليومي فيها):' : 'لا توجد بعد.\nأضف البوت مشرفًا في القناة أو المجموعة، ثم اكتب فيها /daily', kb(rows)]);
      }
      if (p[1] === 'rm') {
        await env.DB.prepare('DELETE FROM daily_dest WHERE chat=?').bind(Number(p[2])).run();
        await logIt(env, chat, 'أوقف الدرس اليومي في', p[2]);
        return edit(['أُوقف فيها.', kb([back])]);
      }
      if (p[1] === 'sdel') {
        await env.DB.prepare('DELETE FROM daily_slot WHERE id=?').bind(Number(p[2])).run();
        await logIt(env, chat, 'حذف موعدًا من الدرس اليومي', p[2]);
        return edit(await dailyPanel(env));
      }
      if (p[1] === 'new') return edit(['اختر ساعة الموعد الجديد (بتوقيت مكة):', kb([...hourGrid('x:dl:nh'), back])]);
      if (p[1] === 'nh') return edit([`الموعد: ${hourName(p[2])}. ماذا يُرسل فيه؟`, kb([[{ text: '📚 سلسلة بالترتيب', callback_data: `x:dl:nm:${p[2]}:s` }, { text: '🎲 دروس متفرقة', callback_data: `x:dl:nm:${p[2]}:r` }], back])]);
      if (p[1] === 'nm') {
        if (p[3] === 'r') { await addSlot(env, chat, p[2], 'random'); return edit(await dailyPanel(env)); }
        const gs = await groups(env);
        const rows = gs.slice(0, 60).map((g, i) => [{ text: `📚 ${cut(g[0], 40)} (${AR(g[1].length)})`, callback_data: `x:dl:ns:${p[2]}:${i}` }]);
        rows.push(back);
        return edit(['اختر السلسلة التي يُرسل منها درس كل يوم بالترتيب:', kb(rows)]);
      }
      if (p[1] === 'ns' || p[1] === 'ns2') {
        const h = p[1] === 'ns' ? p[2] : p[3], gi = Number(p[1] === 'ns' ? p[3] : p[2]);
        const g = (await groups(env))[gi];
        if (!g) return;
        await addSlot(env, chat, h, 'series', g[0]);
        return send(`صارت «${g[0]}» تُرسل كل يوم ${hourName(h)} بتوقيت مكة، درسًا درسًا بالترتيب.\nوإذا انتهت نبّهتك.`, kb([back]));
      }
      if (p[1] === 'set') {
        const g = (await groups(env))[Number(p[2])];
        if (!g) return;
        return send(`«${g[0]}»: في أي ساعة تُرسل كل يوم (بتوقيت مكة)؟`, kb([...hourGrid(`x:dl:ns2:${p[2]}`), back]));
      }
      if (p[1] === 'q') {
        const { results } = await env.DB.prepare('SELECT q.id, i.title FROM daily_q q LEFT JOIN item i ON i.n=q.n ORDER BY q.id LIMIT 20').all();
        const rows = results.map(r => [{ text: `🗑 ${cut(bare(r.title || 'درس'), 38)}`, callback_data: `x:dl:qrm:${r.id}` }]);
        rows.push(back);
        return edit(['قائمة الدروس المحددة (تُرسل قبل غيرها، درس في كل موعد):\n\nلإضافة درس: افتح أي درس في البوت، ثم اضغط «📅 أضفه لقائمة الدرس اليومي» تحته.', kb(rows)]);
      }
      if (p[1] === 'qrm') { await env.DB.prepare('DELETE FROM daily_q WHERE id=?').bind(Number(p[2])).run(); return edit(['حُذف من القائمة.', kb([back])]); }
      if (p[1] === 'qadd') {
        await env.DB.prepare('INSERT INTO daily_q(n,by) VALUES(?,?)').bind(Number(p[2]), chat).run();
        await logIt(env, chat, 'أضاف درسًا لقائمة الدرس اليومي', p[2]);
        return send('أُضيف إلى قائمة الدرس اليومي.');
      }
      if (p[1] === 'now') return send(`أُرسل الدرس إلى ${AR(await sendNow(env, chat))} قناة ومجموعة.`, kb([back]));
      return;
    }
  }
}

async function update(env, u) {
  await ensure(env);
  await ensureHook(env);
  await loadLayout(env);
  if (u.channel_post) return onChannelPost(env, u.channel_post);
  if (u.my_chat_member) return channelJoined(env, u.my_chat_member, await isLead(env, u.my_chat_member.from.id));
  const m = u.message;
  if (m && m.chat && (m.chat.type === 'group' || m.chat.type === 'supergroup')) return onGroupMessage(env, m);
  if (m && m.chat && m.chat.type === 'private') {
    await seen(env, m);
    if (await staffText(env, m)) return;
    const text = (m.text || '').trim();
    if (!text) return say(env, m.chat.id, 'اكتب ما تبحث عنه كتابةً.');
    if (await openMode(env, m.chat.id, text)) return;
    if (/^\/(start|menu)/.test(text)) return menu(env, m.chat.id, 0);
    if (/^\/help/.test(text)) return say(env, m.chat.id, HELLO);
    const rl = await role(env, m.chat.id);
    if (rl && !text.startsWith('/') && await staffChat(env, m.chat.id, text, rl)) return;
    return onText({ ...env, END: Date.now() + 26000 }, m.chat.id, text.replace(/^\/\S+\s*/, '') || text);
  }
  const c = u.callback_query;
  if (c && c.message) {
    await tg(env, 'answerCallbackQuery', { callback_query_id: c.id });
    const chat = c.message.chat.id;
    if (String(c.data || '').startsWith('x:')) return staffCallback(env, c);
    const [op, a, b] = String(c.data || '').split('|');
    if (op === 'q') return onText({ ...env, END: Date.now() + 26000 }, chat, String(c.data).slice(2), 'search');
    const n = parseInt(a, 10), at = parseInt(b, 10);
    if (!Number.isFinite(n)) return;
    const msg = c.message.message_id;
    if (op === 'M') return menu(env, chat, msg);
    if (op === 'A') return allSeries(env, chat, msg, n);
    if (op === 'T') return topic(env, chat, msg, n);
    if (op === 'S') return lessons(env, chat, msg, n, Number.isFinite(at) ? at : 0);
    if (op === 'W') return say(env, chat, SHORT_BIO, [HOME]);
    if (op === 'g') {
      const m = (c.message.text || '').match(/«([^»]+)»/);
      const q = m ? m[1].replace(/…$/, '') : '';
      return q ? onText({ ...env, END: Date.now() + 26000 }, chat, q, 'search') : null;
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
    if (u.pathname.startsWith('/live/')) return live(request, env);
    if (u.pathname.startsWith('/tr/')) return tafreegh(request, env, ctx, live);
    if (request.method === 'GET' && u.pathname === '/api/search') {
      try { return await apiSearch(env, u); } catch (e) { return json({ results: [], error: String(e) }, 500); }
    }
    if (request.method === 'GET' && u.pathname === '/api/answer') {
      try { return await apiAnswer(env, u); } catch (e) { return json({ answer: '', results: [], error: String(e) }, 500); }
    }
    // A dry run of the bot's reply (no message is sent), for testing.
    if (request.method === 'GET' && u.pathname === '/api/models' && env.GEMINI_KEY) {
      const r = await fetch('https://generativelanguage.googleapis.com/v1beta/models?pageSize=200', { headers: { 'x-goog-api-key': env.GEMINI_KEY } });
      const j = await r.json().catch(() => ({}));
      return json({ models: (j.models || []).filter(m => (m.supportedGenerationMethods || []).includes('generateContent')).map(m => m.name) });
    }
    if (request.method === 'GET' && u.pathname === '/api/try') {
      const out = [];
      await onText({ ...env, OUT: out, END: Date.now() + 26000 }, 0, (u.searchParams.get('q') || '').slice(0, 200));
      return json({ out });
    }
    if (request.method !== 'POST') return new Response('ok');
    if (!env.HOOK || request.headers.get('x-telegram-bot-api-secret-token') !== env.HOOK) {
      return new Response('no', { status: 403 });
    }
    const upd = await request.json().catch(() => null);
    const t0 = Date.now();
    if (upd) ctx.waitUntil(update(env, upd).catch(e => console.log('error', String(e && e.stack || e))).then(async () => {
      try {
        const d = ymDate(), q = [bump(env, `d:${d}:ms`, Date.now() - t0), bump(env, `d:${d}:cnt`)];
        if (env.aiN) { q.push(bump(env, `d:${d}:aims`, env.aiMs), bump(env, `d:${d}:ain`, env.aiN)); env.aiMs = 0; env.aiN = 0; }
        if (upd.message || upd.callback_query) await env.DB.batch(q);
      } catch (e) { /* الإحصاء فقط */ }
    }));
    return new Response('ok');
  },
  // كل دقيقة: الرسالة للجميع على دفعات، ثم الدرس اليومي في مواعيده
  async scheduled(event, env, ctx) {
    ctx.waitUntil(runPush(env).catch(e => console.log('push', String(e))));
    ctx.waitUntil((async () => {
      await ensure(env);
      let busy = false;
      try { busy = await runJobs(env); } catch (e) { console.log('jobs', String(e)); }
      if (!busy) { try { await runDaily(env); } catch (e) { console.log('daily', String(e)); } }
    })());
  },
};

