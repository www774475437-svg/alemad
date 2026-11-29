#!/usr/bin/env python3
"""A second copy of the sheikh's recordings, kept as GitHub release files.

For each list of the site a release `audio-<key>` holds its recordings as
`<key>_<id>.mp3`, so the address of a copy is known from the name alone:
  https://github.com/<repo>/releases/download/audio-<key>/<key>_<id>.mp3
The app plays the site's own file first and this copy when the site fails.

Run from the root of a checkout of the `store` branch:
  python3 -I mirror_audio.py <site dir>
`audio.json` there lists what is already stored. Each run takes at most
LIMIT new files, to stay inside GitHub's hourly request allowance.
"""
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from audio_lists import all_items  # noqa: E402

REPO = os.environ['GITHUB_REPOSITORY']
LIMIT = int(os.environ.get('LIMIT', '200'))
DEADLINE = time.time() + int(os.environ.get('MINUTES', '45')) * 60
MAX_BYTES = 1900 * 1024 * 1024  # a release file may not pass 2 GB
MANIFEST = 'audio.json'


def run(*cmd, quiet=False):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 and not quiet:
        print('  failed:', ' '.join(cmd[:4]), (r.stderr or '').strip()[:300], flush=True)
    return r.returncode == 0


def save(manifest, message):
    with open(MANIFEST, 'w', encoding='utf-8') as f:
        json.dump(manifest, f, ensure_ascii=False, indent=0, sort_keys=True)
    run('git', 'add', MANIFEST)
    if run('git', 'diff', '--cached', '--quiet', quiet=True):
        return
    run('git', 'commit', '-q', '-m', message)
    run('git', 'push', '-q', 'origin', 'HEAD:store')


def main():
    site_dir = sys.argv[1]
    manifest = {'files': {}, 'failed': {}}
    if os.path.exists(MANIFEST):
        with open(MANIFEST, encoding='utf-8') as f:
            manifest.update(json.load(f))
    files, failed = manifest['files'], manifest['failed']

    items = list(all_items(site_dir))
    todo = [it for it in items if it['name'] not in files and failed.get(it['name'], 0) < 3]
    print('recordings: %d, stored: %d, to take: %d' % (len(items), len(files), len(todo)), flush=True)

    releases = set()
    done = 0
    for it in todo:
        if done >= LIMIT or time.time() > DEADLINE:
            break
        tag = 'audio-' + it['key']
        asset = it['name'] + it['ext']
        if tag not in releases:
            if not run('gh', 'release', 'view', tag, '--repo', REPO, quiet=True):
                if not run('gh', 'release', 'create', tag, '--repo', REPO, '--latest=false',
                           '--title', 'صوتيات: ' + it['list'],
                           '--notes', 'نسخة محفوظة من تسجيلات الشيخ سلمان العماد (%s).' % it['list']):
                    break
            releases.add(tag)
        ok = run('curl', '-fsSL', '--retry', '3', '--max-time', '1500', '-o', asset, it['url'])
        size = os.path.getsize(asset) if ok and os.path.exists(asset) else 0
        if ok and 10000 < size < MAX_BYTES:
            ok = run('gh', 'release', 'upload', tag, asset, '--repo', REPO, '--clobber')
        else:
            ok = False
        if os.path.exists(asset):
            os.remove(asset)
        if ok:
            files[it['name']] = {'f': asset, 'n': size}
            failed.pop(it['name'], None)
            done += 1
            print('%4d %s %.1f MB' % (done, asset, size / 1048576), flush=True)
        else:
            failed[it['name']] = failed.get(it['name'], 0) + 1
            print('   x %s (size %d)' % (asset, size), flush=True)
        if done and done % 20 == 0:
            save(manifest, 'Stored %d recordings' % len(files))
    save(manifest, 'Stored %d recordings' % len(files))
    total = sum(v['n'] for v in files.values())
    print('stored now: %d of %d, %.1f GB' % (len(files), len(items), total / 1073741824), flush=True)


if __name__ == '__main__':
    main()
