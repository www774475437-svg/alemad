// The live broadcast of the app: the sheikh's phone sends its sound here (AAC, small pieces over one
// socket), everyone listening gets it at once from one long answer each, and the whole of it is kept so
// that it can be cut, named and published afterwards. One room, one object.
import { DurableObject } from 'cloudflare:workers';

const PROJECT = 'alemad-3970a';
const RATES = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
const FLUSH = 344; // frames of one kept piece, about eight seconds
const GONE = 90; // seconds without the sheikh's phone before the broadcast is closed
const CORS = {
  'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET,POST,OPTIONS',
  'access-control-expose-headers': 'content-length,content-range,accept-ranges',
};
const out = (x, status = 200) => new Response(JSON.stringify(x), { status, headers: { ...CORS, 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });

// ------------------------------------------------------------------ who is speaking

const b64 = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
let certs = null, certsAt = 0;

/** The one signed in, from his Firebase token: his e-mail if he is of the staff, else null. */
export async function staff(env, token) {
  try {
    if (env.TEST_TOKEN && token === env.TEST_TOKEN) return 'test';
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
    const email = String(body.email || '').toLowerCase();
    if (!email || body.email_verified === false) return null;
    // the staff list of the app itself, read with the speaker's own token
    const r = await fetch(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents/admins/${encodeURIComponent(email)}`,
      { headers: { authorization: `Bearer ${token}` } });
    if (r.ok) return email;
    return email === (env.DEV_EMAIL || '').toLowerCase() ? email : null;
  } catch (e) { console.log('staff', String(e)); return null; }
}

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

export class LiveRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS rec(id TEXT PRIMARY KEY, title TEXT, at INTEGER, sr INTEGER, ch INTEGER, aot INTEGER,
      frames INTEGER DEFAULT 0, state TEXT, keep TEXT, key TEXT, seq INTEGER DEFAULT 0, by TEXT)`);
    this.sql.exec('CREATE TABLE IF NOT EXISTS part(rec TEXT, n INTEGER, f0 INTEGER, cnt INTEGER, sizes BLOB, data BLOB, PRIMARY KEY(rec, n))');
    this.ears = new Set();
    this.tail = []; // the last seconds, for whoever comes in
    this.wait = []; // frames not kept yet
    this.rest = new Uint8Array(0);
    this.voice = null;
    this.heard = 0;
    this.heads = new Map();
    const r = this.one("SELECT * FROM rec WHERE state='live'");
    this.rec = r || null;
    if (r) { this.conf = { aot: r.aot, sr: r.sr, ch: r.ch }; this.seq = r.seq; this.heard = Date.now(); this.beat(); ctx.storage.setAlarm(Date.now() + GONE * 1000); }
  }

  one(q, ...a) { return [...this.sql.exec(q, ...a)][0]; }

  async fetch(req) {
    const u = new URL(req.url), p = u.pathname;
    if (p === '/live/state') return out(this.state());
    if (p === '/live/listen') return this.listen(req);
    if (p === '/live/talk') return this.talk(req);
    if (p === '/live/list') return this.list(req);
    if (p === '/live/rec') return this.edit(req);
    const m = p.match(/^\/live\/rec\/([a-z0-9]+)\.m4a$/);
    if (m) return this.file(req, u, m[1]);
    return out({ error: 'no such page' }, 404);
  }

  state() {
    return this.rec ? { on: true, id: this.rec.id, title: this.rec.title, since: this.rec.at, n: this.ears.size, quiet: Date.now() - this.heard > 4000 }
      : { on: false };
  }

  // ---- listening

  listen(req) {
    if (!this.rec) return out({ on: false }, 404);
    const room = this;
    let ear;
    const body = new ReadableStream({
      start(c) {
        ear = { c };
        if (room.tail.length) c.enqueue(join(room.tail));
        room.ears.add(ear);
        room.tell();
      },
      cancel() { room.ears.delete(ear); room.tell(); },
    }, { highWaterMark: 1 << 20, size: x => x.length });
    req.signal?.addEventListener('abort', () => { if (this.ears.delete(ear)) this.tell(); });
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

  /** While the sheikh is quiet or his line is down, silence goes out, so that no player gives up. */
  beat() {
    clearInterval(this.timer);
    this.timer = setInterval(() => {
      if (!this.rec) return clearInterval(this.timer);
      if (this.conf && Date.now() - this.heard > 2500) {
        const f = adts(new Uint8Array(HUSH[this.conf.ch] || HUSH[1]), this.conf);
        this.give(join(Array(Math.round((RATES[this.conf.sr] || 44100) / 1024)).fill(f)));
      }
      if (this.voice && this.told !== this.ears.size) this.tell();
    }, 1000);
  }

  tell() {
    this.told = this.ears.size;
    try { this.voice?.send(JSON.stringify({ n: this.ears.size })); } catch { /* gone */ }
  }

  // ---- speaking

  talk(req) {
    if (req.headers.get('upgrade') !== 'websocket') return out({ error: 'socket' }, 426);
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    ws.binaryType = 'arraybuffer';
    let ok = false;
    ws.addEventListener('message', async e => {
      try {
        if (typeof e.data !== 'string') { if (ok && ws === this.voice) this.sound(new Uint8Array(e.data)); return; }
        const m = JSON.parse(e.data);
        if (m.token !== undefined) {
          const who = await staff(this.env, m.token);
          if (!who) { ws.send('{"error":"no"}'); return ws.close(4003, 'no'); }
          if (this.rec && m.id !== this.rec.id && Date.now() - this.heard < 20000 && this.voice) { ws.send('{"error":"busy"}'); return ws.close(4009, 'busy'); }
          if (this.rec && m.id !== this.rec.id) this.finish();
          const old = this.voice;
          this.voice = ws;
          ok = true;
          try { old?.close(4000, 'moved'); } catch { /* gone */ }
          if (!this.rec) this.begin(String(m.title || '').slice(0, 160), who);
          this.heard = Date.now();
          await this.ctx.storage.setAlarm(Date.now() + GONE * 1000);
          ws.send(JSON.stringify({ ok: true, id: this.rec.id, seq: this.seq, since: this.rec.at, n: this.ears.size }));
        } else if (!ok) ws.close(4003, 'no');
        else if (m.title !== undefined && this.rec) {
          this.rec.title = String(m.title).slice(0, 160);
          this.sql.exec('UPDATE rec SET title=? WHERE id=?', this.rec.title, this.rec.id);
        } else if (m.end) {
          const r = this.finish();
          ws.send(JSON.stringify({ ended: r }));
          ws.close(1000, 'end');
        }
      } catch (err) { console.log('talk', String(err)); }
    });
    const gone = () => { if (this.voice === ws) this.voice = null; };
    ws.addEventListener('close', gone);
    ws.addEventListener('error', gone);
    return new Response(null, { status: 101, webSocket: client });
  }

  begin(title, by) {
    const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    const key = [...crypto.getRandomValues(new Uint8Array(12))].map(x => x.toString(36)).join('');
    this.sql.exec("INSERT INTO rec(id,title,at,state,key,by) VALUES(?,?,?,'live',?,?)", id, title, Date.now(), key, by);
    this.rec = this.one('SELECT * FROM rec WHERE id=?', id);
    this.conf = null; this.seq = 0; this.tail = []; this.wait = []; this.rest = new Uint8Array(0);
    this.beat();
  }

  /** One message: its number (4 bytes), then the sound. A message sent twice is taken once. */
  sound(b) {
    if (!this.rec || b.length < 5) return;
    const seq = new DataView(b.buffer, b.byteOffset).getUint32(0);
    if (seq <= this.seq) return;
    this.seq = seq;
    this.heard = Date.now();
    const { list, conf, rest } = frames(this.rest.length ? join([this.rest, b.subarray(4)]) : b.subarray(4));
    this.rest = rest;
    if (!list.length) return;
    if (!this.conf) {
      this.conf = conf;
      this.sql.exec('UPDATE rec SET sr=?, ch=?, aot=? WHERE id=?', conf.sr, conf.ch, conf.aot, this.rec.id);
    }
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
    try { this.voice?.send(JSON.stringify({ ack: this.seq })); } catch { /* gone */ }
    this.ctx.storage.setAlarm(Date.now() + GONE * 1000);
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
    if (secs < 5) { this.drop(r.id); return null; }
    this.sql.exec("UPDATE rec SET state='draft' WHERE id=?", r.id);
    return { id: r.id, secs };
  }

  async alarm() {
    if (!this.rec) return;
    if (Date.now() - this.heard > (GONE - 5) * 1000) { this.finish(); return; }
    await this.ctx.storage.setAlarm(Date.now() + GONE * 1000);
  }

  // ---- what was recorded

  drop(id) { this.sql.exec('DELETE FROM part WHERE rec=?', id); this.sql.exec('DELETE FROM rec WHERE id=?', id); this.heads.delete(id); }

  row(r, mine) {
    const rate = RATES[r.sr] || 44100, keep = r.keep ? JSON.parse(r.keep) : null;
    const n = keep ? keep.reduce((a, [x, y]) => a + y - x, 0) : r.frames;
    const x = { id: r.id, title: r.title, at: r.at, secs: Math.round(n * 1024 / rate) };
    return mine ? { ...x, pub: r.state === 'pub', key: r.key, full: r.frames * 1024 / rate, keep: keep && keep.map(k => k.map(f => f * 1024 / rate)) } : x;
  }

  async list(req) {
    const tok = (req.headers.get('authorization') || '').replace(/^Bearer /, '');
    const mine = tok ? await staff(this.env, tok) : null;
    const rows = [...this.sql.exec(`SELECT * FROM rec WHERE state ${mine ? "IN ('pub','draft')" : "='pub'"} ORDER BY at DESC LIMIT 200`)];
    return out({ items: rows.map(r => this.row(r, mine)), live: this.state(), used: mine ? this.sql.databaseSize : undefined });
  }

  async edit(req) {
    if (req.method !== 'POST') return out({ error: 'post' }, 405);
    if (!await staff(this.env, (req.headers.get('authorization') || '').replace(/^Bearer /, ''))) return out({ error: 'no' }, 403);
    const m = await req.json(), r = this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", String(m.id));
    if (!r) return out({ error: 'gone' }, 404);
    if (m.del) { this.drop(r.id); return out({ ok: true }); }
    const rate = RATES[r.sr] || 44100;
    if (m.title !== undefined) this.sql.exec('UPDATE rec SET title=? WHERE id=?', String(m.title).slice(0, 160), r.id);
    if (m.pub !== undefined) this.sql.exec('UPDATE rec SET state=? WHERE id=?', m.pub ? 'pub' : 'draft', r.id);
    if (m.keep !== undefined) { // the parts to keep, in seconds; null brings the whole recording back
      let keep = null;
      if (Array.isArray(m.keep)) {
        keep = m.keep.map(k => [Math.max(0, Math.round(k[0] * rate / 1024)), Math.min(r.frames, Math.round(k[1] * rate / 1024))]).filter(k => k[1] > k[0]).sort((a, b) => a[0] - b[0]);
        for (let i = 1; i < keep.length; i++) if (keep[i][0] < keep[i - 1][1]) keep[i][0] = keep[i - 1][1];
        keep = keep.filter(k => k[1] > k[0]);
        if (!keep.length) return out({ error: 'empty' }, 400);
      }
      this.sql.exec('UPDATE rec SET keep=? WHERE id=?', keep && JSON.stringify(keep), r.id);
      this.heads.delete(r.id);
    }
    return out({ ok: true, item: this.row(this.one('SELECT * FROM rec WHERE id=?', r.id), true) });
  }

  /** The recording as one .m4a file: its head is made from the sizes of the frames, the sound is read piece by piece. */
  plan(r, whole) {
    const id = whole ? r.id + '*' : r.id;
    const had = this.heads.get(id);
    if (had) return had;
    const keep = !whole && r.keep ? JSON.parse(r.keep) : [[0, r.frames]];
    const chunks = [];
    for (const p of this.sql.exec('SELECT n, f0, cnt, sizes FROM part WHERE rec=? ORDER BY n', r.id)) {
      const sizes = new Uint16Array(p.sizes);
      for (const [a, b] of keep) {
        const x = Math.max(a, p.f0) - p.f0, y = Math.min(b, p.f0 + p.cnt) - p.f0;
        if (y <= x) continue;
        let from = 0, bytes = 0;
        for (let i = 0; i < x; i++) from += sizes[i];
        for (let i = x; i < y; i++) bytes += sizes[i];
        chunks.push({ n: p.n, from, bytes, sizes: sizes.slice(x, y) });
      }
    }
    const h = m4aHead(chunks, { aot: r.aot, sr: r.sr, ch: r.ch });
    let at = h.head.length;
    for (const c of chunks) { c.at = at; at += c.bytes; delete c.sizes; }
    const plan = { head: h.head, chunks, size: at };
    if (this.heads.size > 6) this.heads.clear();
    this.heads.set(id, plan);
    return plan;
  }

  file(req, u, id) {
    const r = this.one("SELECT * FROM rec WHERE id=? AND state<>'live'", id);
    if (!r || (r.state !== 'pub' && u.searchParams.get('k') !== r.key) || !r.frames) return out({ error: 'gone' }, 404);
    const whole = u.searchParams.has('full') && u.searchParams.get('k') === r.key;
    const plan = this.plan(r, whole), size = plan.size;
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
        const row = k && [...sql.exec('SELECT data FROM part WHERE rec=? AND n=?', id, k.n)][0];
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
}

/** The pages of the broadcast, from the worker's own door. */
export function live(req, env) {
  if (!env.LIVE) return out({ on: false, error: 'off' });
  return env.LIVE.get(env.LIVE.idFromName('main')).fetch(req);
}
