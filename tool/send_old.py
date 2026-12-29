"""Answers that were published in the app only: into the channel, once each, with the day they were first published."""
import json, os, re, sys, time, traceback, urllib.error
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tg_publish as t

IDS = ['6arA0Rpgy8CUpD3TT1jg', 'X5OqWINNzJDWQ3W3jx3s', 'gQOIcifv4xEFOq4nT7H9']


def post_of(aid):
    f = {k: t.val(v) for k, v in t.call(f'{t.BASE}/answers/{aid}?key={t.KEY}')['fields'].items()}
    a = re.sub(r'(?m)^#+[ \t]+(.+?)[ \t]*$', r'**\1**', f['answer'].strip())
    text = f"السؤال:\n{f['question'].strip()}\n\nالجواب:\n{a}\n\n📱 تطبيق الشيخ سلمان العماد"
    return t.fmt(text, aid, t.day_of({}, aid)), f['date']


def send(**kw):
    """Tried again only when the connection itself was refused, before the message left."""
    for n in range(5):
        try:
            return t.tg('sendMessage', **kw)
        except urllib.error.HTTPError:
            raise
        except urllib.error.URLError as e:
            tb = e.__context__.__traceback__ if e.__context__ else None
            names = [f.name for f in traceback.extract_tb(tb)] if tb else []
            if not {'connect', 'create_connection'} & set(names) or n == 4:
                raise
            print('connection refused, nothing sent; again')
            time.sleep(8)


def main():
    state = json.load(open('posted.json', encoding='utf-8'))
    for aid in IDS:
        if aid in state['answers']:
            print('already', aid)
            continue
        body, day = post_of(aid)
        for n in range(6):  # the way to Telegram is open before anything is sent
            try:
                t.tg('getMe')
                break
            except Exception as e:
                print('waiting', type(e).__name__)
                time.sleep(5 + 5 * n)
        else:
            sys.exit('no way to Telegram')
        r = send(chat_id=t.MAIN, text=body, parse_mode='HTML', link_preview_options={'is_disabled': True})
        mid = r['result']['message_id']
        state['ids'].append(mid)
        state['answers'][aid] = mid
        state.setdefault('days', {})[aid] = day
        json.dump(state, open('posted.json', 'w', encoding='utf-8'), ensure_ascii=False)
        print('posted', aid, mid)
        time.sleep(3)


if __name__ == '__main__':
    main()
