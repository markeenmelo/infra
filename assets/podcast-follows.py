import json
import os
import sqlite3
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ADDS_PER_RUN = 3
RETRY_SECONDS = 24 * 60 * 60

api = os.environ["MINUSPOD_API"]
served = os.environ["MINUSPOD_FEEDS"]
database = os.environ["OPODSYNC_DATABASE"]
state_file = Path(os.environ["FOLLOWS_STATE"])
token = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "minuspod-token").read_text().strip()


def call(method, path, body=None):
    request = urllib.request.Request(
        api + path,
        method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=120) as response:
        return json.loads(response.read() or "null")


def save(state):
    new = state_file.with_suffix(".new")
    new.write_text(json.dumps(state))
    new.replace(state_file)


connection = sqlite3.connect(f"file:{database}?mode=ro", uri=True, timeout=30)
rows = connection.execute("SELECT url, changed, deleted FROM subscriptions ORDER BY changed").fetchall()
connection.close()

text = state_file.read_text()
if not text:
    save({url: [changed, deleted] for url, changed, deleted in rows})
    print(f"baseline: {len(rows)} existing subscriptions left alone")
    sys.exit()

state = json.loads(text)
pending = [row for row in rows if state.get(row[0]) != [row[1], row[2]]]
tried = list(state.get("failing", {}))
pending.sort(key=lambda row: tried.index(row[0]) if row[0] in tried else -1)
if not pending:
    sys.exit()

feeds = call("GET", "/feeds")["feeds"]
sources = {feed["sourceUrl"] for feed in feeds}
slugs = {feed["feedUrl"]: feed["slug"] for feed in feeds if feed["feedType"] == "subscribed"}
sync = call("GET", "/settings/gpodder")
settled = sync["enabled"] and sync["syncSubscribed"] and sync["status"]["state"] == "idle"

adds = 0
failed = False
failing = state.setdefault("failing", {})
for url, changed, deleted in pending:
    request = None
    if url.startswith(served):
        if deleted and url in slugs and sync["syncSubscribed"]:
            if not settled:
                continue
            request = ("DELETE", f"/feeds/{slugs[url]}")
    elif not deleted and url not in sources:
        if adds == ADDS_PER_RUN:
            continue
        adds += 1
        request = ("POST", "/feeds", {"sourceUrl": url})
    if request:
        try:
            call(*request)
            print(f"{request[0]} {url.partition('?')[0]}")
        except OSError as error:
            detail = error.read().decode() if isinstance(error, urllib.error.HTTPError) else ""
            refused = isinstance(error, urllib.error.HTTPError) and error.code in (400, 404, 409) and "Could not resolve" not in detail
            print(f"{request[0]} {url.partition('?')[0]} failed: {error} {detail}", file=sys.stderr)
            since = failing.pop(url, time.time())
            if not refused and time.time() - since < RETRY_SECONDS:
                failing[url] = since
                save(state)
                failed = True
                continue
    failing.pop(url, None)
    state[url] = [changed, deleted]
    save(state)
sys.exit(failed)
