#!/usr/bin/env python3
"""Every recording of the sheikh's site, from the lists in the `site` branch.

Used by the mirror (tool/mirror_audio.py) and the transcriber
(tool/transcribe.py) so both name a recording the same way:
`<list key>_<id>`, e.g. `s6_700` or `c78_2003`.
"""
import json
import os
import urllib.parse


def all_items(site_dir):
    """Yields dicts: name, key, id, title, url, ext, list (the list's name)."""
    with open(os.path.join(site_dir, 'index.json'), encoding='utf-8') as f:
        index = json.load(f)
    keys = []
    for group in index.get('audio', []):
        keys += [c['key'] for c in group.get('cats', [])]
    for field in index.get('lessons', []):
        keys += [c['key'] for c in field.get('courses', [])]
    seen = set()
    for key in keys:
        path = os.path.join(site_dir, 'lists', key + '.json')
        if not os.path.exists(path):
            continue
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
        for it in data.get('items', []):
            url = it.get('u') or ''
            if not url.startswith('http'):
                continue
            name = '%s_%s' % (key, it.get('id'))
            if name in seen:
                continue
            seen.add(name)
            ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower()
            if ext not in ('.mp3', '.m4a', '.ogg', '.wav', '.aac', '.mp4', '.opus', '.wma'):
                ext = '.mp3'
            yield {
                'name': name,
                'key': key,
                'id': it.get('id'),
                'title': it.get('t') or '',
                'url': url,
                'ext': ext,
                'list': data.get('name') or key,
            }
