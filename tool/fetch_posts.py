"""Takes the sheikh's written posts from his Telegram channel through the bot
(an admin there) and keeps them in the `media` branch. No sound is copied:
the recordings come from the sheikh's own site.

  all.json    every written post the bot saw (text only)
  posts.json  only the sheikh's own articles and answers, which the app shows
  state.json  where the bot stopped, so no post is taken twice or missed

A post that carries a recording or a video (its words are only the name of
the recording) is left out. An article with a link in it is kept.
Never fails the run."""
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import channel_to_answers as ca  # noqa: E402

TOKEN = os.environ.get("BOT_TOKEN", "").strip()
CHANNEL = "salmansalehalemad"
ROOT = Path(os.environ.get("MEDIA_ROOT", "."))
ALL, POSTS, STATE = ROOT / "all.json", ROOT / "posts.json", ROOT / "state.json"


def api(method, **params):
    q = "&".join(f"{k}={urllib.request.quote(str(v))}" for k, v in params.items())
    with urllib.request.urlopen(f"https://api.telegram.org/bot{TOKEN}/{method}?{q}", timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def load(path, default):
    return json.loads(path.read_text("utf-8")) if path.exists() else default


def wanted(text):
    text = ca.clean(text)
    return bool(text) and not ca.LINK_ONLY.match(text) and ca.is_article(text)


def main():
    if not TOKEN:
        print("no bot token")
        return
    posts = load(ALL, [])
    state = load(STATE, {"offset": 0})
    have = {p["id"] for p in posts}
    print("bot:", api("getMe").get("result", {}).get("username"))
    new = 0
    while True:  # every waiting update, a hundred at a time
        res = api("getUpdates", offset=state["offset"], timeout=0, limit=100,
                  allowed_updates='["channel_post","edited_channel_post"]').get("result", [])
        if not res:
            break
        for u in res:
            state["offset"] = u["update_id"] + 1
            edited = "edited_channel_post" in u
            post = u.get("channel_post") or u.get("edited_channel_post") or {}
            if (post.get("chat") or {}).get("username", "").lower() != CHANNEL:
                continue
            if any(k in post for k in ("audio", "voice", "video", "video_note")):
                continue
            doc = post.get("document") or {}
            if str(doc.get("mime_type", "")).startswith(("audio/", "video/")):
                continue
            words = (post.get("text") or post.get("caption") or "").strip()
            if not words:
                continue
            row = {"id": post["message_id"], "text": words,
                   "date": time.strftime("%Y-%m-%d", time.gmtime(post.get("date", 0)))}
            if row["id"] in have:
                if edited:  # the sheikh corrected his post: keep his last wording
                    posts = [row if p["id"] == row["id"] else p for p in posts]
                continue
            have.add(row["id"])
            posts.append(row)
            new += 1
    posts.sort(key=lambda p: -p["id"])
    ALL.write_text(json.dumps(posts, ensure_ascii=False, indent=1), "utf-8")
    POSTS.write_text(json.dumps([p for p in posts if wanted(p["text"])], ensure_ascii=False, indent=1), "utf-8")
    STATE.write_text(json.dumps(state), "utf-8")
    print("new posts:", new, "kept in all:", len(posts))


try:
    main()
except Exception as ex:
    print("posts fetch failed:", ex)
