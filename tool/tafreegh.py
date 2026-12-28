#!/usr/bin/env python3
"""Writes out the sheikh's new recordings and sends them to the recordings channel.

  python3 tafreegh.py <site dir>

Runs on the Hetzner server at the end of its hourly look at the sheikh's site
(tool/fetch_site.py starts it). The server downloads the sound and cuts it into
parts; the worker `alemad-bot` (bot/tafreegh.js) hands each part to Gemini and
passes the messages on to Telegram, so neither key is needed here. The texts go
to the `tr` branch (the app reads them there), what was sent to the `tg` branch.
Nothing is written or sent twice. Settings: tool/tafreegh.json.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bot_index  # noqa: E402
import send_telegram as st  # noqa: E402
from audio_lists import all_items  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, 'tafreegh.json'), encoding='utf-8') as f:
    CFG = json.load(f)
REPO = 'www774475437-svg/alemad'
WORKER = os.environ.get('TR_WORKER') or 'https://alemad-bot.www774475437.workers.dev'
KEY = hashlib.sha256((''.join(os.environ.get('ALEMAD_BOT_TOKEN', '').split()) + ':tafreegh').encode()).hexdigest()[:48]
PART = 480  # seconds of sound in one part
UA = 'alemad-server/1.0'
END = time.time() + CFG.get('minutes', 25) * 60


def say(*a):
    print('tafreegh:', *a, flush=True)


def ask(path, body=None, kind='application/json', timeout=900):
    """Calls the worker. `body`: None (GET), bytes, a dict, or the path of a file."""
    head = {'x-key': KEY, 'user-agent': UA}
    data = fh = None
    if isinstance(body, dict):
        data = json.dumps(body, ensure_ascii=False).encode()
    elif isinstance(body, bytes):
        data = body
    elif body:
        data = fh = open(body, 'rb')
        head['content-length'] = str(os.path.getsize(body))
    if data is not None:
        head['content-type'] = kind
    try:
        with urllib.request.urlopen(urllib.request.Request(WORKER + '/tr/' + path, data=data, headers=head), timeout=timeout) as r:
            return json.loads(r.read().decode('utf-8').strip() or '{}')
    except urllib.error.HTTPError as e:
        return {'ok': False, 'why': 'status %d %s' % (e.code, e.read()[:120])}
    except Exception as e:  # noqa: BLE001
        return {'ok': False, 'why': str(e)}
    finally:
        if fh:
            fh.close()


# ---------------------------------------------------------------- the branches

class Branch:
    """A branch read and added to without unpacking its thousands of files."""

    def __init__(self, name, root):
        self.name, self.dir = name, os.path.join(root, name)
        token = os.environ.get('GH_TOKEN', '')
        url = 'https://%sgithub.com/%s' % ('x-access-token:%s@' % token if token else '', REPO)
        subprocess.run(['git', 'clone', '-q', '--depth', '1', '--filter=blob:none', '--no-checkout', '--branch', name, url, self.dir],
                       check=True, capture_output=True)
        self.files = set(self.git('ls-tree', '-r', '--name-only', 'HEAD').splitlines())

    def git(self, *a, **k):
        r = subprocess.run(('git', '-C', self.dir, '-c', 'core.quotePath=false') + a, capture_output=True, text=True, encoding='utf-8', **k)
        if r.returncode:
            raise RuntimeError('git %s: %s' % (a[0], re.sub(r'//[^@/]*@', '//', r.stderr)[:200]))
        return r.stdout.strip()

    def read(self, path):
        return json.loads(self.git('show', 'HEAD:' + path))

    def write(self, path, value, message):
        text = json.dumps(value, ensure_ascii=False, separators=(',', ':')) if self.name == 'tr' else \
            json.dumps(value, ensure_ascii=False, indent=0, sort_keys=True)
        blob = self.git('hash-object', '-w', '--stdin', input=text)
        for i in range(5):
            self.git('read-tree', 'HEAD')
            self.git('update-index', '--add', '--cacheinfo', '100644,%s,%s' % (blob, path))
            tree = self.git('write-tree', '--missing-ok')
            c = self.git('-c', 'user.name=recordings-bot', '-c', 'user.email=recordings-bot@users.noreply.github.com',
                         'commit-tree', tree, '-p', 'HEAD', '-m', message)
            try:
                self.git('push', '-q', 'origin', '%s:refs/heads/%s' % (c, self.name))
                self.git('update-ref', 'HEAD', c)
                self.files.add(path)
                return
            except RuntimeError as e:
                if i == 4:
                    raise
                say('again', e)
                time.sleep(4)
                self.git('fetch', '-q', '--depth', '1', '--filter=blob:none', 'origin', self.name)
                self.git('update-ref', 'HEAD', self.git('rev-parse', 'FETCH_HEAD'))


# ------------------------------------------------------------------- the sound

_RATE = {3: (44100, 48000, 32000), 2: (22050, 24000, 16000), 0: (11025, 12000, 8000)}
_BITS1 = (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320)
_BITS2 = (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160)


def frame(b, i):
    """(length, seconds) of the MP3 frame at i, or None."""
    if i + 4 > len(b) or b[i] != 0xFF or b[i + 1] & 0xE0 != 0xE0:
        return None
    ver, layer, br, sr = b[i + 1] >> 3 & 3, b[i + 1] >> 1 & 3, b[i + 2] >> 4, b[i + 2] >> 2 & 3
    if ver == 1 or layer != 1 or br in (0, 15) or sr == 3:
        return None
    rate = _RATE[ver][sr]
    n = 1152 if ver == 3 else 576
    kb = (_BITS1 if ver == 3 else _BITS2)[br]
    return n // 8 * kb * 1000 // rate + (b[i + 2] >> 1 & 1), n / rate


def parts(b):
    """Cuts an MP3 between its frames: [(start second, bytes)], and its length."""
    i = 0
    if b[:3] == b'ID3':
        i = 10 + (b[6] << 21 | b[7] << 14 | b[8] << 7 | b[9])
    out, at, start, begin = [], 0.0, 0.0, None
    while i < len(b):
        f = frame(b, i)
        if not f or (begin is None and not frame(b, i + f[0])):
            i += 1
            continue
        if begin is None:
            begin = i
        elif at - start >= PART:
            out.append((start, b[begin:i]))
            begin, start = i, at
        i += f[0]
        at += f[1]
    if begin is not None:
        if out and at - start < 40:  # a short tail stays with the part before it
            out[-1] = (out[-1][0], out[-1][1] + b[begin:])
        else:
            out.append((start, b[begin:]))
    return out, at


# -------------------------------------------------------------------- the text

def clock(t):
    p = [int(x) for x in re.findall(r'\d+', str(t))][:3]
    return sum(x * 60 ** k for k, x in enumerate(reversed(p)))


def tidy(text, length):
    """Gemini's answer as [[second, words], ...] with sane times, or why not."""
    try:
        rows = [(clock(r['t']), re.sub(r'\s+', ' ', r['x']).strip()) for r in json.loads(text)]
    except (ValueError, KeyError, TypeError) as e:
        return None, 'not readable (%s)' % e
    rows = [r for r in rows if r[1]]
    said = [r[1] for r in rows]
    if len(said) > 12 and len(set(said)) < len(said) * .6:
        return None, 'the same words over and over'
    if length > 60 and sum(map(len, said)) < length * 3:
        return None, 'too little text'
    if sum(map(len, said)) > length * 32 + 200:
        return None, 'too much text'
    last = 0
    good = bool(rows) and rows[-1][0] <= length + 5 and rows[-1][0] > length * .5
    for sec, _ in rows:
        good = good and sec >= last
        last = max(last, sec)
    if not good:  # the times are off: spread the words evenly
        whole, gone, new = sum(len(s) + 1 for s in said) or 1, 0, []
        for s in said:
            new.append((int(length * gone / whole), s))
            gone += len(s) + 1
        rows = new
    return [[int(a), b] for a, b in rows], ''


def write_out(it, tmp):
    """The whole recording as the `tr` branch keeps it, or the reason it failed."""
    req = urllib.request.Request(it['url'], headers={'User-Agent': 'Mozilla/5.0 (alemad-app)'})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            sound = r.read()
    except Exception as e:  # noqa: BLE001
        return None, 'download %s' % e
    cut, sec = parts(sound)
    if not cut or sec < 5:
        return None, 'not an mp3'
    lines, models = [], []
    for k, (start, piece) in enumerate(cut):
        length = (cut[k + 1][0] if k + 1 < len(cut) else sec) - start
        got, skip, why = None, [], ''
        for _ in range(3):
            r = ask('write?type=audio/mpeg&skip=' + ','.join(skip), piece, 'audio/mpeg')
            if not r.get('ok'):
                why = str(r.get('why'))
                time.sleep(10)
                continue
            got, why = tidy(r['text'], length)
            if got is not None:
                models.append(r['model'])
                break
            say('   ', r['model'], why)
            skip.append(r['model'])
        if got is None:
            return None, 'part %d: %s' % (k + 1, why)
        lines += [[int(start) + a, b] for a, b in got]
    return {'t': it['title'], 'sec': int(sec), 'm': models[0], 'part': False, 's': lines}, ''


# ----------------------------------------------------------------- the channel

def form(fields, name, filename, path, tmp):
    """A multipart body in a file, and its content type."""
    mark = 'x' + hashlib.md5(str(time.time()).encode()).hexdigest()
    out = os.path.join(tmp, 'form')
    with open(out, 'wb') as f:
        for k, v in fields.items():
            f.write(('--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n%s\r\n' % (mark, k, v)).encode())
        f.write(('--%s\r\nContent-Disposition: form-data; name="%s"; filename="%s"\r\nContent-Type: application/octet-stream\r\n\r\n'
                 % (mark, name, filename.replace('"', "'"))).encode())
        with open(path, 'rb') as g:
            f.write(g.read())
        f.write(('\r\n--%s--\r\n' % mark).encode())
    return out, 'multipart/form-data; boundary=' + mark


def post(method, body, kind='application/json'):
    for _ in range(3):
        r = ask('tg?m=' + method, body, kind)
        if r.get('ok'):
            return r['result']
        wait = (r.get('parameters') or {}).get('retry_after')
        if not wait:
            say('telegram:', method, r.get('description') or r.get('why'))
            return None
        time.sleep(int(wait) + 2)
    return None


def send(it, data, tmp):
    """The sound, then its text in reply to it: [message, message] or None."""
    src = os.path.join(tmp, 'sound' + it['ext'])
    if subprocess.run(['curl', '-fsSL', '--retry', '3', '--max-time', '900', '-A', 'Mozilla/5.0 (alemad-app)', '-o', src, it['url']]).returncode:
        return None
    sec = int(data.get('sec', 0))
    caption = '🎧 %s\n📂 %s\n⏱ %s' % (it['title'], it['list'], st.clock(sec))
    if os.path.getsize(src) <= st.MAX_AUDIO:
        first = post('sendAudio', *form({'caption': caption[:1000], 'title': it['title'][:120], 'performer': 'الشيخ سلمان العماد',
                                         'duration': sec}, 'audio', 'sound' + it['ext'], src, tmp))
    else:
        first = post('sendMessage', {'text': caption + '\n🔗 ' + it['url']})
    os.remove(src)
    if not first:
        return None
    name = (re.sub(r'[\\/:*?"<>|\n\r]+', ' ', it['title']).strip()[:80] or it['name']) + '.txt'
    doc = os.path.join(tmp, 'text')
    st.text_file(it, data, doc)
    second = None
    for _ in range(3):
        second = post('sendDocument', *form({'caption': '📄 تفريغ: ' + it['title'][:900],
                                             'reply_parameters': json.dumps({'message_id': first['message_id']})}, 'document', name, doc, tmp))
        if second:
            break
        time.sleep(5)
    return [first['message_id'], second['message_id'] if second else 0]


def replace(it, data, ids, tmp):
    """A better text takes the place of the old one in the same message, so nothing is sent twice."""
    doc = os.path.join(tmp, 'text')
    st.text_file(it, data, doc)
    name = (re.sub(r'[\\/:*?"<>|\n\r]+', ' ', it['title']).strip()[:80] or it['name']) + '.txt'
    media = {'type': 'document', 'media': 'attach://file', 'caption': '📄 تفريغ: ' + it['title'][:900]}
    return post('editMessageMedia', *form({'message_id': ids[1], 'media': json.dumps(media, ensure_ascii=False)}, 'file', name, doc, tmp))


def size_of(data):
    return sum(len(x[1]) for x in data.get('s') or [])


def again(items, tr, sent, can, path, tmp):
    """The recordings whose first text lost much of the speech (tool/tafreegh.json: again), written out anew,
    a few each hour. The new text is taken only when it holds more than the old one."""
    names, by = CFG.get('again') or [], {it['name']: it for it in items}
    left = CFG.get('again_each_hour', 2)
    for name in names:
        it, mark = by.get(name), '_again/%s.json' % name
        if not it or path(it) not in tr.files:
            continue
        done = tr.read(mark) if mark in tr.files else {'n': 0}
        ids = sent.get(name)
        if done.get('ok'):
            if done.get('put') or not can or not ids or not ids[1]:
                continue
        elif done['n'] >= 3 or left <= 0 or time.time() > END:
            continue
        else:
            left -= 1
            old = tr.read(path(it))
            data, why = write_out(it, tmp)
            if data is None:
                say('again x', name, why)
                if '429' in why or '503' in why:
                    left = 0  # the day's share of the model is used up: another hour
                continue
            if size_of(data) < size_of(old) * 1.03:
                done = {'n': done['n'] + 1, 'ok': done['n'] >= 1, 'put': True}
                tr.write(mark, done, 'Looked again at %s' % name)
                say('again =', name, size_of(old), size_of(data))
                continue
            tr.write(path(it), data, 'Better text of %s' % name)
            index(it, data, ids)
            say('again +', name, size_of(old), '->', size_of(data), data['m'])
            done = {'n': done['n'] + 1, 'ok': True, 'put': not (ids and ids[1])}
        if can and not done['put']:
            done['put'] = bool(replace(it, tr.read(path(it)), ids, tmp))
            time.sleep(4)
        tr.write(mark, done, 'Looked again at %s' % name)


def index(it, data, ids):
    """Into the search bot's index, exactly as bot_index.py would put it."""
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, 'tr', it['key']))
        with open(os.path.join(d, 'tr', it['key'], '%s.json' % it['id']), 'w', encoding='utf-8') as f:
            json.dump(data, f, ensure_ascii=False)
        keep = bot_index.all_items
        bot_index.all_items = lambda _: [it]
        try:
            row = next(iter(bot_index.audio_items('', os.path.join(d, 'tr'), {it['name']: ids} if ids else {})))
        finally:
            bot_index.all_items = keep
    pieces = row.pop('pieces')[:bot_index.SPAN - 1]
    h = hashlib.md5(json.dumps([row, pieces], ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]
    r = ask('index', dict(row, h=h, w=bot_index.words(row['title']), pieces=[[a, raw, bot_index.words(p)] for a, raw, p in pieces]))
    if not r.get('ok'):
        say('index', it['name'], r.get('why'))


def broadcasts(tmp):
    """The sheikh's broadcasts that were published: the sound and the words written out in the app, never written twice."""
    for r in ask('live').get('list') or []:
        if r.get('tele') != 2:
            continue
        base = '%s/live/rec/%s' % (WORKER, r['id'])
        try:
            with urllib.request.urlopen(urllib.request.Request(base + '/text', headers={'user-agent': UA}), timeout=60) as f:
                words = json.loads(f.read())
        except Exception as e:  # noqa: BLE001
            say('broadcast', e)
            continue
        if not words.get('l') and words.get('job') == 'write':
            continue  # still being written out
        it = {'name': 'live_' + r['id'], 'title': r['title'] or 'بث مباشر', 'list': r.get('series') or 'البث المباشر', 'url': base + '.m4a', 'ext': '.m4a'}
        if send(it, {'sec': r['secs'], 's': [[int(x[0]), x[2]] for x in words.get('l') or []]}, tmp):
            ask('live', {'id': r['id'], 'tele': 3})
            say('> broadcast', r['id'])


def stamp(it):
    """When it was put on the sheikh's site (the number its file begins with)."""
    m = re.search(r'/(1[67]\d{8})_', it['url'])
    return int(m.group(1)) if m else 0


def main():
    if not CFG.get('on'):
        return
    state = ask('state')
    if not state.get('ok'):
        say('the worker does not answer:', state.get('why'))
        return
    items = [it for it in all_items(sys.argv[1]) if it['key'] != 's1']  # the Quran recitations are not written out
    only = CFG.get('only') or []
    if only:
        items = [it for it in items if it['name'] in only]
    items.sort(key=stamp)
    with tempfile.TemporaryDirectory() as tmp:
        tr, tg = Branch('tr', tmp), Branch('tg', tmp)
        book = tg.read('sent.json')
        sent = book['sent']
        fresh = 0

        def path(it):
            return '%s/%s.json' % (it['key'], it['id'])

        def fails(it):
            p = '_failed/%s.json' % it['name']
            return tr.read(p).get('n', 0) if p in tr.files else 0

        todo = [it for it in items if path(it) not in tr.files and fails(it) < 3]
        wait = [it for it in items if path(it) in tr.files and it['name'] not in sent]
        say('to write %d, to send %d, channel: %s' % (len(todo), len(wait), 'yes' if state.get('channel') else state.get('why')))
        can = bool(state.get('channel')) and CFG.get('send')
        for it in sorted(todo + wait, key=stamp):
            if time.time() > END:
                break
            if path(it) in tr.files:
                data = tr.read(path(it)) if can else None
            else:
                began = time.time()
                data, why = write_out(it, tmp)
                if data is None:
                    say('x', it['name'], why)
                    # Only what is wrong with the recording itself counts against it.
                    if why.startswith(('download HTTP', 'not an mp3')):
                        tr.write('_failed/%s.json' % it['name'], {'n': fails(it) + 1, 't': it['title'], 'u': it['url'], 'why': why},
                                 'Could not write %s' % it['name'])
                    continue
                tr.write(path(it), data, 'Text of %s' % it['name'])
                fresh += 1
                say('+', it['name'], '%ds of sound in %ds' % (data['sec'], time.time() - began), data['m'])
                index(it, data, None)
            if can:
                ids = send(it, data, tmp)
                if not ids:
                    say('could not send', it['name'])
                    can = False  # the next round goes on from here, in order
                    continue
                sent[it['name']] = ids
                book['chat'] = int(state['chat'])
                tg.write('sent.json', book, 'Sent %d' % len(sent))
                index(it, data, ids)
                say('>', it['name'])
                time.sleep(4)
        if can:
            broadcasts(tmp)
        again(items, tr, sent, can, path, tmp)
        say('written now %d, sent in all %d' % (fresh, len(sent)))


if __name__ == '__main__':
    main()
