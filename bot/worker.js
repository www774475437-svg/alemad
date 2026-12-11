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
const WHO = [{ text: '👤 التعريف بالشيخ', callback_data: 'W|0' }];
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
    const body = a ? `👤 ${a}\n\n🌐 ترجمة الشيخ كاملة في موقعه: https://sh-salman.com` : SHORT_BIO;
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
const TOPIC_ICON = ['📘', '🛡', '⚖️', '📖', '📜', '🌿', '🕌', '✍️', '🎙', '💬', '📝', '📚'];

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
  const all = await series(env);
  const count = new Map();
  for (const s of all) count.set(s.topic, (count.get(s.topic) || 0) + s.c);
  const names = TOPIC_NAMES.filter(n => count.get(n));
  const keys = [[{ text: '📚 السلاسل العلمية والدورات', callback_data: 'A|0' }]];
  for (let i = 0; i < names.length; i += 2) {
    keys.push(names.slice(i, i + 2).map(n =>
      ({ text: `${TOPIC_ICON[TOPIC_NAMES.indexOf(n)]} ${n}`, callback_data: `T|${TOPIC_NAMES.indexOf(n)}` })));
  }
  keys.push([{ text: '📣 قناة الشيخ في تيليجرام', url: 'https://t.me/salmansalehalemad' }]);
  return keys;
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
  return show(env, chat, msg, MENU_TEXT, await menuKeys(env));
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
  keys.push([{ text: `↩ ${s.topic}`, callback_data: `T|${t}` }, { text: '🏠 الأبواب', callback_data: 'M|0' }]);
  return show(env, chat, msg,
    `📂 ${s.sec}\n${rows.length} ${s.kind === 'a' ? 'درسًا' : 'مقالة'} · الصفحة ${page + 1} من ${pages}\n\nاختر الدرس:`, keys);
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

async function update(env, u) {
  const m = u.message;
  if (m && m.chat && m.chat.type === 'private') {
    const text = (m.text || '').trim();
    if (!text) return say(env, m.chat.id, 'اكتب ما تبحث عنه كتابةً.');
    if (/^\/(start|menu)/.test(text)) return menu(env, m.chat.id, 0);
    if (/^\/help/.test(text)) return say(env, m.chat.id, HELLO);
    return onText({ ...env, END: Date.now() + 26000 }, m.chat.id, text.replace(/^\/\S+\s*/, '') || text);
  }
  const c = u.callback_query;
  if (c && c.message) {
    await tg(env, 'answerCallbackQuery', { callback_query_id: c.id });
    const chat = c.message.chat.id;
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
    if (upd) ctx.waitUntil(update(env, upd).catch(e => console.log('error', String(e && e.stack || e))));
    return new Response('ok');
  },
};

