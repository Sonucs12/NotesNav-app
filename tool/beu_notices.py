"""Public BEU feeds to one versioned notice list. No student data."""
import hashlib
import html
import json
import os
import time
from datetime import datetime, timedelta, timezone
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, urljoin, urlsplit
from urllib.request import Request, urlopen

ROOT = "https://beu-bih.ac.in/backend/"
FILE = Path("assets/beu/notices.json")
HOSTS = {"beu-bih.ac.in", "www.beu-bih.ac.in", "results.beup.ac.in"}


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []
        self.href = None
        self.title = []

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            self.href = dict(attrs).get("href")
            self.title = []

    def handle_data(self, data):
        if self.href:
            self.title.append(data)

    def handle_endtag(self, tag):
        if tag == "a" and self.href:
            self.links.append((" ".join(self.title), self.href))
            self.href = None


def notice(key, title, link, date, updated):
    title = " ".join(html.unescape(title).split())
    parsed = urlsplit(urljoin(ROOT, link.strip()))
    if (parsed.scheme != "https" or parsed.netloc not in HOSTS or not title
            or not link.strip() or not parsed.path or "\\" in link):
        raise ValueError("Invalid BEU notice " + key)
    url = parsed._replace(path=quote(parsed.path, safe="/%")).geturl()
    content = json.dumps([title, url, date, updated], ensure_ascii=False)
    return dict(id=key, title=title, url=url, date=date, updated=updated,
                revision=hashlib.sha256(content.encode()).hexdigest()[:20])


def parse(source, payload):
    if source == "get-notice-board":
        return [notice("board-" + str(row["id"]), row["board"], row["link"],
                       row["noticedate"], row["updatedAt"])
                for row in payload if not row.get("deleted")]
    items = []
    for row in payload["data"]:
        if source == "get-notice":
            parser = Links()
            parser.feed(row["notice"])
            links = parser.links
        else:
            links = [(row["alertstitle"], row["alertsurl"])]
        for index, (title, href) in enumerate(links):
            items.append(notice(f"{source}-{row['id']}-{index}", title, href,
                                row["updatedAt"][:10], row["updatedAt"]))
    return items


def merge(old, rows, stamp):
    if not rows:
        raise ValueError("Empty feed")
    previous = {n["id"]: n for n in old.get("items", [])}
    board_urls = {n["url"] for n in previous.values() if n["id"].startswith("board-")}
    merged = previous.copy()
    addresses = set()
    changes = []
    for item in rows:
        key = item["id"]
        if not key.startswith("board-") and (item["url"] in addresses or item["url"] in board_urls):
            continue
        addresses.add(item["url"])
        before = previous.get(key)
        if before and before["revision"] == item["revision"]:
            continue
        entry = dict(item, revised=bool(before), version=old.get("version", 0) + 1)
        merged[key] = entry
        changes.append(entry)
    if not changes:
        return old, []
    items = sorted(merged.values(), key=lambda n: (n["version"], n["updated"], n["id"]), reverse=True)
    return dict(version=old.get("version", 0) + 1, published=stamp, items=items), changes if previous else []


def fetch(source):
    url = ROOT + "v1/notice/" + source
    for attempt in range(3):
        try:
            if not crawl_allowed(datetime.now(timezone.utc)):
                raise RuntimeError("BEU quiet hours")
            req = Request(url, headers={"Accept": "application/json", "User-Agent": "NotesNav-BEU/1.0"})
            with urlopen(req, timeout=18) as res:
                if urlsplit(res.url).netloc not in HOSTS:
                    raise ValueError("Unexpected redirect")
                rows = parse(source, json.loads(res.read(4000000)))
                if not rows:
                    raise ValueError("Empty notice list")
                return rows
        except Exception:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)


def crawl_allowed(now):
    return 8 <= now.astimezone(timezone(timedelta(hours=5, minutes=30))).hour < 23


def refresh():
    if not crawl_allowed(datetime.now(timezone.utc)):
        print("BEU quiet hours (23:00–08:00 IST)")
        return
    old = json.loads(FILE.read_text()) if FILE.exists() else {}
    rows = []
    failures = []
    for source in ("get-notice-board", "get-notice", "get-alerts"):
        try:
            rows.extend(fetch(source))
        except Exception as exc:
            print(f"::warning::{source} unavailable ({type(exc).__name__}), keeping prior notices")
            failures.append(source)
    if not crawl_allowed(datetime.now(timezone.utc)):
        return
    data, changes = merge(old, rows, datetime.now(timezone.utc).isoformat())
    if data != old:
        FILE.parent.mkdir(parents=True, exist_ok=True)
        FILE.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"{len(data['items'])} notices, {len(changes)} changes")
    if "get-notice-board" in failures and data == old:
        raise RuntimeError("BEU board unavailable")


def push():
    from google.oauth2 import service_account
    from google.auth.transport.requests import AuthorizedSession
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["BEU_FCM_SERVICE_ACCOUNT"]),
        scopes=["https://www.googleapis.com/auth/firebase.messaging"])
    data = json.loads(FILE.read_text())
    newest = data["items"][0]
    message = {"topic": "beu_notices", "android": {"priority": "high", "ttl": "86400s"},
               "data": {"source": "beu", "version": str(data["version"]),
                        "title": newest["title"][:180], "id": newest["id"]}}
    response = AuthorizedSession(creds).post(
        f"https://fcm.googleapis.com/v1/projects/{creds.project_id}/messages:send",
        json={"message": message}, timeout=25)
    response.raise_for_status()


if __name__ == "__main__":
    import sys
    push() if sys.argv[1:] == ["push"] else refresh()
