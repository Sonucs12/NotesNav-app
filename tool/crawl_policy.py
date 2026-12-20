"""Persistent, transparent crawl scheduling and HTTP revalidation."""
import datetime as dt
import email.utils
import json
import re
import time
import urllib.parse as u

DAY = 86400
MAX_PAGES = 8000

class NotModified(Exception):
    pass

def read_state(path):
    try:
        state = json.loads(path.read_text(encoding="utf-8"))
        if state.get("version") == 1 and all(isinstance(state.get(k), dict)
            for k in ("sources", "pages", "hosts")):
            return state
    except (OSError, ValueError, AttributeError):
        pass
    return {"version": 1, "sources": {}, "pages": {}, "hosts": {}}

def source_key(source):
    return source["type"] + "|" + source["url"]

def fingerprint(source):
    return json.dumps(source, sort_keys=True, separators=(",", ":"))

def due(state, source, now):
    host = u.urlsplit(source["url"]).hostname
    if blocked_until(state, host) > now:
        return False
    prior = state["sources"].get(source_key(source), {})
    return prior.get("config") != fingerprint(source) or prior.get("nextCrawl", 0) <= now

def blocked_until(state, host):
    return state["hosts"].get(host, {}).get("until", 0)

def retry_after(value, now):
    try:
        return max(0, int(value))
    except (TypeError, ValueError):
        try:
            return max(0, email.utils.parsedate_to_datetime(value).timestamp() - now)
        except (TypeError, ValueError, OverflowError, AttributeError):
            return 0

def block(state, host, status, header, now):
    # Do not retry forbidden sites automatically for at least a week.
    # Always respect longer server-supplied Retry-After values.
    wait = max(7 * DAY if status == 403 else DAY, retry_after(header, now))
    state["hosts"][host] = {"status": status, "until": max(now + wait, blocked_until(state, host))}

def interval(source, changed, unchanged):
    kind = source["type"]
    streak = max(0, unchanged)
    if kind == "notes" and source.get("generalNotes"):
        return 15 * DAY
    if kind == "book":
        return 30 * DAY
    if kind == "syllabus":
        return 7 * DAY
    if kind == "pyq":
        # Explicit historical papers and archive-only pages change infrequently.
        years = [int(y) for y in re.findall(r"\b20\d{2}\b", source.get("tags", ""))]
        year = dt.datetime.now(dt.timezone.utc).year
        if source.get("archiveOnly") or (years and max(years) <= year - 2):
            return (7 if changed else min(15, 7 + 2 * streak)) * DAY
    if kind in ("pyq", "notes"):
        # Keep newly changed sources fast; stable catalogues back off gradually.
        return (1 if changed else min(7, 2 ** min(3, max(0, streak - 1)))) * DAY
    return DAY

def finish_source(state, source, now, *, changed, failed=False, incomplete=False):
    key = source_key(source)
    prior = state["sources"].get(key, {})
    unchanged = 0 if changed else prior.get("unchanged", 0) + (not failed and not incomplete)
    failures = prior.get("failureCount", 0) + 1 if failed else 0
    host = u.urlsplit(source["url"]).hostname
    delay = min(7, 2 ** min(failures - 1, 3)) * DAY if failed else (
        DAY if incomplete else interval(source, changed, unchanged))
    state["sources"][key] = {
        "config": fingerprint(source), "lastCrawled": now,
        # Align normal refreshes to calendar days, so a daily 07:00 job
        # does not miss tomorrow just because today finished at 07:05.
        "nextCrawl": max((now // DAY) * DAY + delay, blocked_until(state, host)),
        "lastChanged": now if changed else prior.get("lastChanged", 0),
        "failureCount": failures, "unchanged": unchanged,
    }

def page_headers(state, url):
    page = state["pages"].get(url, {})
    headers = {}
    if page.get("etag"):
        headers["If-None-Match"] = page["etag"]
    if page.get("lastModified"):
        headers["If-Modified-Since"] = page["lastModified"]
    return headers

def checked_page(state, url, headers, now, *, unchanged=False):
    old = state["pages"].get(url, {}) if unchanged else {}
    state["pages"][url] = {
        "lastChecked": now,
        "etag": headers.get("ETag", old.get("etag", ""))[:512],
        "lastModified": headers.get("Last-Modified", old.get("lastModified", ""))[:128],
    }

def write_state(path, state, now):
    state["hosts"] = {k: v for k, v in state["hosts"].items() if v["until"] > now}
    state["pages"] = dict(sorted(state["pages"].items(),
        key=lambda item: item[1].get("lastChecked", 0), reverse=True)[:MAX_PAGES])
    path.write_text(json.dumps(state, separators=(",", ":"), sort_keys=True) + "\n",
                    encoding="utf-8")
