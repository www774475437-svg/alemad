// الإشعارات: كل دقيقة ينظر في قاعدة التطبيق، فإن وجد سؤالاً جديدًا أخبر الشيخ ومشرفيه، وإن وجد جوابًا
// أخبر صاحبه، وإن بدأ بث مباشر أخبر المتابعين. لا يُكتب في الإشعار شيء من نص السؤال ولا الجواب.
// يعمل حين يوضع مفتاح الخدمة في FCM_SA، وقبله لا يفعل شيئًا.
const b64 = b => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const txt = s => new TextEncoder().encode(s);

let TOKEN = null, UNTIL = 0;
async function access(sa) {
  if (TOKEN && Date.now() < UNTIL) return TOKEN;
  const now = Math.floor(Date.now() / 1000);
  const head = b64(txt(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  const body = b64(txt(JSON.stringify({
    iss: sa.client_email, aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging',
  })));
  const der = Uint8Array.from(atob(sa.private_key.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')), c => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = b64(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, txt(`${head}.${body}`)));
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${body}.${sig}` }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error(`token: ${j.error || r.status}`);
  TOKEN = j.access_token; UNTIL = Date.now() + 50 * 60000;
  return TOKEN;
}

export function pushMessage(topic, title, body, open, id) {
  return {
    message: {
      topic, notification: { title, body }, data: { open },
      android: { priority: 'HIGH', collapse_key: id.slice(0, 60), notification: { channel_id: 'questions', tag: id.slice(0, 60), sound: 'default' } },
      apns: { headers: { 'apns-priority': '10', 'apns-collapse-id': id.slice(0, 60) }, payload: { aps: { sound: 'default' } } },
    },
  };
}

/// What to send, from what the database holds. [seen] tells what was already sent.
export function decide({ asked, replied, live, liveBefore }) {
  const out = [];
  for (const d of asked) {
    if (d.f.fromSheikh || d.f.fromLive || d.f.status !== 'new') continue;
    out.push({ key: `q:${d.id}`, msg: ['staff', 'سؤال جديد', 'وصل سؤال جديد إلى «اسأل الشيخ»', 'questions'] });
  }
  for (const d of replied) {
    if (!d.f.uid || !d.f.reply) continue;
    out.push({ key: `r:${d.id}:${d.f.replyAt}`, msg: [`u_${d.f.uid}`, d.f.fromSheikh ? 'رسالة من الشيخ' : 'وصل جواب سؤالك', 'افتح «اسأل الشيخ» لقراءتها'.replace('لقراءتها', d.f.fromSheikh ? 'لقراءتها' : 'لقراءة الجواب'), 'answer'] });
  }
  if (live.on && live.phase === 'wait' && live.rec) {
    const m = Math.max(1, Math.round((live.begin - Date.now()) / 60000));
    out.push({ key: `w:${live.rec}`, msg: ['live', m > 10 ? `البث بعد ${m} دقيقة` : m > 2 ? `البث بعد ${m} دقائق` : 'يبدأ البث بعد قليل', live.title || 'الشيخ سلمان العماد', 'live'] });
  } else if (live.on && live.room && live.room !== liveBefore) {
    out.push({ key: `l:${live.rec || live.room}`, msg: ['live', 'الشيخ في بث مباشر الآن', live.title || 'ادخل واستمع', 'live'] });
  }
  return out;
}

const plain = v => v == null ? null : 'stringValue' in v ? v.stringValue : 'booleanValue' in v ? v.booleanValue
  : 'timestampValue' in v ? v.timestampValue : 'integerValue' in v ? Number(v.integerValue) : null;
const doc = d => ({ id: d.name.split('/').pop(), f: Object.fromEntries(Object.entries(d.fields || {}).map(([k, v]) => [k, plain(v)])) });

const wire = v => typeof v === 'boolean' ? { booleanValue: v } : typeof v === 'number' ? { integerValue: String(Math.round(v)) } : { stringValue: String(v) };
/** The broadcast as the app's database holds it (config/live). [loud]: the phones are told to read it again. */
export async function tellApp(env, live, loud) {
  if (!env.FCM_SA) return;
  const sa = JSON.parse(env.FCM_SA), base = `projects/${sa.project_id}/databases/(default)/documents`;
  const writes = [{ update: { name: `${base}/config/live`, fields: Object.fromEntries(Object.entries(live).map(([k, v]) => [k, wire(v)])) } }];
  if (loud) writes.push({ update: { name: `${base}/answers/_ver`, fields: {} }, updateTransforms: [{ fieldPath: 'at', setToServerValue: 'REQUEST_TIME' }] });
  const r = await fetch(`https://firestore.googleapis.com/v1/${base}:commit`, {
    method: 'POST', headers: { authorization: `Bearer ${await access(sa)}`, 'content-type': 'application/json' }, body: JSON.stringify({ writes }) });
  if (!r.ok) throw new Error(`firestore ${r.status} ${(await r.text()).slice(0, 160)}`);
}

/** Questions that were left in a broadcast, put among those of «اسأل الشيخ» as if each had been asked there. */
export async function tellAsk(env, list) {
  if (env.TEST_TOKEN) return;
  if (!env.FCM_SA) throw new Error('no key');
  const sa = JSON.parse(env.FCM_SA), base = `projects/${sa.project_id}/databases/(default)/documents`;
  const writes = list.map(q => ({
    update: { name: `${base}/questions/live${crypto.randomUUID().replace(/-/g, '')}`,
      fields: Object.fromEntries(Object.entries({ uid: q.uid, text: q.text, chapter: '', ...(q.name ? { name: q.name } : {}), status: 'new', reply: '', published: false, fromLive: q.live }).map(([k, v]) => [k, wire(v)])) },
    updateTransforms: [{ fieldPath: 'at', setToServerValue: 'REQUEST_TIME' }],
  }));
  const r = await fetch(`https://firestore.googleapis.com/v1/${base}:commit`, {
    method: 'POST', headers: { authorization: `Bearer ${await access(sa)}`, 'content-type': 'application/json' }, body: JSON.stringify({ writes }) });
  if (!r.ok) throw new Error(`firestore ${r.status} ${(await r.text()).slice(0, 160)}`);
}

export async function runPush(env) {
  if (!env.FCM_SA) return 'no key';
  const sa = JSON.parse(env.FCM_SA);
  const auth = { authorization: `Bearer ${await access(sa)}`, 'content-type': 'application/json' };
  const base = `https://firestore.googleapis.com/v1/projects/${sa.project_id}/databases/(default)/documents`;
  const since = new Date(Date.now() - 6 * 60000).toISOString();
  const after = async field => {
    const r = await fetch(`${base}:runQuery`, {
      method: 'POST', headers: auth, body: JSON.stringify({
        structuredQuery: {
          from: [{ collectionId: 'questions' }], limit: 40, orderBy: [{ field: { fieldPath: field } }],
          where: { fieldFilter: { field: { fieldPath: field }, op: 'GREATER_THAN', value: { timestampValue: since } } },
        },
      }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`read ${field}: ${r.status}`);
    return j.filter(x => x.document).map(x => doc(x.document));
  };
  const one = async () => {
    const r = await fetch(`${base}/config/live`, { headers: auth });
    return r.ok ? doc(await r.json()).f : {};
  };
  await env.DB.prepare('CREATE TABLE IF NOT EXISTS pushed(k TEXT PRIMARY KEY, at INTEGER)').run();
  const [asked, replied, live] = await Promise.all([after('at'), after('replyAt'), one()]);
  // a lesson that was already on when this began is not announced late: its room is the hour it started
  const fresh = live.on && Number(live.room) > Date.now() - 20 * 60000 ? live : {};
  let sent = 0;
  for (const x of decide({ asked, replied, live: fresh, liveBefore: null })) {
    const mark = await env.DB.prepare('INSERT OR IGNORE INTO pushed(k,at) VALUES(?,?)').bind(x.key, Date.now()).run();
    if (!mark.meta.changes) continue;
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: 'POST', headers: auth, body: JSON.stringify(pushMessage(...x.msg, x.key)),
    });
    if (r.ok) sent++;
    else {
      console.log('push', x.key, r.status, (await r.text()).slice(0, 200));
      await env.DB.prepare('DELETE FROM pushed WHERE k=?').bind(x.key).run(); // tried again next minute
    }
  }
  if (sent) console.log('push sent', sent);
  await env.DB.prepare('DELETE FROM pushed WHERE at < ?').bind(Date.now() - 3 * 86400000).run();
  return sent;
}
