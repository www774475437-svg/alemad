"""The same piece is often put on the sheikh's site and in his channel. This finds
the pairs, so that the app and the bot show each one once: {channel post: piece
of the site}, and {older post: newer post} when the channel itself repeats one."""
import json
import os
import re
import urllib.request
from collections import defaultdict

from telegram_to_fatwas import norm

HERE = os.path.dirname(os.path.abspath(__file__))
POSTS = 'https://raw.githubusercontent.com/www774475437-svg/alemad/media/posts.json'
WORDS = 5       # words in one piece of comparison
SAME = .88      # how much of the shorter text is in the other
MIN = 150       # letters: shorter ones are not compared


def marks(text):
    w = re.findall(r'\w+', norm(text))
    return {tuple(w[i:i + WORDS]) for i in range(len(w) - WORDS + 1)}


def channel():
    posts = {}
    with open(os.path.join(HERE, 'data', 'tg_history.json'), encoding='utf-8') as f:
        for p in json.load(f):
            posts[p['id']] = p['text']
    try:
        with urllib.request.urlopen(POSTS, timeout=40) as r:
            for p in json.loads(r.read().decode('utf-8')):
                posts[p['id']] = p['text']
    except Exception as e:  # noqa: BLE001
        print('posts not reached:', e)
    return posts


def find(texts, posts=None):
    posts = channel() if posts is None else posts
    rows = [('site-%s' % t['id'], t['text'] + ' ' + t['title']) for t in texts] + [('tg-%d' % i, x) for i, x in posts.items()]
    rows = [(i, marks(x)) for i, x in rows if len(x) >= MIN]
    rows = [r for r in rows if len(r[1]) >= 12]
    where, common = defaultdict(list), defaultdict(int)
    for n, (_, m) in enumerate(rows):
        for g in m:
            where[g].append(n)
    for at in where.values():
        if 1 < len(at) < 25:  # an opening said in every piece tells nothing
            for x in range(len(at)):
                for y in range(x + 1, len(at)):
                    common[at[x], at[y]] += 1
    out, best = {}, {}
    for (x, y), n in common.items():
        (a, ma), (b, mb) = rows[x], rows[y]
        part = n / min(len(ma), len(mb))
        if part < SAME:
            continue
        if a.startswith('site-') and b.startswith('tg-'):
            if len(mb) > len(ma) * 1.25:
                continue  # the channel holds more than the site: both stay
            if part > best.get(b, 0):
                best[b], out[b] = part, a
        elif a.startswith('tg-') and b.startswith('tg-') and .75 < len(ma) / len(mb) < 1.34:
            old, new = sorted((a, b), key=lambda i: int(i[3:]))
            if old not in best and out.get(old, '').startswith('site-') is False:
                out[old] = new
    # A post whose newer copy is itself on the site points at the site.
    for k in list(out):
        seen = {k}
        while out.get(out[k]) and out[k] not in seen:
            seen.add(out[k])
            out[k] = out[out[k]]
    return dict(sorted(out.items(), key=lambda e: int(e[0][3:])))
