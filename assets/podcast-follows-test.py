import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

script, schema = sys.argv[1:]
served = "https://podcasts.example/"
feeds = {"old": "https://a.example/old"}
sync = {"enabled": True, "syncSubscribed": True, "status": {"state": "idle"}}
posts = []


class MinusPod(BaseHTTPRequestHandler):
    def answer(self, code, body):
        self.send_response(code)
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

    def do_GET(self):
        assert self.headers["Authorization"] == "Bearer t"
        if self.path == "/settings/gpodder":
            return self.answer(200, sync)
        self.answer(200, {"feeds": [
            {"slug": s, "sourceUrl": u, "feedUrl": f"{served}{s}?key=k", "feedType": "subscribed"}
            for s, u in feeds.items()]})

    def do_POST(self):
        url = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["sourceUrl"]
        posts.append(url)
        if "broken" in url:
            return self.answer(400, {"error": "no feed"})
        if "unresolved" in url:
            return self.answer(400, {"error": "Could not resolve the host name in the feed URL"})
        if "flaky" in url:
            return self.answer(500, {"error": "later"})
        slug = url.rsplit("/", 1)[1]
        feeds[slug] = url
        self.answer(201, {"slug": slug})

    def do_DELETE(self):
        del feeds[self.path.rsplit("/", 1)[1]]
        self.answer(200, {})

    def log_message(self, *_):
        pass


server = HTTPServer(("127.0.0.1", 0), MinusPod)
threading.Thread(target=server.serve_forever, daemon=True).start()
directory = Path(tempfile.mkdtemp())
(directory / "minuspod-token").write_text("t\n")
state = directory / "follows.json"
state.touch()
db = sqlite3.connect(directory / "data.sqlite")
db.executescript(Path(schema).read_text())
db.execute("INSERT INTO users (id, name, password) VALUES (1, 'u', '')")
clock = int(time.time())


def change(url, deleted=0):
    global clock
    clock += 1
    db.execute(
        "INSERT INTO subscriptions (user, url, changed, deleted) VALUES (1, ?, ?, ?) "
        "ON CONFLICT (user, url) DO UPDATE SET changed = excluded.changed, deleted = excluded.deleted",
        (url, clock, deleted))
    db.commit()


def run(code=0):
    result = subprocess.run([sys.executable, script], env={
        **os.environ,
        "MINUSPOD_API": f"http://127.0.0.1:{server.server_port}",
        "MINUSPOD_FEEDS": served,
        "OPODSYNC_DATABASE": str(directory / "data.sqlite"),
        "FOLLOWS_STATE": str(state),
        "CREDENTIALS_DIRECTORY": str(directory)})
    assert result.returncode == code


change("https://a.example/before")
change(f"{served}old?key=k")
run()
run()
assert posts == [], "shows followed before the baseline are left alone"

change("https://a.example/new")
change("https://a.example/broken")
run()
run()
assert posts == ["https://a.example/new", "https://a.example/broken"], "a refused feed is not retried"

change("https://a.example/new", deleted=1)
change(f"{served}new?key=k")
run()
assert set(feeds) == {"old", "new"}, "MinusPod replacing the original is not an unfollow"

change(f"{served}new?key=k", deleted=1)
sync["syncSubscribed"] = False
run()
assert "new" in feeds, "MinusPod withdrawing its own feeds deletes nothing"
sync["syncSubscribed"] = True
run()
assert "new" in feeds, "nor does switching the sync back on"

change(f"{served}new?key=k")
change(f"{served}new?key=k", deleted=1)
sync["status"]["state"] = "pending"
run()
assert "new" in feeds, "an unfollow waits for a running sync"
sync["status"]["state"] = "idle"
run()
assert set(feeds) == {"old"}, "an unfollow deletes the feed"

change("https://a.example/flaky")
change("https://a.example/after")
run(code=1)
assert feeds.pop("after"), "a failing feed does not hold up the next one"
handled = json.loads(state.read_text())
handled["failing"]["https://a.example/flaky"] -= 90000
state.write_text(json.dumps(handled))
run()
posts.clear()
run()
assert posts == [], "a feed failing for a day is given up"

for n in range(5):
    change(f"https://a.example/bulk{n}")
run()
assert len(feeds) == 4, "adds stay under MinusPod's rate limit"
run()
assert len(feeds) == 6, "the rest follow on the next run"

for n in range(4):
    change(f"https://a.example/flaky{n}")
change("https://a.example/behind")
run(code=1)
run(code=1)
assert "behind" in feeds, "failing feeds do not use up every add"
posts.clear()
run(code=1)
run(code=1)
assert len(set(posts)) == 4, "failing feeds take turns"

change("https://a.example/unresolved")
run(code=1)
assert "https://a.example/unresolved" in json.loads(state.read_text())["failing"], "a DNS failure is retried"
