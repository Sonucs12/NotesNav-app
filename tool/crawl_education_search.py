"""Index public educational links. No search API or PDF hosting."""
import collections
import datetime as dt
import html.parser
import json
import pathlib
import re
import time
import urllib.error
import urllib.parse as u
import urllib.request as req
import urllib.robotparser as robots

ROOT = pathlib.Path(__file__).resolve().parents[1]
INDEX = ROOT / "assets/education_search/index.json"
SOURCES = ROOT / "tool/education_search_sources.json"
AGENT = "NotesNavResourceIndex/1.0 (+https://github.com/Sonucs12/NotesNav-app)"
MAX_ITEMS = 1800
MAX_PAGE = 1024 * 1024
MAX_INDEX = 2 * 1024 * 1024


def clean(text):
    return " ".join(text.split())[:300]


def canonical(base, href):
    try:
        raw = u.urlsplit(u.urljoin(base, href.strip()))
        if raw.scheme != "https" or raw.username or raw.password or raw.port not in (None, 443):
            return None
        return u.urlunsplit((raw.scheme, raw.netloc, u.quote(raw.path, safe="/%:@!$&'()*+,;=-._~"), raw.query, ""))
    except ValueError:
        return None


def allowed(source, url):
    if not url:
        return False
    a, b = u.urlsplit(source["url"]), u.urlsplit(url)
    return a.hostname == b.hostname and any(
        b.path == p or b.path.startswith(p.rstrip("/") + "/") for p in source["paths"]
    )


class Links(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.links = []
        self.href = None
        self.parts = []
        self.title = []
        self.in_title = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "a":
            self.href = attrs.get("href")
            self.parts = [attrs.get("title") or ""]
        elif tag in ("iframe", "embed", "object"):
            href = attrs.get("src") or attrs.get("data")
            if href:
                self.links.append((href, attrs.get("title") or ""))
        elif tag == "title":
            self.in_title = True

    def handle_data(self, data):
        if self.href:
            self.parts.append(data)
        if self.in_title:
            self.title.append(data)

    def handle_endtag(self, tag):
        if tag == "a" and self.href:
            self.links.append((self.href, clean(" ".join(self.parts))))
            self.href = None
        if tag == "title":
            self.in_title = False


class NoRedirect(req.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Fetcher:
    def __init__(self):
        self.opener = req.build_opener(NoRedirect())
        self.rules = {}
        self.last = {}
        self.deadline = time.monotonic() + 420

    def request(self, url, limit):
        if time.monotonic() > self.deadline:
            raise TimeoutError("crawl budget exhausted")
        host = u.urlsplit(url).hostname
        delay = max(1.2, self.rules.get(host, (None, 0))[1])
        wait = delay - (time.monotonic() - self.last.get(host, 0))
        if wait > 0:
            time.sleep(wait)
        self.last[host] = time.monotonic()
        headers = {"User-Agent": AGENT, "Accept-Encoding": "identity"}
        with self.opener.open(req.Request(url, headers=headers), timeout=12) as response:
            return response.read(limit + 1), response.headers.get("Content-Type", "")

    def permitted(self, url):
        host = u.urlsplit(url).hostname
        if host not in self.rules:
            rule = robots.RobotFileParser()
            try:
                body, _ = self.request("https://" + host + "/robots.txt", MAX_PAGE)
                if len(body) > MAX_PAGE:
                    raise ValueError("oversized robots")
                rule.parse(body.decode("utf-8", "replace").splitlines())
                self.rules[host] = (rule, rule.crawl_delay(AGENT) or rule.crawl_delay("*") or 0)
            except urllib.error.HTTPError as exc:
                self.rules[host] = (True if exc.code in (404, 410) else False, 0)
            except (OSError, ValueError):
                self.rules[host] = (False, 0)
        rule, _ = self.rules[host]
        return rule if isinstance(rule, bool) else rule.can_fetch(AGENT, url)


def title_for(url, text):
    filename = u.unquote(u.urlsplit(url).path.rsplit("/", 1)[-1])
    filename = re.sub(r"\.(pdf|html?)$", "", filename, flags=re.I)
    filename = clean(re.sub(r"[_-]+", " ", filename))
    text = clean(text)
    if not text or text.lower() in {"download", "click here", "pdf", "view", "open", "download pdf"}:
        return filename
    return text if filename.lower() in text.lower() else clean(text + " — " + filename)


def resource(source, url, parent, title, fmt):
    tags = source["tags"]
    if "akubihar.com" in u.urlsplit(url).hostname and "/papers/" in url:
        tags = "aku beu archive btech"
    path = u.unquote(u.urlsplit(url).path)
    match = re.search(r"/S0?([1-8])/", path, re.I)
    if match:
        tags += " semester" + match[1]
    return dict(title=clean(title), url=url, sourceUrl=parent, publisher=source["publisher"],
                official=source["official"], type=source["type"], format=fmt,
                tags=tags, checkedAt=dt.date.today().isoformat())


def crawl(source, fetcher, existing):
    queue = collections.deque([(source["url"], source["url"], "")])
    for item in existing.values():
        if allowed(source, item["url"]) and item["url"] != source["url"]:
            queue.append((item["url"], item["sourceUrl"], item["title"]))
    visited = set()
    found = {}
    pending = []
    # Spend each run on a bounded set of pages, rotating discovered links.
    budget = 30
    while queue and budget and time.monotonic() < fetcher.deadline:
        url, parent, hint = queue.popleft()
        if url in visited or not allowed(source, url):
            continue
        visited.add(url)
        if not fetcher.permitted(url):
            continue
        budget -= 1
        try:
            pdf = u.urlsplit(url).path.lower().endswith(".pdf")
            if pdf:
                row = resource(source, url, parent, title_for(url, hint), "pdf")
                row.pop("checkedAt", None)
                found[url] = row
                continue
            body, content_type = fetcher.request(url, MAX_PAGE)
            if content_type.split(";", 1)[0].strip().lower() == "application/pdf":
                found[url] = resource(source, url, parent, title_for(url, hint), "pdf")
                continue
            if len(body) > MAX_PAGE or "html" not in content_type.lower():
                continue
            parser = Links()
            parser.feed(body.decode("utf-8", "replace"))
            if url != source["url"]:
                found[url] = resource(source, url, parent, title_for(url, hint or "".join(parser.title)), "page")
            for href, text in parser.links:
                link = canonical(url, href)
                if not allowed(source, link) or link in visited:
                    continue
                if u.urlsplit(link).query:
                    continue
                suffix = pathlib.PurePosixPath(u.urlsplit(link).path).suffix.lower()
                if suffix not in ("", ".pdf", ".html", ".htm"):
                    continue
                pending.append((link, url, text))
            # Prefer unindexed documents. Keep breadth and cap each page.
            pending = sorted(set(pending), key=lambda x: (x[0] in existing, not x[0].lower().endswith(".pdf"), x[0]))
            queue.extendleft(reversed(pending[:250]))
            pending.clear()
        except urllib.error.HTTPError as exc:
            if exc.code in (404, 410):
                existing.pop(url, None)
        except (OSError, ValueError, UnicodeError):
            continue
    return found


def main():
    data = json.loads(INDEX.read_text(encoding="utf-8"))
    existing = {item["url"]: item for item in data["resources"]}
    fetcher = Fetcher()
    for source in json.loads(SOURCES.read_text(encoding="utf-8")):
        found = crawl(source, fetcher, existing)
        print(source["publisher"], len(found), "resources checked")
        existing.update(found)
    # Preserve useful prior entries on transient source failures.
    rows = sorted(existing.values(), key=lambda row: (not row["official"], row["format"] != "pdf", row["title"], row["url"]))[:MAX_ITEMS]
    output = json.dumps({"version": 1, "resources": rows}, ensure_ascii=False, indent=2) + "\n"
    if not rows or len(output.encode("utf-8")) > MAX_INDEX:
        raise RuntimeError("Refusing invalid index")
    INDEX.write_text(output, encoding="utf-8")
    print("Indexed", len(rows), "resources")


if __name__ == "__main__":
    main()
