"""Public BEU feeds to one versioned notice list. No student data."""
from concurrent.futures import ThreadPoolExecutor
from notice_sources import URLS, IST, update, parse_public
import hashlib
import html
import json
import os
import re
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


def eligible(title, link):
    url = urlsplit(urljoin(ROOT, link.strip()))
    return (url.scheme == "https" and url.netloc in HOSTS
            and not re.search(r"\b(?:a\.?k\.?u|aryabhatta? knowledge university)\b", title, re.I))


def latest(rows):
    seen, result = set(), []
    for item in sorted(rows, key=lambda n: (n["date"], n["updated"], n["id"]), reverse=True):
        if item["url"] in seen or not eligible(item["title"], item["url"]):
            continue
        seen.add(item["url"])
        result.append(item)
        if len(result) == 5:
            break
    return result


def parse(source, payload):
    if source == "get-notice-board":
        return latest(notice("board-" + str(row["id"]), row["board"], row["link"],
                       row["noticedate"], row["updatedAt"])
                for row in payload if not row.get("deleted") and row.get("link")
                and row.get("noticedate") and eligible(row["board"], row["link"]))
    items = []
    for row in payload["data"]:
        if source == "get-notice":
            parser = Links()
            parser.feed(row["notice"])
            links = parser.links
        else:
            links = [(row["alertstitle"], row["alertsurl"])]
        for index, (title, href) in enumerate(links):
            if not href or not eligible(title, href):
                continue
            items.append(notice(f"{source}-{row['id']}-{index}", title, href,
                                row["updatedAt"][:10], row["updatedAt"]))
    return latest(items)


def merge(old, rows, stamp):
    if not rows:
        raise ValueError("Empty feed")
    previous = {n["id"]: n for n in old.get("items", [])}
    board_urls = {n["url"] for n in previous.values() if n["id"].startswith("board-")}
    merged = previous.copy()
    addresses = set()
    version = old.get("version", 0) + 1
    for item in rows:
        key = item["id"]
        if not key.startswith("board-") and (item["url"] in addresses or item["url"] in board_urls):
            continue
        addresses.add(item["url"])
        before = previous.get(key)
        if before and before["revision"] == item["revision"]:
            continue
        merged[key] = dict(item, revised=bool(before), version=version)
    items = latest(merged.values())
    if not items:
        raise ValueError("No eligible notices")
    if items == old.get("items"):
        return old, []
    changes = [item for item in items if item["version"] == version]
    return dict(version=version if changes else old["version"], published=stamp,
                items=items), changes if previous else []


def fetch(source, attempts):
    url = ROOT + "v1/notice/" + source
    for attempt in range(3):
        try:
            if not crawl_allowed(datetime.now(timezone.utc)):
                raise RuntimeError("BEU quiet hours")
            attempts[0] += 1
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


def check_extended(source):
    entries = []
    attempts = 0
    for url in URLS[source]:
        if not crawl_allowed(datetime.now(timezone.utc)):
            break
        try:
            attempts += 1
            req = Request(url, headers={"User-Agent": "NotesNav-Notices/1.0"})
            with urlopen(req, timeout=18) as res:
                if urlsplit(res.url).netloc != urlsplit(url).netloc:
                    raise ValueError("Unexpected source redirect")
                entries.extend(parse_public(source, url, res.read(4000000)))
        except Exception as exc:
            print(f"::warning::{source} unavailable ({type(exc).__name__}), retaining saved notices")
            return [], attempts
    return entries, attempts


def refresh():
    now = datetime.now(IST)
    if not crawl_allowed(now):
        print("Notice quiet hours (23:00–08:00 IST)")
        return
    stamp = now.isoformat(timespec="seconds")
    old = json.loads(FILE.read_text()) if FILE.exists() else {}
    feeds = dict(old.get("sources", {}))
    health = dict(old.get("health", {}))
    outgoing = {}
    rows = []
    attempts = [0]
    failures = []
    for source in ("get-notice-board", "get-notice", "get-alerts"):
        try:
            rows.extend(fetch(source, attempts))
        except Exception as exc:
            print(f"::warning::{source} unavailable ({type(exc).__name__})")
            failures.append(source)
    data = {k: v for k, v in old.items() if k not in ("health", "sources")}
    if rows:
        data, changes = merge(data, rows, stamp)
        if changes:
            outgoing["beu"] = changes[0]
    if not data:
        raise ValueError("Missing BEU baseline")
    # Only publish telemetry alongside changes or a status transition.
    def record(key, ok, count, changed):
        last = health.get(key, {})
        if last.get("ok") != ok or changed:
            health[key] = dict(ok=ok, checked=stamp, requests=count,
                               lastSuccess=stamp if ok else last.get("lastSuccess"))
        print(f"{key}: {'ok' if ok else 'degraded'}, {count} requests")
    record("beu", not failures, attempts[0], data.get("items") != old.get("items"))
    if os.environ.get("EXTENDED", "true") == "true":
        with ThreadPoolExecutor(max_workers=4) as pool:
            for key, (entries, count) in zip(URLS, pool.map(check_extended, URLS)):
                before = feeds.get(key, {})
                if entries:
                    feeds[key], changed = update(before, entries, stamp)
                    if changed:
                        outgoing[key] = changed[0]
                record(key, bool(entries), count, before != feeds.get(key, {}))
    if not crawl_allowed(datetime.now(IST)):
        return
    data.update(sources=feeds, health=health)
    if data != old:
        FILE.parent.mkdir(parents=True, exist_ok=True)
        FILE.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")
    if os.environ.get("RUNNER_TEMP"):
        (Path(os.environ["RUNNER_TEMP"]) / "notice-alerts.json").write_text(json.dumps(outgoing))
    print(f"{len(outgoing)} sources have new alerts")


def push():
    alerts = json.loads((Path(os.environ["RUNNER_TEMP"]) / "notice-alerts.json").read_text())
    if not alerts:
        return
    from google.oauth2 import service_account
    from google.auth.transport.requests import AuthorizedSession
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["BEU_FCM_SERVICE_ACCOUNT"]),
        scopes=["https://www.googleapis.com/auth/firebase.messaging"])
    session = AuthorizedSession(creds)
    failures = []
    for key, item in alerts.items():
        message = {"topic": key + "_notices", "android": {"priority": "high", "ttl": "86400s"},
                   "data": {"source": key, "version": str(item["version"]),
                            "title": item["title"][:180], "id": item["id"]}}
        try:
            session.post(f"https://fcm.googleapis.com/v1/projects/{creds.project_id}/messages:send",
                         json={"message": message}, timeout=25).raise_for_status()
        except Exception:
            failures.append(key)
    if failures:
        raise RuntimeError("Push failed for " + ", ".join(failures))


if __name__ == "__main__":
    import sys
    push() if sys.argv[1:] == ["push"] else refresh()
