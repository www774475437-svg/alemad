"""Posts what the sheikh published from the app to his Telegram channels.

The app never holds the bot's key: it leaves requests in Firestore
(tgQueue, staff only); this job — which has the key as a hidden GitHub
secret — posts them. Text → main channel, voice → recordings channel.
The bot only posts and edits its own posts; it never deletes anything.

Run inside the media branch folder. Keeps posted.json:
  answers: answer id -> message id (to edit later)
  ids: every main-channel message the app made (not pulled back in twice)
  voices: answer id -> recordings-channel message id
  done: queue ids already handled
"""
import base64
import hashlib
import sys
import html
import re
import datetime as dt
import json
import os
import urllib.error
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hijri  # noqa: E402

PROJECT = 'alemad-3970a'
KEY = 'AIzaSyBpyg8Ht4XhKwxcLvXv4GbiVeixz89OX1Y'
BASE = f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents'
HEAD = {'Content-Type': 'application/json', 'Referer': 'https://www774475437-svg.github.io/alemad/'}
TOKEN = os.environ.get('BOT_TOKEN', '').strip()
MAIN = '@salmansalehalemad'
AUDIO = '@salmansalehalemad'


def call(url, body=None):
    req = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(), headers=HEAD)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())


def val(v):
    for k in ('stringValue', 'booleanValue', 'doubleValue', 'timestampValue'):
        if k in v:
            return v[k]
    if 'integerValue' in v:
        return int(v['integerValue'])
    if 'mapValue' in v:
        return {k: val(x) for k, x in v['mapValue'].get('fields', {}).items()}
    if 'arrayValue' in v:
        return [val(x) for x in v['arrayValue'].get('values', [])]
    return None


def query(coll, field, op, value):
    r = call(f'{BASE}:runQuery?key={KEY}', {'structuredQuery': {
        'from': [{'collectionId': coll}],
        'where': {'fieldFilter': {'field': {'fieldPath': field}, 'op': op, 'value': value}},
    }})
    out = []
    for x in r:
        if 'document' in x:
            d = x['document']
            out.append((d['name'].rsplit('/', 1)[1], {k: val(v) for k, v in d.get('fields', {}).items()}))
    return out


LINK = re.compile(r'^\s*🔗\s*(https?://\S+)\s*$')


SITE = 'https://alemad-auw.pages.dev/'
_go = {}


def go_ok():
    """Is the website's go.html (opens the answer in the app or the store) live yet?"""
    if 'ok' not in _go:
        try:
            with urllib.request.urlopen(urllib.request.Request(SITE + 'go', method='HEAD', headers={'User-Agent': 'alemad-server/1.0'}), timeout=20) as r:
                _go['ok'] = r.status == 200
        except Exception:
            _go['ok'] = False
    return _go['ok']


def answer_link(aid):
    route = f'/a/{aid[3:]}' if aid.startswith('tg-') else f'/fatwa/{aid}'
    return (SITE + 'go#' if go_ok() else SITE + '#') + route


QA = re.compile(r'\s*السؤال:[ \t]*\n(.+?)\n\s*الجواب:[ \t]*\n(.+)\Z', re.S)
SIGN = re.compile(r'\n\s*((?:📱[^\n]*(?:تطبيق|سلمان)|✍[^\n]*سلمان)[^\n]*)\s*\Z')
# In the very words he sent.
NAME = '✍🏻الشيخ سلمان العماد حفِظه الله تعالى'


# He dated the answer with his own hand at its end: no second date under it.
DATED = re.compile(r'(?:رجب|شعبان|رمضان|شوال|محرم|صفر|ربيع|جماد|الحجة|القعدة)[^\n]{0,20}(?:14|١٤)[\d٠-٩]{2}[^\n]{0,12}\Z')


def headings(t):
    """«# …» at the head of a line (from where he copied it) becomes a bold line."""
    return re.sub(r'(?m)^#{1,6}[ \t]+(.+?)[ \t]*$', lambda m: '**' + m.group(1).replace('*', '').strip() + '**', t)


def bold(t):
    """Stars left around words (from where he copied them) become bold letters."""
    t = re.sub(r'\*\*([^*\n]+)\*\*', r'<b>\1</b>', t)
    return re.sub(r'(?<![*\w])\*([^*\n]+)\*(?![*\w])', r'<b>\1</b>', t)


def short(text, limit):
    """Escaped for Telegram, and never cut in the middle of a word."""
    if len(text) > limit:
        text = text[:limit].rsplit(' ', 1)[0].rstrip() + '…'
    return html.escape(text, quote=False)


def signed(line):
    """The line under a post is the sheikh's name alone, whatever an older app wrote there."""
    return NAME if 'سلمان' in line else line.strip()


def qa_post(text, link, day, own=''):
    """A question and its answer in one message: the question stands apart in a shaded
    block, the answer under it, then the day it was published. None when it is not one."""
    m = QA.match(text)
    if not m:
        return None
    q, a = m.group(1).strip(), headings(m.group(2).strip())
    sign = SIGN.search('\n' + a)
    if sign:
        a = ('\n' + a)[:sign.start()].strip()
    q = short(q, 1200)
    b = f'<b>السؤال:</b>\n<blockquote>{q}</blockquote>\n<b>الجواب:</b>\n{bold(short(a, 3700 - min(len(q), 1200)))}'
    if own or (day and not DATED.search(a)):
        b += '\n\n📅 ' + (html.escape(own, quote=False) or hijri.words(day))
    if sign:
        b += ('\n' if '📅' in b[-150:] else '\n\n') + html.escape(signed(sign.group(1)), quote=False)
    return b + f'\n\n📲 <a href="{html.escape(link)}">اضغط هنا للقراءة في التطبيق</a>' if link else b


def fmt(text, aid='', day=None, dated=None):
    """The app's link line becomes a short tappable line (no long address, no big preview).
    [dated]: what the sheikh chose under his message: the date is added (True), or not (False),
    or it is written in his own words (a text).
    None is an app that did not ask him yet: under an answer it is added, under an article not."""
    if dated is False:
        day = None
    own = ' '.join(dated.split())[:120] if isinstance(dated, str) else ''
    lines, url = [], None
    for ln in text.split('\n'):
        m = LINK.match(ln)
        if m and url is None:
            url = m.group(1)
            continue
        lines.append(ln)
    if url and '/#/' in url and go_ok():
        url = url.replace('/#/', '/go#/', 1)
    if not url and aid:
        url = answer_link(aid)
    post = qa_post('\n'.join(lines).rstrip(), url, day, own)
    if post:
        return post
    whole = '\n' + '\n'.join(lines).rstrip()
    sign = SIGN.search(whole)
    if sign:
        whole = whole[:sign.start()]
    whole = whole.strip()
    body = html.escape(whole, quote=False)
    if len(body) > 3700:
        body = body[:3690].rsplit('&', 1)[0] if '&' in body[3680:3690] else body[:3690]
        body += '…'
    if own or (dated and day and not DATED.search(whole)):
        body += '\n\n📅 ' + (html.escape(own, quote=False) or hijri.words(day))
        if sign:
            body += '\n' + signed(sign.group(1))
    elif sign:
        body += '\n\n' + signed(sign.group(1))
    if url:
        body += f'\n\n📲 <a href="{html.escape(url)}">اضغط هنا للقراءة في التطبيق</a>'
    return body


def live_text(m):
    """What the sheikh wrote about his broadcast, with the links he ticked under it."""
    body = html.escape((m.get('text') or '').strip()[:3500], quote=False)
    for key, word in (('live', 'اضغط هنا للدخول إلى البث المباشر'), ('app', 'اضغط هنا لتحميل التطبيق')):
        u = m.get(key) or ''
        if u.startswith('https://alemad-auw.pages.dev/'):
            body += f'\n\n📲 <a href="{html.escape(u)}">{word}</a>'
    return body


LIVE = 'https://alemad-auw.pages.dev/'


def after_text(rid, text, can):
    """What the same message becomes when the broadcast is over."""
    link, word = (f'{LIVE}live?r={rid}', 'اضغط هنا للاستماع إليه في التطبيق') if can else (LIVE + 'app', 'اضغط هنا لفتح تطبيق الشيخ')
    return html.escape(text.strip()[:3500], quote=False) + f'\n\n📲 <a href="{html.escape(link)}">{word}</a>'


def tg(method, **params):
    req = urllib.request.Request(f'https://api.telegram.org/bot{TOKEN}/{method}',
                                 data=json.dumps(params).encode(), headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())


def tg_file(method, field, name, data, **params):
    """multipart/form-data upload (voice or audio)."""
    b = uuid.uuid4().hex
    parts = []
    for k, v in params.items():
        parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{field}"; filename="{name}"\r\n'
                 f'Content-Type: application/octet-stream\r\n\r\n'.encode() + data + b'\r\n')
    parts.append(f'--{b}--\r\n'.encode())
    req = urllib.request.Request(f'https://api.telegram.org/bot{TOKEN}/{method}', data=b''.join(parts),
                                 headers={'Content-Type': f'multipart/form-data; boundary={b}'})
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.loads(r.read())


WORKER = 'https://alemad-bot.www774475437.workers.dev'


def worker(path, body=None):
    head = {'x-key': hashlib.sha256((''.join(TOKEN.split()) + ':tafreegh').encode()).hexdigest()[:48], 'User-Agent': 'alemad-server/1.0', 'Content-Type': 'application/json'}
    with urllib.request.urlopen(urllib.request.Request(WORKER + path, data=body and json.dumps(body).encode(), headers=head), timeout=60) as r:
        return json.loads(r.read())


def follow_calls(state, now, ask=worker, send=None):
    """The message that called to a broadcast says, after it ended, when it was and where its recording is.
    It follows what the sheikh does (opens it, publishes it, sends it here) for forty days."""
    send = send or tg
    calls = state.setdefault('calls', {})
    for rid in [k for k, c in calls.items() if c.get('at', 0) < now - 40 * 86400000]:
        del calls[rid]
    if not calls:
        return False
    changed = False
    ids = sorted(calls, key=lambda k: -calls[k].get('at', 0))[:60]
    for x in ask('/tr/live?of=' + ','.join(ids)).get('of', []):
        c = calls.get(x['id'])
        if not c or x.get('live') or x.get('text') is None and not x.get('none'):
            continue
        body = after_text(x['id'], x.get('text') or 'انتهى البث المباشر.\nوتجد البثوث القادمة في تطبيق الشيخ.', x.get('can'))
        if body == c.get('text'):
            continue
        for mid in c['mids']:
            try:
                send('editMessageText', chat_id=MAIN, message_id=mid, text=body, parse_mode='HTML', link_preview_options={'is_disabled': True})
            except urllib.error.HTTPError as e:
                if e.code != 400:  # 400: it was deleted from the channel, or says this already
                    raise
        c['text'] = body
        changed = True
        print('the message of', x['id'], 'follows it')
    return changed


def broadcasts():
    """Broadcasts the sheikh published and asked to send: the sound goes to his channel.
    (The recordings channel gets it, with its words, from tool/tafreegh.py.)"""

    def ask(body=None):
        return worker('/tr/live', body)

    for r in ask().get('list', []):
        if r.get('tele') != 1:
            continue
        req = urllib.request.Request(f"{WORKER}/live/rec/{r['id']}.m4a", headers={'User-Agent': 'alemad-server/1.0'})
        with urllib.request.urlopen(req, timeout=600) as f:
            data = f.read()
        cap = r['title'] or 'بث الشيخ سلمان العماد'
        if r.get('series'):
            cap += '\n' + r['series']
        if len(data) < 49 * 1024 * 1024:
            tg_file('sendAudio', 'audio', 'live.m4a', data, chat_id=AUDIO, caption=cap[:1000], title=(r['title'] or 'بث مباشر')[:120],
                    performer=r.get('who') or 'الشيخ سلمان العماد', duration=int(r.get('secs') or 0))
        ask({'id': r['id'], 'tele': 2})
        print('posted broadcast', r['id'])


def day_of(state, aid):
    """The day an answer was first published: an edit never changes it."""
    day = (state.get('days') or {}).get(aid)
    if not day:
        try:
            day = val(call(f'{BASE}/answers/{aid}?key={KEY}')['fields'].get('date', {}))
        except Exception:
            day = None
    try:
        return dt.date.fromisoformat(day)
    except (TypeError, ValueError):
        return None


def edit(state, aid, text):
    try:
        tg('editMessageText', chat_id=MAIN, message_id=state['answers'][aid], text=fmt(text, aid, day_of(state, aid), (state.get('dated') or {}).get(aid)), parse_mode='HTML',
           link_preview_options={'is_disabled': True})
    except urllib.error.HTTPError as e:
        if b'not modified' not in e.read():
            raise


def main():
    if not TOKEN:
        print('no bot key (TELEGRAM_BOT_TOKEN secret) — nothing posted')
        return
    try:
        state = json.load(open('posted.json', encoding='utf-8'))
    except Exception:
        state = {'answers': {}, 'ids': [], 'voices': {}, 'done': []}
    done = set(state.get('done', []))
    now = int(dt.datetime.now(dt.timezone.utc).timestamp() * 1000)
    since = now - 7 * 86400000
    items = sorted(query('tgQueue', 'at', 'GREATER_THAN_OR_EQUAL', {'integerValue': str(since)}), key=lambda x: x[1].get('at', 0))
    changed = False
    for qid, m in items:
        if qid in done or int(m.get('at', 0)) > now:
            continue
        kind, text, aid = m.get('kind'), (m.get('text') or '').strip(), m.get('answerId') or ''
        try:
            if kind == 'text' and text.startswith('الشيخ في بث مباشر الآن'):
                pass  # the app before 2.0 sent this by itself; now only the sheikh's own press sends
            elif kind == 'live' and text:
                if int(m.get('at', 0)) > now - 3 * 3600000:  # an old call to a broadcast is of no use
                    r = tg('sendMessage', chat_id=MAIN, text=live_text(m), parse_mode='HTML', link_preview_options={'is_disabled': True})
                    state['ids'].append(r['result']['message_id'])
                    if m.get('rec'):
                        c = state.setdefault('calls', {}).setdefault(m['rec'], {'mids': [], 'at': now})
                        c['mids'].append(r['result']['message_id'])
            elif kind == 'text' and text and aid and aid in state['answers']:
                edit(state, aid, text)  # it is in the channel already: never a second copy
            elif kind == 'text' and text:
                dated = m.get('date') if isinstance(m.get('date'), (bool, str)) and m.get('date') != '' else None
                r = tg('sendMessage', chat_id=MAIN, text=fmt(text, aid, hijri.aden(now), dated), parse_mode='HTML', link_preview_options={'is_disabled': True})
                mid = r['result']['message_id']
                state['ids'].append(mid)
                if aid:
                    state['answers'][aid] = mid
                    state.setdefault('days', {})[aid] = hijri.aden(now).isoformat()
                    if dated is not None:
                        state.setdefault('dated', {})[aid] = dated
            elif kind == 'edit' and text and aid in state['answers']:
                edit(state, aid, text)
            elif kind == 'voice':
                parts = sorted(query('tgVoice', 'q', 'EQUAL', {'stringValue': qid}), key=lambda x: x[1].get('n', 0))
                data = base64.b64decode(''.join(p[1].get('data', '') for p in parts))
                ext = m.get('ext') or 'ogg'
                if ext == 'ogg':
                    r = tg_file('sendVoice', 'voice', 'voice.ogg', data, chat_id=AUDIO, caption=text)
                else:
                    r = tg_file('sendAudio', 'audio', f'voice.{ext}', data, chat_id=AUDIO, caption=text, title=text or 'تسجيل')
                if aid:
                    state['voices'][aid] = r['result']['message_id']
            done.add(qid)
            changed = True
            print('posted', kind, qid)
        except Exception as e:
            print('could not post', qid, e)
    try:
        changed = follow_calls(state, now) or changed
    except Exception as e:
        print('calls', e)
    state['done'] = sorted(done)[-2000:]
    state['ids'] = state['ids'][-5000:]
    if changed:
        json.dump(state, open('posted.json', 'w', encoding='utf-8'), ensure_ascii=False)


if __name__ == '__main__':
    main()
    if TOKEN:
        try:
            broadcasts()
        except Exception as e:
            print('broadcasts', e)
