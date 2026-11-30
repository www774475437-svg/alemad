#!/usr/bin/env python3
"""Sends each written-out recording to a Telegram channel: the sound, then
right after it the text as a file with the same title.

  python3 send_telegram.py <site dir> <tr dir>

Run from a checkout of the `tg` branch; `sent.json` there keeps the channel
and what was sent. One recording at a time, so a text never comes apart from
its sound. The channel is the one where the bot was made an admin (found by
itself the first time), or CHANNEL (@name or id) when given.
"""
import json
import os
import re
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from audio_lists import all_items  # noqa: E402

TOKEN = os.environ.get('BOT_TOKEN', '').strip()
API = 'https://api.telegram.org/bot%s/' % TOKEN
LIMIT = int(os.environ.get('LIMIT', '30'))
DEADLINE = time.time() + int(os.environ.get('MINUTES', '40')) * 60
STATE = 'sent.json'
MAX_AUDIO = 49 * 1024 * 1024  # a bot may send a file of up to 50 MB


def call(method, fields, file_field=None, path=None):
    cmd = ['curl', '-sS', '--max-time', '600', API + method]
    for k, v in fields.items():
        cmd += ['--form-string', '%s=%s' % (k, v)]
    if file_field:
        cmd += ['-F', '%s=@%s' % (file_field, path)]
    for _ in range(4):
        r = subprocess.run(cmd, capture_output=True, text=True)
        try:
            data = json.loads(r.stdout)
        except ValueError:
            data = {'ok': False, 'description': 'no answer'}
        if data.get('ok'):
            return data['result']
        wait = (data.get('parameters') or {}).get('retry_after')
        if not wait:
            print('  telegram:', method, data.get('description'), flush=True)
            return None
        time.sleep(int(wait) + 2)
    return None


def find_channel():
    """The channel where the bot was just made an admin."""
    updates = call('getUpdates', {'allowed_updates': '["my_chat_member","channel_post","message"]'}) or []
    print('updates:', [sorted(k for k in u if k != 'update_id') for u in updates], flush=True)
    for u in reversed(updates):
        m = u.get('my_chat_member') or u.get('channel_post') or {}
        chat = m.get('chat') or {}
        if chat.get('type') == 'channel':
            return chat.get('id')
    return None


def clock(sec):
    h, m, s = sec // 3600, sec % 3600 // 60, sec % 60
    return '%d:%02d:%02d' % (h, m, s) if h else '%02d:%02d' % (m, s)


def text_file(it, data, path):
    lines = [it['title'], 'الشيخ سلمان بن صالح العماد — ' + it['list'],
             'المدة: ' + clock(data.get('sec', 0)),
             'تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.', '']
    start, buf = 0, ''
    for sec, text in data.get('s', []):
        if not buf:
            start = sec
        buf = (buf + ' ' + text.strip()).strip()
        if len(buf) >= 220:
            lines += ['[%s] %s' % (clock(start), buf), '']
            buf = ''
    if buf:
        lines += ['[%s] %s' % (clock(start), buf), '']
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))


def save(state, message):
    with open(STATE, 'w', encoding='utf-8') as f:
        json.dump(state, f, ensure_ascii=False, indent=0, sort_keys=True)
    subprocess.run(['git', 'add', STATE])
    if subprocess.run(['git', 'diff', '--cached', '--quiet']).returncode == 0:
        return
    subprocess.run(['git', 'commit', '-q', '-m', message])
    subprocess.run(['git', 'push', '-q', 'origin', 'HEAD:tg'])


def main():
    if not TOKEN:
        print('no bot token yet')
        return
    site_dir, tr_dir = sys.argv[1], sys.argv[2]
    state = {'chat': None, 'sent': {}}
    if os.path.exists(STATE):
        with open(STATE, encoding='utf-8') as f:
            state.update(json.load(f))
    chat = os.environ.get('CHANNEL', '').strip() or state.get('chat') or find_channel()
    if not chat:
        print('the bot is not an admin of a channel yet')
        return
    state['chat'] = chat
    sent = state['sent']

    done = 0
    for it in all_items(site_dir):
        if done >= LIMIT or time.time() > DEADLINE:
            break
        if it['name'] in sent:
            continue
        path = os.path.join(tr_dir, it['key'], '%s.json' % it['id'])
        if not os.path.exists(path):
            continue
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
        if data.get('part'):
            continue
        sec = int(data.get('sec', 0))
        caption = '🎧 %s\n📂 %s\n⏱ %s' % (it['title'], it['list'], clock(sec))
        src = 'sound' + it['ext']
        ok = subprocess.run(['curl', '-fsSL', '--retry', '3', '--max-time', '1200', '-o', src, it['url']]).returncode == 0
        first = None
        if ok and 10000 < os.path.getsize(src) <= MAX_AUDIO:
            first = call('sendAudio', {'chat_id': chat, 'caption': caption[:1000], 'title': it['title'][:120],
                                       'performer': 'الشيخ سلمان العماد', 'duration': sec}, 'audio', src)
        elif ok:
            first = call('sendMessage', {'chat_id': chat, 'text': caption + '\n🔗 ' + it['url']})
        if os.path.exists(src):
            os.remove(src)
        if not first:
            print('   x', it['name'], flush=True)
            if not ok:
                continue
            break  # Telegram refused: stop, the next run tries again
        time.sleep(3)
        name = re.sub(r'[\\/:*?"<>|\n\r]+', ' ', it['title']).strip()[:80] or it['name']
        doc = name + '.txt'
        text_file(it, data, doc)
        second = call('sendDocument', {'chat_id': chat, 'caption': '📄 تفريغ: ' + it['title'][:900],
                                       'reply_to_message_id': first['message_id']}, 'document', doc)
        os.remove(doc)
        sent[it['name']] = [first['message_id'], second['message_id'] if second else 0]
        done += 1
        print('%3d %s' % (done, it['name']), flush=True)
        save(state, 'Sent %d' % len(sent))  # after every recording, so none is sent twice
        time.sleep(4)
    save(state, 'Sent %d' % len(sent))
    print('sent now: %d' % len(sent))


if __name__ == '__main__':
    main()
