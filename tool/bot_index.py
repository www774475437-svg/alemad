#!/usr/bin/env python3
"""Builds the search bot's index: every recording of the sheikh with its
written-out text by the minute, and his articles (channel and site).

  python3 bot_index.py <site dir> <tr dir> <tg dir> <fatwas.json> <have.json> <out.sql> [videos.json]

`have.json` is what the database already holds ([{id, n, h}, ...]); only what
is new or changed is written to `out.sql`, so each run adds little.
"""
import hashlib
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from audio_lists import all_items  # noqa: E402

CHUNK = 1500   # letters of text in one searchable piece
SPAN = 2000    # piece numbers kept for one item

_MARKS = re.compile('[ؐ-ًؚ-ٰٟۖ-ۭـ]')
_OTHER = re.compile('[^0-9a-zء-ي]+')
_ARTICLE = re.compile('^(?:[وفبكل]?ال|لل)(?=.{3})')
_DIGITS = str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789')


def words(text):
    """The same shaping of words as in bot/worker.js (norm)."""
    t = _MARKS.sub('', (text or '').lower()).translate(_DIGITS)
    t = re.sub('[أإآٱ]', 'ا', t)
    t = t.replace('ى', 'ي').replace('ة', 'ه')
    t = t.replace('ؤ', 'و').replace('ئ', 'ي')
    out = []
    for w in _OTHER.sub(' ', t).split():
        out.append(_ARTICLE.sub('', w))
    return ' '.join(out)


def q(v):
    if v is None:
        return 'NULL'
    if isinstance(v, int):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


def audio_items(site_dir, tr_dir, sent):
    for it in all_items(site_dir):
        path = os.path.join(tr_dir, it['key'], '%s.json' % it['id'])
        data = None
        if os.path.exists(path):
            with open(path, encoding='utf-8') as f:
                data = json.load(f)
            if data.get('part'):
                data = None
        pieces, buf, size, start = [], [], 0, 0
        for sec, text in (data or {}).get('s', []):
            text = text.strip()
            if not text:
                continue
            if not buf:
                start = int(sec)
            buf.append([int(sec), text])
            size += len(text)
            if size >= CHUNK:
                pieces.append((start, json.dumps(buf, ensure_ascii=False, separators=(',', ':')),
                               ' '.join(x[1] for x in buf)))
                buf, size = [], 0
        if buf:
            pieces.append((start, json.dumps(buf, ensure_ascii=False, separators=(',', ':')),
                           ' '.join(x[1] for x in buf)))
        ids = sent.get(it['name']) or [None, None]
        yield {
            'id': it['name'], 'kind': 'a', 'title': it['title'], 'sec': it['list'], 'url': it['url'],
            'dur': int((data or {}).get('sec', 0)), 'a': ids[0], 'd': ids[1] if len(ids) > 1 else None,
            'date': '', 'pieces': pieces,
        }


def split_text(text):
    pieces, buf = [], ''
    for para in re.split(r'\n\s*\n', text):
        para = para.strip()
        while len(para) > CHUNK * 2:
            cut = para.rfind(' ', 0, CHUNK * 2)
            cut = cut if cut > 0 else CHUNK * 2
            pieces.append(para[:cut])
            para = para[cut:].strip()
        if buf and len(buf) + len(para) > CHUNK:
            pieces.append(buf)
            buf = ''
        buf = (buf + '\n\n' + para).strip()
    if buf:
        pieces.append(buf)
    return pieces


def article_items(site_dir, fatwas):
    seen = set()
    rows = []
    path = os.path.join(site_dir, 'texts.json')
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            for x in json.load(f):
                rows.append(('s', 'w-' + str(x['id']), x.get('title') or '', x.get('section') or 'مقالات الموقع',
                             x.get('text') or '', x.get('date') or '', x.get('source') or ''))
    if os.path.exists(fatwas):
        with open(fatwas, encoding='utf-8') as f:
            for x in json.load(f):
                if str(x.get('id', '')).startswith('sample'):
                    continue
                body = ((x.get('question') or '') + '\n\n' + (x.get('answer') or '')).strip()
                rows.append(('p', str(x['id']), x.get('title') or '',
                             'فتاوى القناة' if x.get('type') == 'fatwa' else 'مقالات القناة',
                             body, x.get('date') or '', x.get('source') or ''))
    # The pairs that say the same thing (tool/twins.py): the piece of the site is kept.
    pairs = {}
    path = os.path.join(site_dir, 'twins.json')
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            pairs = json.load(f)
    ids = {'site-' + r[1][2:] if r[0] == 's' else r[1] for r in rows}
    for kind, id_, title, sec, body, date, src in rows:
        if kind == 'p' and (pairs.get(id_) in ids or id_.startswith('site-')):
            continue
        # The same article often sits in the channel and on the site: once.
        # (Many open with the same long praise, so the start alone is not enough.)
        key = hashlib.md5(words(body)[:2500].encode()).hexdigest()
        if not body or body.startswith('هذا المكتوب محفوظ صورةً') or key in seen:
            continue
        seen.add(key)
        yield {
            'id': id_, 'kind': kind, 'title': title.strip('* \n'), 'sec': sec, 'url': src, 'dur': 0,
            'a': None, 'd': None, 'date': date,
            'pieces': [(i, p, p) for i, p in enumerate(split_text(body))],
        }


def main():
    site_dir, tr_dir, tg_dir, fatwas, have_path, out_path = sys.argv[1:7]
    sent, chat = {}, None
    path = os.path.join(tg_dir, 'sent.json')
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            state = json.load(f)
        sent, chat = state.get('sent', {}), state.get('chat')
    have = {}
    if os.path.exists(have_path):
        with open(have_path, encoding='utf-8') as f:
            have = {r['id']: r for r in json.load(f)}
    top = max([int(r['n']) for r in have.values()] or [0])

    out, new, changed, same = [], 0, 0, 0
    live = set()
    for it in list(audio_items(site_dir, tr_dir, sent)) + list(article_items(site_dir, fatwas)):
        live.add(it['id'])
        pieces = it.pop('pieces')[:SPAN - 1]
        h = hashlib.md5(json.dumps([it, pieces], ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]
        old = have.get(it['id'])
        if old and old.get('h') == h:
            same += 1
            continue
        if old:
            n = int(old['n'])
            changed += 1
            out += ['DELETE FROM ft WHERE rowid BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM chunk WHERE id BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM item WHERE n=%d;' % n]
        else:
            top += 1
            n = top
            new += 1
        out.append('INSERT INTO item(n,id,kind,title,sec,url,dur,a,d,date,pieces,h) VALUES(%s);' % ','.join(
            q(v) for v in (n, it['id'], it['kind'], it['title'], it['sec'], it['url'], it['dur'],
                           it['a'], it['d'], it['date'], len(pieces), h)))
        base = n * SPAN
        out.append('INSERT INTO chunk(id,item,at,raw) VALUES(%d,%d,-1,\'\');' % (base, n))
        out.append('INSERT INTO ft(rowid,t,b) VALUES(%d,%s,\'\');' % (base, q(words(it['title']))))
        for i, (at, raw, plain) in enumerate(pieces):
            out.append('INSERT INTO chunk(id,item,at,raw) VALUES(%d,%d,%d,%s);' % (base + 1 + i, n, at, q(raw)))
            out.append('INSERT INTO ft(rowid,t,b) VALUES(%d,\'\',%s);' % (base + 1 + i, q(words(plain))))
    gone = 0
    for id_, old in have.items():
        if id_ not in live:
            n = int(old['n'])
            gone += 1
            out += ['DELETE FROM ft WHERE rowid BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM chunk WHERE id BETWEEN %d AND %d;' % (n * SPAN, n * SPAN + SPAN - 1),
                    'DELETE FROM item WHERE n=%d;' % n]
    # Videos of the sheikh's YouTube channel, to offer the video of a lesson.
    vids = sys.argv[7] if len(sys.argv) > 7 else ''
    if vids and os.path.exists(vids):
        with open(vids, encoding='utf-8') as f:
            vs = json.load(f) or []
        if vs:
            out.append('DELETE FROM vid;')
            for v in vs:
                if v.get('id') and v.get('title'):
                    out.append('INSERT INTO vid(k,url,title) VALUES(%s,%s,%s);' % (
                        q(words(v['title'])), q('https://youtu.be/' + v['id']), q(v['title'])))
    if chat:
        out.append("INSERT OR REPLACE INTO meta(k,v) VALUES('chat',%s);" % q(str(chat)))
    with open(out_path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out) + '\n')
    print('new %d, changed %d, removed %d, same %d, lines %d' % (new, changed, gone, same, len(out)))


if __name__ == '__main__':
    main()
