// The live broadcast of the app: the sheikh's phone sends its sound here (AAC, small pieces over one
// socket), everyone listening gets it at once from one long answer each, and the whole of it is kept so
// that it can be cut, named and published afterwards. One room, one object.
import { DurableObject } from 'cloudflare:workers';
import { tellApp, tellAsk } from './push.js';
import { hear, chapters } from './words.js';

const PROJECT = 'alemad-3970a';
const RATES = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
const FLUSH = 344; // frames of one kept piece, about eight seconds
const LEFT = 3 * 3600; // seconds without the sheikh's phone at all before a forgotten broadcast is closed and kept
const KEPT = 30 * 86400e3; // how long what was deleted can still be brought back
const ENDED = 3 * 3600e3; // how long people are told that a broadcast ended
const SAID = 6000; // between two comments of one person
const CORS = {
  'access-control-allow-origin': '*', 'access-control-allow-headers': 'authorization, content-type, range, *', 'access-control-allow-methods': 'GET,POST,OPTIONS',
  'access-control-expose-headers': 'content-length,content-range,accept-ranges',
};
const out = (x, status = 200) => new Response(JSON.stringify(x), { status, headers: { ...CORS, 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });

// ------------------------------------------------------------------ who is speaking

const b64 = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
let certs = null, certsAt = 0;

/** What a Firebase token says of its owner, or null when it is not a good one. */
async function claims(env, token) {
  if (env.TEST_TOKEN && String(token || '').startsWith(env.TEST_TOKEN)) { // «test» is the sheikh, «test:uid:name» a listener
    const [, uid, name] = String(token).split(':');
    return { sub: uid || 'sheikh', email: uid ? `${uid}@x` : 'test', name: name || '', test: true };
  }
  const [h, p, s] = String(token || '').split('.');
  if (!s) return null;
  const head = JSON.parse(new TextDecoder().decode(b64(h))), body = JSON.parse(new TextDecoder().decode(b64(p)));
  const now = Date.now() / 1000;
  if (head.alg !== 'RS256' || body.aud !== PROJECT || body.iss !== `https://securetoken.google.com/${PROJECT}`) return null;
  if (body.exp < now - 30 || body.iat > now + 300 || !body.sub) return null;
  if (!certs || Date.now() - certsAt > 3600e3 || !certs[head.kid]) {
    const r = await fetch('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com');
    certs = Object.fromEntries((await r.json()).keys.map(k => [k.kid, k]));
    certsAt = Date.now();
  }
  if (!certs[head.kid]) return null;
  const key = await crypto.subtle.importKey('jwk', certs[head.kid], { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  if (!await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, b64(s), new TextEncoder().encode(`${h}.${p}`))) return null;
  return body;
}

/** The one signed in: { uid, email, name, staff }, or null. */
export async function person(env, token) {
  try {
    const body = await claims(env, token);
    if (!body) return null;
    const email = body.email_verified === false ? '' : String(body.email || '').toLowerCase();
    const who = { uid: body.sub, email, name: String(body.name || ''), staff: false };
    if (body.test) { who.staff = email === 'test'; return who; }
    if (!email) return who;
    // the staff list of the app itself, read with the speaker's own token
    const r = await fetch(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents/admins/${encodeURIComponent(email)}`,
      { headers: { authorization: `Bearer ${token}` } });
    who.staff = r.ok || email === (env.DEV_EMAIL || '').toLowerCase();
    return who;
  } catch (e) { console.log('person', String(e)); return null; }
}

/** His e-mail if he is of the staff, else null. */
export async function staff(env, token) { const w = await person(env, token); return w && w.staff ? w.email : null; }

// ------------------------------------------------------------------ sound

/** The frames inside a run of ADTS bytes; what is left over (a frame cut in the middle) comes back too. */
export function frames(buf) {
  const list = [];
  let i = 0, conf = null;
  while (i + 7 <= buf.length) {
    if (buf[i] !== 0xff || (buf[i + 1] & 0xf6) !== 0xf0) { i++; continue; }
    const len = ((buf[i + 3] & 3) << 11) | (buf[i + 4] << 3) | (buf[i + 5] >> 5);
    if (len < 8) { i++; continue; }
    if (i + len > buf.length) break;
    const hd = buf[i + 1] & 1 ? 7 : 9;
    conf = { aot: (buf[i + 2] >> 6) + 1, sr: (buf[i + 2] >> 2) & 15, ch: ((buf[i + 2] & 1) << 2) | (buf[i + 3] >> 6) };
    list.push(buf.subarray(i + hd, i + len));
    i += len;
  }
  return { list, conf, rest: buf.slice(i) };
}

function adts(raw, c) {
  const n = raw.length + 7, a = new Uint8Array(n);
  a[0] = 0xff; a[1] = 0xf1;
  a[2] = ((c.aot - 1) << 6) | (c.sr << 2) | (c.ch >> 2);
  a[3] = ((c.ch & 3) << 6) | (n >> 11);
  a[4] = (n >> 3) & 255; a[5] = ((n & 7) << 5) | 0x1f; a[6] = 0xfc;
  a.set(raw, 7);
  return a;
}
const HUSH = { 1: [0x00, 0xc8, 0x00, 0x80, 0x23, 0x80], 2: [0x21, 0x00, 0x49, 0x90, 0x02, 0x19, 0x00, 0x23, 0x80] };
const join = l => { let n = 0; for (const x of l) n += x.length; const r = new Uint8Array(n); n = 0; for (const x of l) { r.set(x, n); n += x.length; } return r; };

// the head of an .m4a file over the kept frames
const u32 = (...v) => { const a = new Uint8Array(v.length * 4), d = new DataView(a.buffer); v.forEach((x, i) => d.setUint32(i * 4, x >>> 0)); return a; };
const u16 = (...v) => { const a = new Uint8Array(v.length * 2), d = new DataView(a.buffer); v.forEach((x, i) => d.setUint16(i * 2, x)); return a; };
const str = s => new TextEncoder().encode(s);
const box = (t, ...p) => { const b = join(p); return join([u32(b.length + 8), str(t), b]); };
const MATRIX = u32(0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000);

/** chunks: [{sizes: Uint16Array, bytes}] in order → the bytes before the sound. */
export function m4aHead(chunks, conf) {
  const rate = RATES[conf.sr] || 44100;
  let count = 0, bytes = 0;
  for (const c of chunks) { count += c.sizes.length; bytes += c.bytes; }
  const dur = count * 1024;
  const all = new Uint8Array(count * 4), dv = new DataView(all.buffer);
  let k = 0;
  for (const c of chunks) for (const s of c.sizes) dv.setUint32(4 * k++, s);
  const asc = u16((conf.aot << 11) | (conf.sr << 7) | (conf.ch << 3));
  const dsi = join([new Uint8Array([0x05, asc.length]), asc]);
  const dc = join([new Uint8Array([0x04, 13 + dsi.length, 0x40, 0x15, 0, 0, 0]), u32(128000, 64000), dsi]);
  const es = join([new Uint8Array([0x03, 3 + dc.length + 3, 0, 1, 0]), dc, new Uint8Array([0x06, 1, 2])]);
  const stsc = [];
  let last = -1;
  chunks.forEach((c, i) => { if (c.sizes.length !== last) { stsc.push(i + 1, c.sizes.length, 1); last = c.sizes.length; } });
  const make = base => {
    const at = [];
    let o = base;
    for (const c of chunks) { at.push(o); o += c.bytes; }
    const stbl = box('stbl',
      box('stsd', u32(0, 1), box('mp4a', u32(0), u16(0, 1), u32(0, 0), u16(conf.ch, 16, 0, 0), u32(rate * 65536), box('esds', u32(0), es))),
      box('stts', u32(0, 1, count, 1024)),
      box('stsc', u32(0, stsc.length / 3, ...stsc)),
      box('stsz', u32(0, 0, count), all),
      box('stco', u32(0, at.length), u32(...at)));
    const moov = box('moov',
      box('mvhd', u32(0, 0, 0, rate, dur, 0x10000), u16(0x100, 0), u32(0, 0), MATRIX, u32(0, 0, 0, 0, 0, 0, 2)),
      box('trak',
        box('tkhd', u32(7, 0, 0, 1, 0, dur, 0, 0), u16(0, 0, 0x100, 0), MATRIX, u32(0, 0)),
        box('mdia',
          box('mdhd', u32(0, 0, 0, rate, dur), u16(0x55c4, 0)),
          box('hdlr', u32(0, 0), str('soun'), u32(0, 0, 0), str('sound\0')),
          box('minf', box('smhd', u32(0, 0)), box('dinf', box('dref', u32(0, 1), box('url ', u32(1)))), stbl))));
    return join([box('ftyp', str('M4A '), u32(0), str('M4A mp42isom')), moov, u32(bytes + 8), str('mdat')]);
  };
  return { head: make(make(0).length), bytes, secs: dur / rate };
}

// ------------------------------------------------------------------ the room

const J = JSON.stringify;
const parse = (t, d) => { try { return t ? JSON.parse(t) : d; } catch { return d; } };
const token = req => (req.headers.get('authorization') || '').replace(/^Bearer /, '');
const line = (t, n) => String(t ?? '').replace(/\s+/g, ' ').trim().slice(0, n);

const p0 = w => w?.uid || Math.random().toString(36).slice(2);

export class LiveRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const sql = this.sql = ctx.storage.sql;
    sql.exec(`CREATE TABLE IF NOT EXISTS rec(id TEXT PRIMARY KEY, title TEXT, at INTEGER, sr INTEGER, ch INTEGER, aot INTEGER,
      frames INTEGER DEFAULT 0, state TEXT, keep TEXT, key TEXT, seq INTEGER DEFAULT 0, by TEXT)`);
    sql.exec('CREATE TABLE IF NOT EXISTS part(rec TEXT, n INTEGER, f0 INTEGER, cnt INTEGER, sizes BLOB, data BLOB, PRIMARY KEY(rec, n))');
    const has = new Set([...sql.exec('PRAGMA table_info(rec)')].map(c => c.name));
    // open: may be heard before it is published · fin: when it ended · trial: nobody sees it · tg: the message about it in the channel · sum: how many came
    // chat: the comments of the room are shown under the recording (shut until the sheikh opens them)
    // room: how the room is set (JSON) · series · who speaks · marks: moments · gone: when deleted · tele: goes to Telegram · doc: its words · job: writing it out
    for (const [c, t] of [['room', 'TEXT'], ['series', 'TEXT'], ['who', 'TEXT'], ['marks', 'TEXT'], ['gone', 'INTEGER'], ['tele', 'INTEGER'], ['doc', 'TEXT'], ['job', 'TEXT'],
      ['open', 'INTEGER'], ['fin', 'INTEGER'], ['trial', 'INTEGER'], ['tg', 'TEXT'], ['sum', 'TEXT'], ['chat', 'INTEGER']]) {
      if (!has.has(c)) sql.exec(`ALTER TABLE rec ADD COLUMN ${c} ${t}`);
    }
    // vis: «all», or «host» for the sheikh alone; dest: whom a private answer is for; q: a question put before the sheikh; done: the second it was answered at
    sql.exec(`CREATE TABLE IF NOT EXISTS msg(id INTEGER PRIMARY KEY AUTOINCREMENT, rec TEXT, at INTEGER, off REAL, uid TEXT, name TEXT, text TEXT,
      vis TEXT, dest TEXT, re INTEGER, q INTEGER DEFAULT 0, done REAL, clip TEXT, rep INTEGER DEFAULT 0)`);
    sql.exec('CREATE INDEX IF NOT EXISTS msg_rec ON msg(rec, id)');
    sql.exec('CREATE TABLE IF NOT EXISTS speaker(email TEXT PRIMARY KEY, name TEXT, at INTEGER)');
    sql.exec('CREATE TABLE IF NOT EXISTS blob(id TEXT PRIMARY KEY, rec TEXT, type TEXT, at INTEGER, data BLOB)');
    sql.exec('CREATE TABLE IF NOT EXISTS heard(rec TEXT, n INTEGER, f0 INTEGER, f1 INTEGER, tries INTEGER DEFAULT 0, body TEXT, PRIMARY KEY(rec, n))');
    sql.exec('CREATE TABLE IF NOT EXISTS head(rec TEXT, who TEXT, PRIMARY KEY(rec, who))');
    this.ears = new Set();
    this.peers = new Map(); // socket → who is in the room
    this.tail = []; // the last seconds, for whoever comes in
    this.wait = []; // frames not kept yet
    this.rest = new Uint8Array(0);
    this.voice = null; // the sheikh's phone
    this.guest = null; // the one he let speak
    this.heard = 0;
    this.heads = new Map();
    const r = this.one("SELECT * FROM rec WHERE state='live'");
    this.rec = r || null;
    if (r) {
      this.conf = r.sr === null ? null : { aot: r.aot, sr: r.sr, ch: r.ch };
      this.seq = r.seq;
      this.room = this.setup(parse(r.room, {}));
      this.room.floor = null;
      this.heard = this.seen = Date.now();
      this.beat();
    }
    this.arm();
  }

  one(q, ...a) { return [...this.sql.exec(q, ...a)][0]; }

  setup(m) {
    return { phase: 'on', begin: 0, mode: 'dars', talk: 'all', hands: true, muted: false, floor: null, book: null, photo: null, mods: [], out: [], ...m };
  }
  save() { if (this.rec) this.sql.exec('UPDATE rec SET room=? WHERE id=?', J({ ...this.room, floor: null }), this.rec.id); }

  /** Wakes up again when something waits: words to write out, or a broadcast that may have been forgotten. */
  arm() {
    const job = this.one("SELECT 1 AS x FROM heard WHERE body IS NULL AND tries < 4 LIMIT 1") || this.one("SELECT 1 AS x FROM rec WHERE job='write' LIMIT 1");
    if (job) this.ctx.storage.setAlarm(Date.now() + 1500);
    else if (this.rec) this.ctx.storage.setAlarm(Date.now() + 120e3);
  }

  async alarm() {
    if (this.rec && Date.now() - this.seen > LEFT * 1000) this.finish();
    try { await this.writeSome(); } catch (e) { console.log('write', String(e && e.stack || e)); }
    this.arm();
  }

  async fetch(req) {
    const u = new URL(req.url), p = u.pathname;
    if (p === '/live/state') return out(this.state());
    if (p === '/live/listen') return this.listen(req, u);
    if (p === '/live/room') return this.enter(req);
    if (p === '/live/talk') return this.talk(req);
    if (p === '/live/list') return this.list(req);
    if (p === '/live/rec') return this.edit(req);
    if (p === '/live/speakers') return this.speakers(req);
    if (p === '/live/put') return this.put(req, u);
    if (p === '/live/out') return this.outbox(req, u);
    if (p === '/live/tg') return this.message(req);
    let m = p.match(/^\/live\/rec\/([a-z0-9]+)\.m4a$/);
    if (m) return this.file(req, u, m[1]);
    m = p.match(/^\/live\/rec\/([a-z0-9]+)\/(text|talk)$/);
    if (m) return this.beside(u, m[1], m[2]);
    m = p.match(/^\/live\/got\/([a-z0-9]+)\.[a-z0-9]+$/);
    if (m) return this.got(m[1]);
    return out({ error: 'no such page' }, 404);
  }

  /** Seconds of sound kept until now: where a comment or a mark stands in the recording. */
  get sec() { return this.rec ? ((this.rec.frames || 0) + this.wait.length) * 1024 / (RATES[this.conf?.sr] || 44100) : 0; }
  /** All who came in since it began, each counted once. */
  get joined() { return this.rec ? Math.max(this.one('SELECT COUNT(*) AS n FROM head WHERE rec=?', this.rec.id).n, this.count) : 0; }
  get count() { let n = 0; for (const p of this.peers.values()) if (!p.boss) n++; return Math.max(n, this.ears.size); }

  /** How it stands. [inside]: said to the sheikh's own side, which alone knows of a trial. */
  state(inside) {
    if (!this.rec || (this.rec.trial && !inside)) return { on: false, last: this.last() || null };
    const r = this.room;
    return {
      ...(inside ? { trial: !!this.rec.trial, open: !!this.rec.open } : {}),
      on: true, id: this.rec.id, title: this.rec.title, series: this.rec.series || '', who: this.rec.who || '', since: this.rec.at, n: this.count, came: this.joined, now: Date.now(),
      phase: r.phase, begin: r.begin, mode: r.mode, talk: r.talk, hands: r.hands, muted: r.muted, away: r.phase === 'on' && !this.voice, floor: r.floor && r.floor.name,
      book: r.book, photo: r.photo, sound: !!this.conf && r.phase === 'on', quiet: Date.now() - this.heard > 4000,
    };
  }

  /** The one that ended a little while ago, so that whoever comes for it is told. */
  last() {
    const r = this.one("SELECT * FROM rec WHERE state<>'live' AND trial IS NULL AND gone IS NULL AND fin > ? ORDER BY fin DESC LIMIT 1", Date.now() - ENDED);
    return r ? { id: r.id, title: r.title || '', who: r.who || '', at: r.at, end: r.fin, can: r.state === 'pub' || !!r.open } : undefined;
  }
  came(who) { if (who && this.rec) this.sql.exec('INSERT OR IGNORE INTO head(rec,who) VALUES(?,?)', this.rec.id, String(who).slice(0, 64)); }

  // ---- listening

  listen(req, u) {
    if (!this.rec || this.rec.trial || this.room.phase !== 'on') return out({ on: false }, 404);
    this.came(u.searchParams.get('d'));
    const room = this;
    let ear;
    // «now»: for the sheikh hearing the one he let speak, with as little of the past as can be
    const last = u.searchParams.has('now') ? this.tail.slice(-3) : this.tail;
    const body = new ReadableStream({
      start(c) {
        ear = { c };
        if (last.length) c.enqueue(join(last));
        room.ears.add(ear);
      },
      cancel() { room.ears.delete(ear); },
    }, { highWaterMark: 1 << 20, size: x => x.length });
    req.signal?.addEventListener('abort', () => this.ears.delete(ear));
    return new Response(body, { headers: { ...CORS, 'content-type': 'audio/aac', 'cache-control': 'no-store', 'x-accel-buffering': 'no' } });
  }

  give(bytes) {
    this.tail.push(bytes);
    let n = 0;
    for (const t of this.tail) n += t.length;
    while (this.tail.length > 1 && n > 56000) n -= this.tail.shift().length;
    for (const e of this.ears) {
      try {
        if (e.c.desiredSize < -600000) throw new Error('slow');
        e.c.enqueue(bytes);
      } catch { this.ears.delete(e); try { e.c.close(); } catch { /* gone */ } }
    }
  }

  /** While nobody speaks (muted, or the line is down), silence goes out, so that no player gives up. It is not kept. */
  beat() {
    clearInterval(this.timer);
    let tick = 0;
    this.timer = setInterval(() => {
      if (!this.rec) return clearInterval(this.timer);
      if (this.voice || this.guest) this.seen = Date.now();
      if (this.room.phase === 'on' && this.conf && Date.now() - this.heard > (this.room.muted ? 600 : 2500)) {
        const f = adts(new Uint8Array(HUSH[this.conf.ch] || HUSH[1]), this.conf);
        this.give(join(Array(Math.round((RATES[this.conf.sr] || 44100) / 1024)).fill(f)));
      }
      if (this.told !== this.count) { this.told = this.count; this.all({ t: 'n', n: this.told, came: this.joined }); }
      const away = this.room.phase === 'on' && !this.voice;
      if (away !== this.wasAway) { this.wasAway = away; this.tell(); }
      if (this.told > (this.peak || 0)) this.peak = this.told;
      if (++tick % 60 === 0) this.mirror();
    }, 1000);
  }

  // ---- the people in the room

  all(m, only) { const s = J(m); for (const [ws, p] of this.peers) if (!only || only(p)) try { ws.send(s); } catch { this.peers.delete(ws); } }
  bosses(m) { this.all(m, p => p.boss || p.mod); }
  tell() { this.all({ t: 'st', ...this.state(true), trial: this.rec?.trial ? true : undefined }); }
  crowd() {
    if (this.crowding) return;
    this.crowding = setTimeout(() => {
      this.crowding = null;
      const seen = new Set(), list = [];
      for (const p of this.peers.values()) {
        if (p.boss || !p.uid || seen.has(p.uid)) continue;
        seen.add(p.uid);
        list.push({ uid: p.uid, name: p.name, hand: p.hand || 0, mod: !!p.mod, out: this.room?.out.includes(p.uid) });
      }
      list.sort((a, b) => (a.hand || 9e15) - (b.hand || 9e15));
      let no = 0;
      for (const p of this.peers.values()) if (!p.boss && !p.uid) no++;
      this.bosses({ t: 'who', list: list.slice(0, 300), guests: no });
    }, 400);
  }

  shape(m, p) {
    const x = { id: m.id, at: m.at, off: m.off, name: m.name, text: m.text, vis: m.vis, q: m.q ? 1 : 0, done: m.done, re: m.re || undefined, clip: m.clip || undefined };
    if (m.uid === 'sheikh') x.sheikh = 1;
    if (p?.uid && m.uid === p.uid) x.mine = 1;
    if (p && (p.boss || p.mod)) { x.uid = m.uid; x.rep = m.rep || 0; x.dest = m.dest || undefined; }
    return x;
  }
  sees(m, p) { return p.boss || p.mod || (m.vis === 'all' || (p.uid && (m.uid === p.uid || m.dest === p.uid))); }
  pass(m) { for (const [ws, p] of this.peers) if (this.sees(m, p)) try { ws.send(J({ t: 'm', m: this.shape(m, p) })); } catch { this.peers.delete(ws); } }
  again(id) { const m = this.one('SELECT * FROM msg WHERE id=?', id); if (m) this.pass(m); }
  add(m) {
    this.sql.exec('INSERT INTO msg(rec,at,off,uid,name,text,vis,dest,re,clip,q) VALUES(?,?,?,?,?,?,?,?,?,?,?)', this.rec.id, Date.now(), this.sec, m.uid, m.name, m.text,
      m.vis || 'all', m.dest || null, m.re || null, m.clip || null, m.q ? 1 : 0);
    const row = this.one('SELECT * FROM msg WHERE id=last_insert_rowid()');
    this.pass(row);
    return row;
  }

  enter(req) {
    if (req.headers.get('upgrade') !== 'websocket') return out({ error: 'socket' }, 426);
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    ws.addEventListener('message', async e => {
      try {
        const m = JSON.parse(e.data), p = this.peers.get(ws);
        if (m.t === 'hi') return await this.hello(ws, m);
        if (p && this.rec) await this.order(ws, p, m);
      } catch (err) { console.log('room', String(err && err.stack || err)); }
    });
    const gone = () => {
      const p = this.peers.get(ws);
      if (!this.peers.delete(ws)) return;
      if (p?.uid && this.room?.floor?.uid === p.uid && ![...this.peers.values()].some(x => x.uid === p.uid)) this.floor(null);
      this.crowd();
    };
    ws.addEventListener('close', gone);
    ws.addEventListener('error', gone);
    return new Response(null, { status: 101, webSocket: client });
  }

  async hello(ws, m) {
    const who = m.token ? await person(this.env, m.token) : null;
    const boss = !!who && !!this.rec && (who.staff || (who.email && who.email === this.rec.by));
    if (!this.rec || (this.rec.trial && !boss)) { ws.send('{"t":"end"}'); return ws.close(1000, 'end'); }
    if (!boss) this.came(m.d || p0(who));
    const p = { uid: who?.uid || null, name: line(m.name || who?.name, 40) || 'متابع', boss, mod: !!who && this.room.mods.includes(who.uid), hand: 0, last: 0 };
    const fresh = p.uid && !boss && ![...this.peers.values()].some(x => x.uid === p.uid);
    this.peers.set(ws, p);
    const rows = [...this.sql.exec('SELECT * FROM msg WHERE rec=? ORDER BY id DESC LIMIT 200', this.rec.id)].reverse().filter(x => this.sees(x, p));
    ws.send(J({ t: 'hi', boss, mod: p.mod, out: this.room.out.includes(p.uid), st: this.state(true), msgs: rows.map(x => this.shape(x, p)), marks: boss ? parse(this.rec.marks, []) : undefined }));
    if (fresh && !m.quiet && this.room.mode !== 'khutba') this.all({ t: 'in', name: p.name });
    this.crowd();
  }

  /** What someone in the room asks for. */
  async order(ws, p, m) {
    const r = this.room, no = why => ws.send(J({ t: 'no', why }));
    if (m.t === 'say') {
      const text = line(m.text, 400), now = Date.now();
      if (!text) return;
      if (p.boss) return void this.add({ uid: 'sheikh', name: this.rec.who || 'الشيخ', text });
      if (!p.uid) return no('سجّل الدخول لتكتب');
      if (r.out.includes(p.uid)) return no('أوقف المشرف كتابتك في هذا البث');
      if (r.talk === 'off') return no('التعليقات مغلقة في هذا البث');
      if (now - p.last < SAID) return no('انتظر ثواني ثم اكتب');
      p.last = now;
      return void this.add({ uid: p.uid, name: m.hide ? 'متابع' : p.name, text, vis: r.talk === 'host' || m.alone ? 'host' : 'all' });
    }
    if (m.t === 'hand') {
      if (!p.uid) return no('سجّل الدخول لترفع يدك');
      if (m.on && (!r.hands || r.out.includes(p.uid))) return no('رفع اليد مغلق الآن');
      for (const x of this.peers.values()) if (x.uid === p.uid) x.hand = m.on ? x.hand || Date.now() : 0;
      if (!m.on && r.floor?.uid === p.uid) this.floor(null);
      return this.crowd();
    }
    if (m.t === 'report' && p.uid) {
      this.sql.exec('UPDATE msg SET rep=rep+1 WHERE id=? AND rec=?', +m.id, this.rec.id);
      const x = this.one('SELECT * FROM msg WHERE id=?', +m.id);
      if (x) this.bosses({ t: 'm', m: this.shape(x, { boss: true }) });
      return;
    }
    if (!p.boss && !p.mod) return;
    // ---- the sheikh, and whom he set over the comments
    if (m.t === 'del') { this.sql.exec('DELETE FROM msg WHERE id=? AND rec=?', +m.id, this.rec.id); return this.all({ t: 'del', id: +m.id }); }
    if (m.t === 'ask') { this.sql.exec('UPDATE msg SET q=?, done=NULL WHERE id=? AND rec=?', m.on === false ? 0 : 1, +m.id, this.rec.id); return this.again(+m.id); }
    if (m.t === 'out') {
      r.out = r.out.filter(x => x !== m.uid);
      if (m.on !== false) r.out.push(String(m.uid));
      this.save();
      this.all({ t: 'you', out: m.on !== false }, x => x.uid === m.uid);
      return this.crowd();
    }
    if (!p.boss) return;
    // ---- the sheikh alone
    if (m.t === 'done') { this.sql.exec('UPDATE msg SET q=1, done=? WHERE id=? AND rec=?', m.on === false ? null : this.sec, +m.id, this.rec.id); return this.again(+m.id); }
    if (m.t === 'reply') {
      const to = this.one('SELECT * FROM msg WHERE id=? AND rec=?', +m.id, this.rec.id), text = line(m.text, 600);
      if (!to || (!text && !m.clip)) return;
      return void this.add({ uid: 'sheikh', name: this.rec.who || 'الشيخ', text, clip: m.clip ? String(m.clip).slice(0, 40) : null, vis: m.open ? 'all' : 'one', dest: to.uid, re: to.id });
    }
    if (m.t === 'mod') {
      r.mods = r.mods.filter(x => x !== m.uid);
      if (m.on) r.mods.push(String(m.uid));
      for (const [w, x] of this.peers) if (x.uid === m.uid) { x.mod = !!m.on; w.send(J({ t: 'you', mod: x.mod })); }
      this.save();
      return this.crowd();
    }
    if (m.t === 'floor') return this.floor(m.uid || null);
    if (m.t === 'mark') {
      const l = parse(this.rec.marks, []);
      l.push(Math.max(0, Math.round((this.sec - 0) * 10) / 10));
      this.rec.marks = J(l);
      this.sql.exec('UPDATE rec SET marks=? WHERE id=?', this.rec.marks, this.rec.id);
      return this.bosses({ t: 'marks', list: l });
    }
    if (m.t === 'set') {
      for (const k of ['muted', 'hands']) if (typeof m[k] === 'boolean') r[k] = m[k];
      if (['all', 'host', 'off'].includes(m.talk)) r.talk = m.talk;
      if (['dars', 'khutba', 'quran'].includes(m.mode)) r.mode = m.mode;
      if (m.hands === false) for (const x of this.peers.values()) x.hand = 0;
      if (m.begin && r.phase === 'wait') r.begin = +m.begin;
      if (m.book !== undefined) r.book = m.book && { t: line(m.book.t, 160), u: String(m.book.u || '').slice(0, 600), p: +m.book.p || 1 };
      if (m.photo === null) r.photo = null;
      if (m.title !== undefined) { this.rec.title = line(m.title, 160); this.sql.exec('UPDATE rec SET title=? WHERE id=?', this.rec.title, this.rec.id); }
      if (m.series !== undefined) { this.rec.series = line(m.series, 120); this.sql.exec('UPDATE rec SET series=? WHERE id=?', this.rec.series, this.rec.id); }
      if (typeof m.open === 'boolean') { this.rec.open = m.open ? 1 : 0; this.sql.exec('UPDATE rec SET open=? WHERE id=?', this.rec.open, this.rec.id); }
      if (m.start && r.phase === 'wait') this.start();
      this.save();
      this.tell();
      if (m.title !== undefined || m.start || m.begin) this.mirror(true);
      return this.crowd();
    }
    if (m.t === 'end') this.finish();
  }

  /** Lets one listener speak (his voice takes the place of the sheikh's), or gives the word back. */
  floor(uid) {
    const p = uid && [...this.peers.values()].find(x => x.uid === uid);
    const was = this.room.floor;
    if (was && was.uid !== uid) {
      try { this.guest?.close(4001, 'floor'); } catch { /* gone */ }
      this.guest = null;
      this.all({ t: 'you', floor: false }, x => x.uid === was.uid);
    }
    this.room.floor = p ? { uid, name: p.name } : null;
    this.rest = new Uint8Array(0);
    if (p) { for (const x of this.peers.values()) if (x.uid === uid) x.hand = 0; this.all({ t: 'you', floor: true }, x => x.uid === uid); }
    this.tell();
    this.crowd();
  }

  // ---- speaking

  talk(req) {
    if (req.headers.get('upgrade') !== 'websocket') return out({ error: 'socket' }, 426);
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    ws.binaryType = 'arraybuffer';
    let ok = false;
    const stop = (why, x) => { ws.send(J({ error: why, ...x })); ws.close(4000, why); };
    ws.addEventListener('message', async e => {
      try {
        if (typeof e.data !== 'string') {
          if (ok === 'guest') { if (ws === this.guest) this.sound(new Uint8Array(e.data).subarray(4)); } else if (ok && ws === this.voice) this.host(new Uint8Array(e.data));
          return;
        }
        const m = JSON.parse(e.data);
        if (m.token !== undefined) {
          const who = await person(this.env, m.token);
          if (!who) return stop('no');
          if (m.guest) {
            if (!this.rec || this.room.floor?.uid !== who.uid) return stop('no');
            try { this.guest?.close(4000, 'moved'); } catch { /* gone */ }
            this.guest = ws; ok = 'guest'; this.rest = new Uint8Array(0);
            return ws.send(J({ ok: true, id: this.rec.id }));
          }
          const sp = who.staff ? null : this.one('SELECT * FROM speaker WHERE email=?', who.email || '-');
          if (!who.staff && !sp) return stop('no');
          // the app before 2.0 cannot return to a broadcast it left: what was left is closed, and a new one begins
          if (this.rec && m.id !== this.rec.id && m.room === undefined && !this.voice && who.staff) this.finish();
          if (this.rec && m.id !== this.rec.id) {
            if (!who.staff && this.rec.by !== who.email) return stop('busy');
            return stop('on', { id: this.rec.id, title: this.rec.title, held: !!this.voice });
          }
          if (!this.rec && m.id) return stop('ended');
          const old = this.voice;
          this.voice = ws;
          ok = true;
          try { old?.close(4000, 'moved'); } catch { /* gone */ }
          if (!this.rec) this.begin(m, who, sp);
          this.heard = this.seen = Date.now();
          ws.send(J({ ok: true, id: this.rec.id, seq: this.seq, since: this.rec.at, n: this.count, st: this.state(true) }));
          this.tell();
        } else if (!ok || ok === 'guest') ws.close(4003, 'no');
        else if (m.title !== undefined && this.rec) {
          this.rec.title = line(m.title, 160);
          this.sql.exec('UPDATE rec SET title=? WHERE id=?', this.rec.title, this.rec.id);
          this.tell(); this.mirror();
        } else if (m.end) {
          const r = this.finish();
          ws.send(J({ ended: r }));
          ws.close(1000, 'end');
        }
      } catch (err) { console.log('talk', String(err && err.stack || err)); }
    });
    const gone = () => {
      if (this.voice === ws) { this.voice = null; this.room && (this.room.muted = true); this.save(); }
      if (this.guest === ws) { this.guest = null; if (this.rec && this.room.floor) this.floor(null); }
    };
    ws.addEventListener('close', gone);
    ws.addEventListener('error', gone);
    return new Response(null, { status: 101, webSocket: client });
  }

  begin(m, who, sp) {
    const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    const key = [...crypto.getRandomValues(new Uint8Array(12))].map(x => x.toString(36)).join('');
    const o = m.room || {};
    this.room = this.setup({
      phase: +o.begin > Date.now() && !o.trial ? 'wait' : 'on', begin: o.trial ? 0 : +o.begin || 0, hands: o.hands !== false,
      mode: ['dars', 'khutba', 'quran'].includes(o.mode) ? o.mode : 'dars', talk: ['all', 'host', 'off'].includes(o.talk) ? o.talk : 'all',
    });
    this.sql.exec("INSERT INTO rec(id,title,at,state,key,by,series,who,room,open,trial) VALUES(?,?,?,'live',?,?,?,?,?,?,?)", id, line(m.title, 160), Date.now(), key, who.email,
      line(o.series, 120) || null, sp ? sp.name : line(o.who, 60) || null, J(this.room), o.open && !o.trial ? 1 : 0, o.trial ? 1 : null);
    this.rec = this.one('SELECT * FROM rec WHERE id=?', id);
    this.conf = null; this.seq = 0; this.tail = []; this.wait = []; this.rest = new Uint8Array(0); this.wasAway = false; this.seen = Date.now(); this.peak = 0; this.told = undefined;
    this.beat();
    this.arm();
    this.mirror(true);
  }

  /** The count reached its end and the sheikh pressed: now it is on the air. */
  start() {
    this.room.phase = 'on';
    this.room.begin = 0;
    this.rec.at = Date.now();
    this.sql.exec('UPDATE rec SET at=? WHERE id=?', this.rec.at, this.rec.id);
  }

  /** The app's own database is told, so every phone knows it, and the notification goes out. */
  mirror(loud) {
    const r = this.rec, m = this.room, z = r ? null : this.last();
    if (r?.trial) return;
    const live = r ? { on: true, sound: true, title: r.title, room: String(r.at), rec: r.id, url: '', n: this.count, talk: m.talk !== 'off', phase: m.phase, begin: m.begin, mode: m.mode, who: r.who || '' }
      : { on: false, sound: true, title: '', room: '', url: '', n: 0, talk: true, ...(z ? { last: z.id, lastTitle: z.title, lastEnd: z.end, lastCan: z.can } : {}) };
    this.ctx.waitUntil(tellApp(this.env, live, loud || !r).catch(e => console.log('mirror', String(e))));
  }

  /** One message of the sheikh's phone: its number (4 bytes), then the sound. A message sent twice is taken once. */
  host(b) {
    if (!this.rec || b.length < 5) return;
    const seq = new DataView(b.buffer, b.byteOffset).getUint32(0);
    if (seq <= this.seq) return;
    this.seq = seq;
    if (this.room.phase !== 'on' || this.room.floor) return this.ack();
    if (this.room.muted) { this.room.muted = false; this.save(); this.tell(); }
    this.sound(b.subarray(4));
  }
  ack() { try { this.voice?.send(J({ ack: this.seq })); } catch { /* gone */ } }

  sound(b) {
    this.heard = Date.now();
    const { list, conf, rest } = frames(this.rest.length ? join([this.rest, b]) : b);
    this.rest = rest;
    if (!list.length) return;
    if (!this.conf) {
      this.conf = conf;
      this.sql.exec('UPDATE rec SET sr=?, ch=?, aot=? WHERE id=?', conf.sr, conf.ch, conf.aot, this.rec.id);
      this.tell();
    } else if (conf.sr !== this.conf.sr || conf.ch !== this.conf.ch) return; // a phone that records another way cannot be joined to this sound
    this.give(join(list.map(f => adts(f, this.conf))));
    for (const f of list) this.wait.push(f.slice());
    if (this.wait.length >= FLUSH) this.keep();
  }

  keep() {
    if (!this.wait.length || !this.rec) return;
    const id = this.rec.id, sizes = new Uint16Array(this.wait.map(f => f.length)), data = join(this.wait);
    const p = this.one('SELECT MAX(n) AS n FROM part WHERE rec=?', id), n = p.n === null ? 0 : p.n + 1;
    const f0 = this.rec.frames || 0;
    this.sql.exec('INSERT INTO part VALUES(?,?,?,?,?,?)', id, n, f0, this.wait.length, sizes.buffer, data.buffer);
    this.rec.frames = f0 + this.wait.length;
    this.sql.exec('UPDATE rec SET frames=?, seq=? WHERE id=?', this.rec.frames, this.seq, id);
    this.wait = [];
    this.ack();
  }

  finish() {
    if (!this.rec) return null;
    this.keep();
    const r = this.rec, secs = r.frames * 1024 / (RATES[this.conf?.sr] || 44100);
    clearInterval(this.timer);
    this.rec = null;
    for (const e of this.ears) { try { e.c.close(); } catch { /* gone */ } }
    this.ears.clear();
    this.tail = [];
    const kept = secs >= 5, n = (q, ...a) => this.one(q, r.id, ...a).n;
    if (kept) {
      const sum = { came: n('SELECT COUNT(*) AS n FROM head WHERE rec=?'), most: Math.max(this.peak || 0, 0),
        said: n("SELECT COUNT(*) AS n FROM msg WHERE rec=? AND uid<>'sheikh'"), asked: n('SELECT COUNT(*) AS n FROM msg WHERE rec=? AND q>0') };
      sum.came = Math.max(sum.came, sum.most);
      this.sql.exec("UPDATE rec SET state='draft', fin=?, sum=? WHERE id=?", Math.min(Date.now(), (this.seen || Date.now()) + 5000), J(sum), r.id);
    }
    this.sql.exec('DELETE FROM head WHERE rec=?', r.id);
    if (!r.trial) this.mirror(true);
    for (const [ws, p] of this.peers) { try { ws.send(J({ t: 'end', id: kept && p.boss ? r.id : undefined, secs: Math.round(secs) })); ws.close(1000, 'end'); } catch { /* gone */ } }
    this.peers.clear();
    try { this.guest?.close(1000, 'end'); } catch { /* gone */ }
    this.guest = null;
    if (!kept) { this.drop(r.id); return null; }
    this.write(r.id);
    return { id: r.id, secs };
  }

  // ---- its words

  /** Cuts the recording into parts of about five minutes, to be written out one by one. */
  write(id) {
    const r = this.one('SELECT * FROM rec WHERE id=?', id);
    if (!r || !r.frames) return;
    this.sql.exec('DELETE FROM heard WHERE rec=?', id);
    const per = Math.round(300 * (RATES[r.sr] || 44100) / 1024);
    let n = 0;
    for (let f = 0; f < r.frames; f += per) {
      if (r.frames - f < per * .25 && n) { this.sql.exec('UPDATE heard SET f1=? WHERE rec=? AND n=?', r.frames, id, n - 1); break; }
      this.sql.exec('INSERT INTO heard(rec,n,f0,f1) VALUES(?,?,?,?)', id, n++, f, Math.min(r.frames, f + per));
    }
    this.sql.exec("UPDATE rec SET job='write' WHERE id=?", id);
    this.arm();
  }

  async writeSome() {
    const two = [...this.sql.exec('SELECT * FROM heard WHERE body IS NULL AND tries < 4 ORDER BY tries, rec, n LIMIT 2')];
    await Promise.all(two.map(async h => {
      const r = this.one('SELECT * FROM rec WHERE id=?', h.rec);
      if (!r) return this.sql.exec('DELETE FROM heard WHERE rec=?', h.rec);
      this.sql.exec('UPDATE heard SET tries=tries+1 WHERE rec=? AND n=?', h.rec, h.n);
      const rate = RATES[r.sr] || 44100, conf = { aot: r.aot, sr: r.sr, ch: r.ch };
      const c = this.pieces(r.id, h.f0, h.f1);
      const list = [];
      for (const p of c) {
        const data = new Uint8Array(this.one('SELECT data FROM part WHERE rec=? AND n=?', r.id, p.n).data);
        let o = p.from;
        for (const s of p.sizes) { list.push(adts(data.subarray(o, o + s), conf)); o += s; }
      }
      const got = await hear(this.env, join(list), (h.f1 - h.f0) * 1024 / rate);
      if (got) this.sql.exec('UPDATE heard SET body=? WHERE rec=? AND n=?', J(got), h.rec, h.n);
    }));
    // a recording whose parts are all done (or given up on) is put together
    for (const r of [...this.sql.exec("SELECT * FROM rec WHERE job='write'")]) {
      const parts = [...this.sql.exec('SELECT * FROM heard WHERE rec=? ORDER BY n', r.id)];
      if (parts.some(h => !h.body && h.tries < 4)) continue;
      const rate = RATES[r.sr] || 44100, l = [];
      for (const h of parts) if (h.body) for (const x of parse(h.body, [])) { const at = h.f0 * 1024 / rate; l.push([+(x[0] + at).toFixed(2), +(x[1] + at).toFixed(2), x[2], x[3]]); }
      const ch = l.length ? await chapters(this.env, l, r.title).catch(() => []) : [];
      // when nothing could be written, the words it had stay
      if (l.length) this.sql.exec("UPDATE rec SET doc=?, job='done' WHERE id=?", J({ l, ch }), r.id);
      else this.sql.exec("UPDATE rec SET job='failed' WHERE id=?", r.id);
      this.sql.exec('DELETE FROM heard WHERE rec=?', r.id);
    }
  }

  // ---- the message about it in the channel

  /** What the message becomes once the broadcast is over: when it was, and where its recording is. */
  after(r) {
    const at = (t, o) => new Intl.DateTimeFormat('ar-EG-u-nu-latn', { timeZone: 'Asia/Riyadh', ...o }).format(t).replace(/[\u200e\u200f]/g, '');
    const hour = t => at(t, { hour: 'numeric', minute: '2-digit' }), end = r.fin || r.at;
    const where = r.gone ? '' : r.state === 'pub' ? (r.tele >= 2 ? 'تجد التسجيل في القناة وفي تطبيق الشيخ.' : 'تجد التسجيل في تطبيق الشيخ.')
      : r.open ? 'تستطيع أن تستمع إليه الآن في تطبيق الشيخ.' : 'سيُنشر التسجيل في تطبيق الشيخ قريبًا إن شاء الله.';
    // the messages already in the channel keep the words they have
    const over = r.at < Date.UTC(2026, 11, 27, 20) ? `انتهى البث المباشر ${r.who ? `مع ${r.who}` : 'للشيخ سلمان العماد'}` : `لقد انتهى ${r.who || 'الشيخ سلمان العماد'} من البث المباشر`;
    return [over, r.title ? `«${r.title}»` : null, '',
      `بدأ الساعة ${hour(r.at)}، وانتهى الساعة ${hour(end)} بتوقيت مكة المكرمة.`, at(r.at, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }), '',
      where, 'وتجد البثوث القادمة كلها في التطبيق.'].filter(x => x !== null && (x || x === '')).join('\n').replace(/\n{3,}/g, '\n\n').trim();
  }
  tg(r) {
    const t = parse(r.tg, null), can = !r.gone && (r.state === 'pub' || !!r.open);
    return { sent: !!t, follow: t?.follow !== false, end: t?.end || '', auto: this.after(r), can };
  }
  /** The sheikh sent the message, changed what it becomes at the end, or wants it left as it is. */
  async message(req) {
    if (req.method !== 'POST') return out({ error: 'post' }, 405);
    if (!await staff(this.env, token(req))) return out({ error: 'no' }, 403);
    const m = await req.json(), r = this.one('SELECT * FROM rec WHERE id=?', String(m.id));
    if (!r) return out({ error: 'gone' }, 404);
    const t = { ...parse(r.tg, {}) };
    if (typeof m.follow === 'boolean') t.follow = m.follow;
    if (m.end !== undefined) t.end = String(m.end || '').trim().slice(0, 3000);
    this.sql.exec('UPDATE rec SET tg=? WHERE id=?', J(t), r.id);
    if (this.rec?.id === r.id) this.rec.tg = J(t);
    return out({ ok: true, tg: this.tg({ ...r, tg: J(t) }) });
  }

  /** Questions of the room that were not answered go to «اسأل الشيخ», each under the name of who asked it. */
  left(id) {
    return [...this.sql.exec(`SELECT * FROM msg WHERE rec=? AND q=1 AND done IS NULL AND uid IS NOT NULL AND uid<>'sheikh'
      AND id NOT IN (SELECT re FROM msg WHERE rec=? AND re IS NOT NULL AND uid='sheikh') ORDER BY id LIMIT 200`, id, id)];
  }
  async toAsk(r) {
    const l = this.left(r.id);
    if (l.length) await tellAsk(this.env, l.map(m => ({ uid: m.uid, name: m.name === 'متابع' ? '' : m.name, text: m.text, live: r.title || 'بث مباشر' })));
    for (const m of l) this.sql.exec('UPDATE msg SET q=2 WHERE id=?', m.id);
    return l.length;
  }

  // ---- what was recorded

  drop(id) {
    for (const q of ['DELETE FROM part WHERE rec=?', 'DELETE FROM msg WHERE rec=?', 'DELETE FROM blob WHERE rec=?', 'DELETE FROM heard WHERE rec=?', 'DELETE FROM rec WHERE id=?']) this.sql.exec(q, id);
    this.heads.clear();
  }

  /** What is kept, in frames: [[from, to, recording], …] in the order it is heard. */
  cut(r, whole) { return !whole && r.keep ? JSON.parse(r.keep).map(([a, b, s]) => [a, b, s || r.id]) : [[0, r.frames, r.id]]; }

  row(r, mine) {
    const rate = RATES[r.sr] || 44100, keep = r.keep ? JSON.parse(r.keep) : null;
    const n = keep ? keep.reduce((a, [x, y]) => a + y - x, 0) : r.frames;
    const x = { id: r.id, title: r.title, at: r.at, secs: Math.round(n * 1024 / rate), series: r.series || '', who: r.who || '', text: !!r.doc, open: r.state !== 'pub' && !!r.open };
    return mine ? { ...x, pub: r.state === 'pub', key: r.key, full: r.frames * 1024 / rate, keep: keep && keep.map(([a, b, s]) => [a * 1024 / rate, b * 1024 / rate, ...(s ? [s] : [])]),
      gone: r.gone || undefined, tele: r.tele || 0, job: r.job || '', marks: parse(r.marks, []),
      chat: !!r.chat, open: !!r.open, end: r.fin || undefined, trial: !!r.trial, sum: parse(r.sum, undefined), left: r.sum ? this.left(r.id).length : 0, tg: this.tg(r) } : x;
  }

  async list(req) {
    const mine = token(req) ? await staff(this.env, token(req)) : null;
    if (mine) for (const r of [...this.sql.exec('SELECT id FROM rec WHERE gone IS NOT NULL AND gone < ?', Date.now() - KEPT)]) this.drop(r.id);
    const rows = [...this.sql.exec(`SELECT * FROM rec WHERE state ${mine ? "IN ('pub','draft')" : "<>'live' AND (state='pub' OR open=1) AND gone IS NULL"} ORDER BY at DESC LIMIT 400`)];
    return out({ items: rows.filter(r => !r.gone).map(r => this.row(r, mine)), bin: mine ? rows.filter(r => r.gone).map(r => this.row(r, true)) : undefined, live: this.state(!!mine), used: mine ? this.sql.databaseSize : undefined });
  }

  async edit(req) {
    if (req.method !== 'POST') return out({ error: 'post' }, 405);
    if (!await staff(this.env, token(req))) return out({ error: 'no' }, 403);
    const m = await req.json(), r = this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", String(m.id));
    if (!r) return out({ error: 'gone' }, 404);
    const set = (c, v) => this.sql.exec(`UPDATE rec SET ${c}=? WHERE id=?`, v, r.id);
    if (m.del) set('gone', Date.now());
    if (m.back) set('gone', null);
    if ((m.del || m.back) && !this.rec) this.mirror(true);
    if (m.forever) { this.drop(r.id); return out({ ok: true }); }
    const rate = RATES[r.sr] || 44100;
    if (m.title !== undefined) set('title', line(m.title, 160));
    if (m.series !== undefined) set('series', line(m.series, 120) || null);
    if (m.who !== undefined) set('who', line(m.who, 60) || null);
    if (m.keep !== undefined) { // the parts to keep, in seconds and in the order they are heard; null brings the whole recording back
      let keep = null;
      if (Array.isArray(m.keep)) {
        keep = [];
        for (const [a, b, s] of m.keep) {
          const src = s && s !== r.id ? this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", String(s)) : r;
          if (!src || src.sr !== r.sr || src.ch !== r.ch) return out({ error: 'other' }, 400);
          const x = Math.max(0, Math.round(a * rate / 1024)), y = Math.min(src.frames, Math.round(b * rate / 1024));
          if (y > x) keep.push(src === r ? [x, y] : [x, y, src.id]);
        }
        if (!keep.length) return out({ error: 'empty' }, 400);
      }
      set('keep', keep && J(keep));
      this.heads.clear();
    }
    if (m.write) this.write(r.id);
    if (m.doc && this.env.TEST_TOKEN) set('doc', J(m.doc)); // only where it is being tried
    if (Array.isArray(m.lines)) { // corrected by hand: the words of a changed line are spread again over its time
      const doc = parse(r.doc, { l: [], ch: [] });
      for (const [i, text] of m.lines) if (doc.l[i]) { const x = doc.l[i]; doc.l[i] = [x[0], x[1], line(text, 2000), null]; }
      doc.l = doc.l.filter(x => x[2]);
      doc.fixed = true;
      set('doc', J(doc));
    }
    if (m.open !== undefined) { set('open', m.open ? 1 : 0); if (!this.rec) this.mirror(true); }
    if (m.ask) {
      try { return out({ ok: true, moved: await this.toAsk(r) }); } catch (e) { console.log('ask', String(e)); return out({ error: 'ask' }, 502); }
    }
    if (m.chat !== undefined) set('chat', m.chat ? 1 : 0);
    if (m.tele !== undefined) set('tele', m.tele ? 1 : 0);
    if (m.pub !== undefined) { // hidden again means hidden: it is not left open by the way
      this.sql.exec('UPDATE rec SET state=?, open=?, trial=NULL WHERE id=?', m.pub ? 'pub' : 'draft', m.pub ? r.open : 0, r.id);
      if (!this.rec) this.mirror(true);
    }
    return out({ ok: true, item: this.row(this.one('SELECT * FROM rec WHERE id=?', r.id), true) });
  }

  /** The words, or the comments, of a recording, moved to where they stand after the cutting. */
  beside(u, id, what) {
    const r = this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", id), mine = r && u.searchParams.get('k') === r.key;
    if (!r || (!mine && ((r.state !== 'pub' && !r.open) || r.gone))) return out({ error: 'gone' }, 404);
    const rate = RATES[r.sr] || 44100, whole = mine && u.searchParams.has('full');
    const cut = this.cut(r, whole).map(([a, b, s]) => [a * 1024 / rate, b * 1024 / rate, s]);
    let at = 0;
    if (what === 'text') {
      const l = [], ch = [], docs = {};
      let fixed = false;
      for (const [a, b, s] of cut) {
        const d = docs[s] ||= parse(s === r.id ? r.doc : this.one('SELECT doc FROM rec WHERE id=?', s)?.doc, { l: [], ch: [] });
        fixed ||= !!d.fixed;
        d.l.forEach((x, i) => {
          if (x[1] <= a || x[0] >= b) return;
          const w = x[2].split(' '), t = x[3] || w.map((_, k) => +(x[0] + (x[1] - x[0]) * k / w.length).toFixed(2));
          const in_ = w.map((_, k) => t[k] >= a - .05 && t[k] < b - .02);
          if (!in_.some(Boolean)) return;
          const text = w.filter((_, k) => in_[k]).join(' '), tt = t.filter((_, k) => in_[k]).map(y => +Math.max(at, y - a + at).toFixed(2));
          l.push([tt[0], +(Math.min(b, x[1]) - a + at).toFixed(2), text, tt, whole ? i : undefined]);
        });
        for (const [t, name] of d.ch || []) if (t >= a - 2 && t < b) ch.push([+Math.max(at, t - a + at).toFixed(2), name]);
        at += b - a;
      }
      return out({ l, ch, fixed, job: r.job || '' });
    }
    const list = [];
    if (!mine && !r.chat) return out({ list });
    const rows = [...this.sql.exec(`SELECT * FROM msg WHERE rec=? ${mine ? '' : "AND vis='all'"} ORDER BY id LIMIT 3000`, id)];
    for (const [a, b, s] of cut) {
      if (s === r.id) for (const m of rows) {
        const inside = t => t !== null && t >= a - (a ? 0 : 1) && t < b + (b * rate / 1024 >= r.frames - 1 ? 1 : 0);
        if (inside(m.off)) list.push({ ...this.shape(m, mine ? { boss: true } : null), off: Math.max(at, m.off - a + at), done: inside(m.done) ? m.done - a + at : null });
      }
      at += b - a;
    }
    return out({ list });
  }

  /** The pieces of the kept parts that hold the frames x…y. */
  pieces(id, x0, y0) {
    const l = [];
    for (const p of this.sql.exec('SELECT n, f0, cnt, sizes FROM part WHERE rec=? AND f0 < ? AND f0 + cnt > ? ORDER BY n', id, y0, x0)) {
      const sizes = new Uint16Array(p.sizes), x = Math.max(x0, p.f0) - p.f0, y = Math.min(y0, p.f0 + p.cnt) - p.f0;
      if (y <= x) continue;
      let from = 0, bytes = 0;
      for (let i = 0; i < x; i++) from += sizes[i];
      for (let i = x; i < y; i++) bytes += sizes[i];
      l.push({ rec: id, n: p.n, from, bytes, sizes: sizes.slice(x, y) });
    }
    return l;
  }

  /** The recording as one .m4a file: its head is made from the sizes of the frames, the sound is read piece by piece. */
  plan(r, whole) {
    const id = whole ? r.id + '*' : r.id;
    const had = this.heads.get(id);
    if (had) return had;
    const chunks = this.cut(r, whole).flatMap(([a, b, s]) => this.pieces(s, a, b));
    const h = m4aHead(chunks, { aot: r.aot, sr: r.sr, ch: r.ch });
    let at = h.head.length;
    for (const c of chunks) { c.at = at; at += c.bytes; delete c.sizes; }
    const plan = { head: h.head, chunks, size: at };
    if (this.heads.size > 6) this.heads.clear();
    this.heads.set(id, plan);
    return plan;
  }

  file(req, u, id) {
    const r = this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", id), mine = r && u.searchParams.get('k') === r.key;
    if (!r || (!mine && ((r.state !== 'pub' && !r.open) || r.gone)) || !r.frames) return out({ error: 'gone' }, 404);
    const plan = this.plan(r, mine && u.searchParams.has('full')), size = plan.size;
    const h = { ...CORS, 'content-type': 'audio/mp4', 'accept-ranges': 'bytes', 'cache-control': 'no-cache' };
    const m = (req.headers.get('range') || '').match(/^bytes=(\d*)-(\d*)$/);
    let a = 0, b = size - 1, status = 200;
    if (m && (m[1] || m[2])) {
      if (m[1]) { a = +m[1]; if (m[2]) b = Math.min(b, +m[2]); } else a = Math.max(0, size - +m[2]);
      if (a > b) return new Response(null, { status: 416, headers: { ...h, 'content-range': `bytes */${size}` } });
      status = 206;
      h['content-range'] = `bytes ${a}-${b}/${size}`;
    }
    h['content-length'] = String(b - a + 1);
    if (req.method === 'HEAD') return new Response(null, { status, headers: h });
    const sql = this.sql;
    let pos = a, i = 0;
    const body = new ReadableStream({
      pull(c) {
        if (pos > b) return c.close();
        if (pos < plan.head.length) {
          const e = Math.min(plan.head.length, b + 1);
          c.enqueue(plan.head.slice(pos, e));
          pos = e;
          return;
        }
        while (i < plan.chunks.length && plan.chunks[i].at + plan.chunks[i].bytes <= pos) i++;
        const k = plan.chunks[i];
        const row = k && [...sql.exec('SELECT data FROM part WHERE rec=? AND n=?', k.rec, k.n)][0];
        if (!row) return c.close();
        const s = k.from + pos - k.at, e = k.from + Math.min(k.bytes, b + 1 - k.at);
        c.enqueue(new Uint8Array(row.data).slice(s, e));
        pos += e - s;
      },
    });
    const { readable, writable } = new FixedLengthStream(b - a + 1);
    body.pipeTo(writable).catch(() => {});
    return new Response(readable, { status, headers: h });
  }

  // ---- a page shown to the listeners, or an answer spoken to one of them

  async put(req, u) {
    const who = await person(this.env, token(req));
    if (!who || !(who.staff || (this.rec && who.email === this.rec.by))) return out({ error: 'no' }, 403);
    if (!this.rec) return out({ error: 'off' }, 409);
    const data = await req.arrayBuffer(), photo = u.searchParams.get('what') === 'photo';
    if (!data.byteLength || data.byteLength > 1900000) return out({ error: 'size' }, 413);
    const id = [...crypto.getRandomValues(new Uint8Array(14))].map(x => (x % 36).toString(36)).join('');
    this.sql.exec('INSERT INTO blob VALUES(?,?,?,?,?)', id, this.rec.id, photo ? 'image/jpeg' : 'audio/aac', Date.now(), data);
    if (photo) { this.room.photo = id; this.save(); this.tell(); }
    return out({ ok: true, id });
  }

  got(id) {
    const b = this.one('SELECT * FROM blob WHERE id=?', id);
    return b ? new Response(b.data, { headers: { ...CORS, 'content-type': b.type, 'cache-control': 'public, max-age=86400' } }) : out({ error: 'gone' }, 404);
  }

  // ---- whom the sheikh allowed to broadcast

  async speakers(req) {
    const who = await person(this.env, token(req));
    if (!who) return out({ error: 'no' }, 403);
    if (!who.staff) { const s = this.one('SELECT name FROM speaker WHERE email=?', who.email || '-'); return out({ me: s ? s.name : null }); }
    if (req.method === 'POST') {
      const m = await req.json(), email = line(m.email, 120).toLowerCase();
      if (!/^[^@\s]+@[^@\s]+$/.test(email)) return out({ error: 'email' }, 400);
      if (m.del) this.sql.exec('DELETE FROM speaker WHERE email=?', email);
      else this.sql.exec('INSERT OR REPLACE INTO speaker VALUES(?,?,?)', email, line(m.name, 60) || email, Date.now());
    }
    return out({ list: [...this.sql.exec('SELECT * FROM speaker ORDER BY at')] });
  }

  // ---- the server that carries what was published to Telegram (it comes through /tr/live, with its key)

  async outbox(req, u) {
    if (req.headers.get('x-inside') !== 'yes') return out({ error: 'no' }, 403);
    if (req.method === 'POST') { const m = await req.json(); this.sql.exec('UPDATE rec SET tele=? WHERE id=?', +m.tele, String(m.id)); return out({ ok: true }); }
    // tele: 1 asked for · 2 in the sheikh's channel · 3 in the recordings channel too
    // of the broadcasts that have a message in the channel: what it is to say now (nothing while on the air)
    const of = (u.searchParams.get('of') || '').split(',').filter(Boolean).slice(0, 60).map(id => {
      const r = this.one('SELECT * FROM rec WHERE id=?', id);
      if (!r) return { id, none: true };
      if (r.state === 'live') return { id, live: true };
      const t = this.tg(r);
      return { id, text: t.follow ? t.end || t.auto : null, can: t.can };
    });
    return out({ ok: true, of, list: [...this.sql.exec("SELECT * FROM rec WHERE state='pub' AND gone IS NULL AND tele IN (1,2) ORDER BY at")].map(r => ({ ...this.row(r, false), tele: r.tele })) });
  }
}

/** The pages of the broadcast, from the worker's own door. */
export function live(req, env, inside) {
  if (!env.LIVE) return out({ on: false, error: 'off' });
  const h = new Headers(req.headers);
  h.delete('x-inside');
  if (inside) h.set('x-inside', 'yes');
  return env.LIVE.get(env.LIVE.idFromName('main')).fetch(new Request(req, { headers: h }));
}
