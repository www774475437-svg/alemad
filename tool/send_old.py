"""Answers that were published in the app only: into the channel, once each, with the day they were first published."""
import json, os, re, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tg_publish as t

IDS = ['6arA0Rpgy8CUpD3TT1jg', 'X5OqWINNzJDWQ3W3jx3s', 'gQOIcifv4xEFOq4nT7H9']


def post_of(aid):
    f = {k: t.val(v) for k, v in t.call(f'{t.BASE}/answers/{aid}?key={t.KEY}')['fields'].items()}
    a = re.sub(r'(?m)^#+[ \t]+(.+?)[ \t]*$', r'**\1**', f['answer'].strip())
    text = f"السؤال:\n{f['question'].strip()}\n\nالجواب:\n{a}\n\n📱 تطبيق الشيخ سلمان العماد"
    return t.fmt(text, aid, t.day_of({}, aid)), f['date']


def main():
    state = json.load(open('posted.json', encoding='utf-8'))
    for aid in IDS:
        if aid in state['answers']:
            print('already', aid)
            continue
        body, day = post_of(aid)
        r = t.tg('sendMessage', chat_id=t.MAIN, text=body, parse_mode='HTML', link_preview_options={'is_disabled': True})
        mid = r['result']['message_id']
        state['ids'].append(mid)
        state['answers'][aid] = mid
        state.setdefault('days', {})[aid] = day
        json.dump(state, open('posted.json', 'w', encoding='utf-8'), ensure_ascii=False)
        print('posted', aid, mid)
        time.sleep(3)


if __name__ == '__main__':
    main()
