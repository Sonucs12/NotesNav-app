"""Index public educational links. No search API or PDF hosting."""
import collections
import concurrent.futures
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
import alpha_result_adapter
import crawl_policy as policy
import public_resource_adapter as public_resources
import college_paper_adapter as college_papers
import direct_pdf_discovery as direct_pdf

ROOT = pathlib.Path(__file__).resolve().parents[1]
INDEX = ROOT / "assets/education_search/index.json"
SOURCES = ROOT / "tool/education_search_sources.json"
STATE = ROOT / "tool/education_crawl_state.json"
PUBLIC_SOURCES = ROOT / "tool/public_resource_sources.json"
AGENT = "NotesNavResourceIndex/1.0 (+https://github.com/Sonucs12/NotesNav-app)"
MAX_ITEMS = 30000
MAX_PAGE = 2 * 1024 * 1024
MAX_INDEX = 24 * 1024 * 1024
PAGE_BUDGET = 100
# Separate budgets keep scheduled jobs bounded without shrinking the index.
CATALOG_SECONDS = 75
HTTP_SECONDS = 150
PUBLIC_SECONDS = 45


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
    if source.get("generalNotes") and re.search(
            r"(?:^|/)(?:login|sign-in|signup|register|checkout|payment|purchase|buy|premium|paid|shop|admin|account|cart|download)(?:[./_-]|$)",
            b.path, re.I):
        return False
    if source.get("pageOnly") and b.path.lower().endswith(".pdf"):
        return False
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
        self.heading = None
        self.heading_parts = []
        self.semester = ""
        self.subject = ""
        self.study_links = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag in ("h2", "h3"):
            self.heading = tag
            self.heading_parts = []
        if tag == "a":
            self.href = attrs.get("href")
            self.parts = [attrs.get("title") or attrs.get("aria-label") or ""]
            if "download" in attrs:
                self.parts.append("Download")
        elif tag in ("iframe", "embed", "object", "button"):
            href = attrs.get("src") or attrs.get("data") or attrs.get("data-href") or attrs.get("data-url")
            if href:
                self.links.append((href, attrs.get("title") or attrs.get("aria-label") or
                    ("PDF" if attrs.get("type") == "application/pdf" else "")))
        elif tag == "title":
            self.in_title = True

    def handle_data(self, data):
        if self.href:
            self.parts.append(data)
        if self.in_title:
            self.title.append(data)
        if self.heading:
            self.heading_parts.append(data)

    def handle_endtag(self, tag):
        if tag == "a" and self.href:
            label = clean(" ".join(self.parts))
            self.links.append((self.href, label))
            self.study_links.append((self.href, label, self.semester, self.subject))
            self.href = None
        if tag == self.heading:
            text = clean(" ".join(self.heading_parts))
            if tag == "h2":
                match = re.search(r"\b([1-8])(?:st|nd|rd|th)?\s*semester\b", text, re.I)
                self.semester = "semester" + match[1] if match else ""
                self.subject = ""
            elif tag == "h3":
                self.subject = text
            self.heading = None
        if tag == "title":
            self.in_title = False


class NoRedirect(req.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Fetcher:
    def __init__(self, deadline=None, state=None):
        self.opener = req.build_opener(NoRedirect())
        self.rules = {}
        self.last = {}
        self.deadline = deadline if deadline is not None else time.monotonic() + 420
        self.blocked = set()
        self.state = state if state is not None else {"version": 1, "sources": {}, "pages": {}, "hosts": {}}
        self.errors = 0
        self.successes = 0
        self.incomplete = False

    def request_page(self, url, limit):
        return self.request(url, limit, conditional=True)

    def request(self, url, limit, conditional=False, extra_headers=None):
        if time.monotonic() > self.deadline:
            raise TimeoutError("crawl budget exhausted")
        host = u.urlsplit(url).hostname
        if host in self.blocked or policy.blocked_until(self.state, host) > time.time():
            raise OSError('Source temporarily unavailable')
        delay = max(1.2, self.rules.get(host, (None, 0))[1])
        wait = delay - (time.monotonic() - self.last.get(host, 0))
        if wait > 0:
            time.sleep(wait)
        self.last[host] = time.monotonic()
        headers = {"User-Agent": AGENT, "Accept-Encoding": "identity"}
        if conditional:
            headers.update(policy.page_headers(self.state, url))
        if extra_headers:
            headers.update(extra_headers)
        try:
            with self.opener.open(req.Request(url, headers=headers), timeout=12) as response:
                body = response.read(limit + 1)
                content_type = response.headers.get("Content-Type", "")
                self.successes += 1
                if conditional and len(body) <= limit and "html" in content_type.lower():
                    policy.checked_page(self.state, url, response.headers, time.time())
                return body, content_type
        except urllib.error.HTTPError as exc:
            if conditional and exc.code == 304:
                self.successes += 1
                policy.checked_page(self.state, url, exc.headers, time.time(), unchanged=True)
                raise policy.NotModified(url) from None
            if exc.code in (403, 429):
                self.blocked.add(host)
                policy.block(self.state, host, exc.code, exc.headers.get("Retry-After"), time.time())
            if exc.code not in (301, 302, 303, 307, 308, 404, 410):
                self.errors += 1
            raise
        except OSError:
            self.errors += 1
            raise

    def permitted(self, url):
        host = u.urlsplit(url).hostname
        if host in self.blocked or policy.blocked_until(self.state, host) > time.time():
            return False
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


def study_resource(source, page, href, label, semester, subject):
    # Index only visible document links; do not resolve purchase links.
    if not re.match(r"^(PDF|PYQ)\s", label, re.I) or re.search(r"₹|\b(?:premium|locked|purchase)\b", label, re.I):
        return None
    link = canonical(page, href)
    if not link:
        return None
    parsed = u.urlsplit(link)
    if parsed.hostname == "drive.google.com":
        match = re.fullmatch(r"/file/d/([A-Za-z0-9_-]+)/view/?", parsed.path)
        if not match:
            return None
        link = "https://drive.google.com/uc?export=download&id=" + match[1]
    elif not (parsed.hostname == "res.cloudinary.com"
              and parsed.path.startswith("/dyyagvui1/")
              and parsed.path.lower().endswith(".pdf")
              and "/upload/" in parsed.path and not parsed.query):
        return None
    title = clean(re.sub(r"^(PDF|PYQ)\s+", "", label, flags=re.I))
    if not title:
        return None
    return dict(title=title, url=link, sourceUrl=page, publisher=source["publisher"],
                official=False, type="pyq" if label.upper().startswith("PYQ ") else "notes",
                format="pdf", tags=clean(" ".join([source["tags"], semester, subject])))


def resource(source, url, parent, title, fmt):
    tags = source["tags"]
    if "akubihar.com" in u.urlsplit(url).hostname and "/papers/" in url:
        tags = "aku beu archive btech"
        branch = re.search(r"/btech-(ee|eee|ece|ec|ce|me|cs|cse)-", url, re.I)
        branches = {"ee":"electrical","eee":"eee electrical","ece":"ece","ec":"ece","ce":"civil","me":"mechanical","cs":"cse","cse":"cse"}
        if branch:
            tags += " " + branches[branch[1].lower()]
        if re.search(r"electrical[-_ ]+machines?", url, re.I):
            tags += " electrical eee"
    path = u.unquote(u.urlsplit(url).path)
    if source.get("branches"):
        match = re.search(r"/pyq/download/(\d+)/sem-([1-8])(?:/|$)", path)
        if not match:
            match = re.search(r"/pyq/download/(\d+)/sem-([1-8])(?:/|$)", u.urlsplit(parent).path)
        if match and match[1] in source["branches"]:
            tags += " " + source["branches"][match[1]] + " semester" + match[2]
    if source["type"] == "syllabus" and "beu" in tags and re.search(r"/Group [AB]/", path, re.I):
        tags += " semester1 semester2 firstyear"
    if "akubihar.com" in u.urlsplit(url).hostname and re.search(r"\b(?:cse|cs)\b|(?:105|051)\d{3}", title, re.I):
        tags += " cse"
    if "gate" in tags:
        year = re.search(r"/(?:download/)?(20\d{2})(?:/|$)", path)
        if year:
            tags += " " + year[1]
        code = pathlib.PurePosixPath(path).stem.upper()
        if re.match(r"CS(?:\d|_|-|$)", code):
            tags += " cse"
        if re.match(r"GA(?:\d|_|-|$)", code):
            tags += " aptitude"
    match = re.search(r"/S0?([1-8])/", path, re.I)
    if match:
        tags += " semester" + match[1]
    if source.get("pyqDeck"):
        match = re.match(r"/sem([1-8])/", u.urlsplit(parent).path)
        if match:
            tags += " semester" + match[1]
    return dict(title=clean(title), url=url, sourceUrl=parent, publisher=source["publisher"],
                official=source["official"], type=source["type"], format=fmt,
                tags=tags, checkedAt=dt.date.today().isoformat())


def deck_title(url):
    parts = u.urlsplit(url)
    match = re.fullmatch(r"/sem([1-8])/(?:sem\1[_-])?([a-zA-Z0-9_-]+)(?:/(20\d{2}))?/?", parts.path)
    if parts.query or not match:
        return None
    semester, slug, year = match.groups()
    subject = re.sub(r"[_-]+", " ", slug).strip().title()
    if not subject:
        return None
    return f"{subject} – BEU Semester {semester} PYQ" + (f" {year}" if year else "")


def crawl(source, fetcher, existing, drive_candidates=None):
    root = source["url"]
    # Revisit oldest listing pages first; already known PDFs need no requests.
    queue = collections.deque([(root, source.get("sourceUrl", root), source.get("title", ""))])
    old_pages = [item for item in existing.values()
                 if item["format"] == "page" and item["url"] != root
                 and item["type"] == source["type"] and allowed(source, item["url"])]
    page_state = getattr(fetcher, "state", {}).get("pages", {})
    prior = getattr(fetcher, "state", {}).get("sources", {}).get(policy.source_key(source), {})
    now = time.time()
    page_interval = policy.interval(source, False, prior.get("unchanged", 0))
    def page_due(url):
        last = page_state.get(url, {}).get("lastChecked", 0)
        return (last // policy.DAY) * policy.DAY + page_interval <= now
    old_pages = [item for item in old_pages if page_due(item["url"])]
    old_pages.sort(key=lambda item: (page_state.get(item["url"], {}).get("lastChecked", 0),
        item.get("checkedAt", ""), item["url"]))
    queue.extend((item["url"], item["sourceUrl"], item["title"]) for item in old_pages)
    queued = {row[0] for row in queue}
    visited, found = set(), {}
    budget = min(PAGE_BUDGET, 20 if prior.get("unchanged", 0) >= 2 else 40) if prior else PAGE_BUDGET
    if source.get("pyqDeck"):
        budget = min(budget, 16)
    if source.get("generalNotes"):
        budget = min(budget, 8)
    # Separate small probe budget: ordinary direct links and page crawling remain fast.
    probes = 6
    probed = set()

    def save_pdf(url, parent, hint):
        if not fetcher.permitted(url):
            return
        prior = existing.get(url)
        if prior and prior["format"] == "pdf":
            return
        row = resource(source, url, parent, hint if url == root and source.get("title") else title_for(url, hint), "pdf")
        row.pop("checkedAt", None)
        found[url] = row

    while queue and budget and time.monotonic() < fetcher.deadline:
        url, parent, hint = queue.popleft()
        if url in visited or not allowed(source, url):
            continue
        visited.add(url)
        if not fetcher.permitted(url):
            continue
        if u.urlsplit(url).path.lower().endswith(".pdf"):
            save_pdf(url, parent, hint)
            continue
        budget -= 1
        try:
            body, content_type = getattr(fetcher, "request_page", fetcher.request)(url, MAX_PAGE)
            if content_type.split(";", 1)[0].strip().lower() == "application/pdf":
                if body.startswith(b"%PDF-") and not source.get("pageOnly"):
                    row = resource(source, url, parent, title_for(url, hint), "pdf")
                    row["tags"] += " verifiedpdf"
                    found[url] = row
                continue
            if len(body) > MAX_PAGE or "html" not in content_type.lower():
                continue
            text = body.decode("utf-8", "replace")
            if source.get("collegePapers"):
                rows = college_papers.extract(source, text, canonical, allowed, resource)
                found.update({link: row for link, row in rows.items() if fetcher.permitted(link)})
                if source.get("title"):
                    found[url] = resource(source, url, url, source["title"], "page")
                continue
            if source.get("archiveOnly") and not source.get("resolveBook"):
                if source.get("title"):
                    found[url] = resource(source, url, url, source["title"], "page")
                continue
            parser = Links()
            parser.feed(text)
            if source.get("pyqDeck"):
                # Only index public subject and year links. Ignore module filters,
                # external searches, question text and answers.
                title = deck_title(url)
                if title:
                    found[url] = resource(source, url, url, title, "page")
                for href, label in parser.links[:2000]:
                    link = canonical(url, href)
                    if not allowed(source, link):
                        continue
                    name = deck_title(link)
                    if name:
                        if link in queued or not page_due(link) or not fetcher.permitted(link):
                            continue
                        queued.add(link)
                        queue.append((link, link, name))
                        if link not in existing:
                            row = resource(source, link, link, name, "page")
                            row.pop("checkedAt", None)
                            found[link] = row
                        continue
                    if not title or not probes:
                        continue
                    permit = lambda target: allowed(source, target)
                    target = direct_pdf.candidate(url, href, label, canonical, permit)
                    if not target or target in probed:
                        continue
                    probes -= 1
                    probed.add(target)
                    status, final = direct_pdf.verify(target, fetcher, canonical, permit)
                    if status == "pdf":
                        row = resource(source, final, url, title, "pdf")
                        row["tags"] += " verifiedpdf"
                        found[final] = row
                    elif status in ("gone", "not_pdf") and existing.get(target, {}).get("publisher") == source["publisher"]:
                        existing.pop(target, None)
                continue
            if source.get("resolveBook"):
                found[root] = resource(source, root, root, source["title"], "page")
                # A reviewed single-book page may expose multiple editions or samples.
                # Only the configured full-book download paths are eligible.
                for href, label in parser.links:
                    target = direct_pdf.candidate(url, href, label, canonical,
                        lambda link: allowed(source, link) and u.urlsplit(link).path in source["resolveBook"])
                    if not target or probes <= 0 or target in probed:
                        continue
                    probes -= 1
                    probed.add(target)
                    status, final = direct_pdf.verify(target, fetcher, canonical,
                        lambda link: allowed(source, link) and u.urlsplit(link).path in source["resolveBook"])
                    if status == "pdf":
                        row = resource(source, final, root, source["title"], "pdf")
                        row["tags"] += " verifiedpdf" if "verifiedpdf" not in row["tags"].split() else ""
                        found[final] = row
                    elif status in ("gone", "not_pdf"):
                        old = existing.get(target, {})
                        if "verifiedpdf" in old.get("tags", "").split() and old.get("sourceUrl") == root:
                            existing.pop(target, None)
                continue
            if source.get("study"):
                for href, label, semester, subject in parser.study_links:
                    row = study_resource(source, url, href, label, semester, subject)
                    if row:
                        found[row["url"]] = row
                continue
            if url != root or source.get("title"):
                title = source["title"] if url == root and source.get("title") else title_for(url, hint or "".join(parser.title))
                found[url] = resource(source, url, parent, title, "page")
            fresh = []
            for href, label in parser.links[:10000]:
                link = canonical(url, href)
                if drive_candidates is not None and link and len(drive_candidates) < 100:
                    row = public_resources.candidate(source, url, link, label, hint)
                    if row:
                        drive_candidates.append(row)
                if not source.get("pageOnly") and probes > 0:
                    target = direct_pdf.candidate(url, href, label, canonical,
                        lambda candidate: allowed(source, candidate))
                    # Existing .pdf paths remain on the normal discovery path.
                    if target and (target != link or not u.urlsplit(target).path.lower().endswith(".pdf") or u.urlsplit(target).query) and target not in probed:
                        probed.add(target)
                        old = existing.get(target, {})
                        if "verifiedpdf" in old.get("tags", "").split():
                            try:
                                checked = dt.date.fromisoformat(old.get("checkedAt", ""))
                                if (dt.date.today() - checked).days < 15:
                                    continue
                            except ValueError:
                                pass
                        probes -= 1
                        status, final = direct_pdf.verify(target, fetcher, canonical,
                            lambda candidate: allowed(source, candidate))
                        if status == "pdf":
                            row = resource(source, final, url, title_for(final, label if label and not re.fullmatch(r"(?:download|view|open|pdf|click here)(?: pdf)?", label, re.I) else hint or source.get("title", "")), "pdf")
                            row["tags"] += " verifiedpdf"
                            found[final] = row
                            continue
                        if status in ("gone", "not_pdf") and "verifiedpdf" in old.get("tags", "").split():
                            existing.pop(target, None)
                            found.pop(target, None)
                if not allowed(source, link) or link in visited:
                    continue
                if source.get("branches") and re.search(r"/sem-/?$", u.urlsplit(link).path):
                    continue
                suffix = pathlib.PurePosixPath(u.urlsplit(link).path).suffix.lower()
                if u.urlsplit(link).query:
                    continue
                if suffix == ".pdf":
                    if direct_pdf.BAD_LABEL.search(label) or not direct_pdf.safe_url(link):
                        continue
                    generic = not label or label.lower() in {"download", "pdf", "view", "open", "click here", "download pdf"}
                    save_pdf(link, url, hint if generic and hint and url != root else label)
                elif (suffix in ("", ".html", ".htm") or
                      (source.get("pageOnly") and suffix == ".php")) and link not in queued and page_due(link):
                    queued.add(link)
                    title = title_for(link, label)
                    fresh.append((link, url, title))
                    # Keep the frontier across runs, without claiming it was fetched.
                    if link not in existing and link not in found and not source.get("generalNotes"):
                        row = resource(source, link, url, title, "page")
                        row.pop("checkedAt", None)
                        found[link] = row
            queue.extendleft(reversed(fresh))
        except policy.NotModified:
            # Existing indexed links and frontier remain intact on HTTP 304.
            continue
        except urllib.error.HTTPError as exc:
            if exc.code in (404, 410):
                existing.pop(url, None)
                found.pop(url, None)
                page_state.pop(url, None)
            if exc.code in (403, 429):
                break
        except (OSError, ValueError, UnicodeError):
            continue
    if hasattr(fetcher, "incomplete"):
        fetcher.incomplete = bool(queue and (not budget or time.monotonic() >= fetcher.deadline))
    return found



OTL_BASE = "https://open.umn.edu/opentextbooks"
OTL_SUBJECTS = (
    "engineering", "civil", "mechanical", "electrical",
    "computer-science-information-systems", "databases", "programming-languages",
    "mathematics", "algebra", "calculus", "statistics", "physics", "chemistry",
)
OTL_LICENSES = {"Attribution", "Attribution-ShareAlike", "Attribution-NoDerivs",
    "Attribution-NonCommercial", "Attribution-NonCommercial-ShareAlike",
    "Attribution-NonCommercial-NoDerivs", "No Rights Reserved",
    "Free Documentation License (GNU)"}


def public_book_url(value):
    if not isinstance(value, str) or len(value) > 1500:
        return None
    link = canonical(OTL_BASE, value)
    if not link:
        return None
    host = u.urlsplit(link).hostname or ""
    if not re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)+", host) or not re.search(r"[a-z]", host.split(".")[-1]):
        return None
    if host.endswith((".local", ".internal", ".localhost", ".test")):
        return None
    return link


def catalog_book_rows(record):
    if not isinstance(record, dict) or record.get("language") != "eng" or record.get("license") not in OTL_LICENSES:
        return []
    title = clean(str(record.get("title") or ""))
    page = public_book_url(record.get("url"))
    if not title or not page or not page.startswith(OTL_BASE + "/textbooks/"):
        return []
    authors = [clean(" ".join(str(c.get(k) or "") for k in ("first_name", "middle_name", "last_name")))
        for c in record.get("contributors", []) if isinstance(c, dict)]
    subjects = [clean(str(c.get("name") or "")) for c in record.get("subjects", []) if isinstance(c, dict)]
    publishers = [clean(str(c.get("name") or "")) for c in record.get("publishers", []) if isinstance(c, dict)]
    # Use real metadata only; no guessed university semester or affiliation.
    display = clean(title + (" — " + ", ".join(a for a in authors[:3] if a) if any(authors) else ""))
    tags = clean(" ".join([title, *authors, *subjects, str(record.get("isbn13") or ""), str(record.get("isbn10") or "")])) + " verifiedbook"
    row = dict(title=display, sourceUrl=page, publisher=(publishers[0] if publishers and publishers[0] else "Open Textbook Library"),
        official=False, type="book", tags=tags)
    rows = [dict(row, url=page, format="page")]
    for fmt in record.get("formats", []):
        if not isinstance(fmt, dict) or fmt.get("type") != "PDF":
            continue
        price = fmt.get("price")
        if isinstance(price, dict) and price.get("cents", 0) != 0:
            continue
        url = public_book_url(fmt.get("url"))
        if not url:
            continue
        parsed = u.urlsplit(url)
        direct = parsed.path.lower().endswith(".pdf") or (
            parsed.path.endswith("/open/download") and
            u.parse_qs(parsed.query).get("type", [""])[0] in ("pdf", "print_pdf", "digital_pdf"))
        if direct:
            rows.append(dict(row, url=url, format="pdf"))
            break
    return rows


def import_open_textbooks(existing, deadline, state):
    fetcher = Fetcher(deadline, state)
    found = {}
    subjects = sorted(OTL_SUBJECTS, key=lambda subject: state['sources'].get(
        'book|' + OTL_BASE + '/subjects/' + subject + '.json', {}).get('lastCrawled', 0))
    for subject in subjects:
        if time.monotonic() >= deadline:
            break
        base = OTL_BASE + "/subjects/" + subject + ".json"
        source = {'url': base, 'type': 'book'}
        if not policy.due(state, source, time.time()):
            continue
        prior = state['sources'].get(policy.source_key(source), {})
        url = prior.get('cursor') or base
        before = dict(found)
        errors = fetcher.errors
        failed = False
        for _ in range(35):
            if not url or time.monotonic() >= deadline:
                break
            try:
                if not fetcher.permitted(url):
                    failed = True
                    break
                body, _ = fetcher.request(url, 12 * 1024 * 1024)
                data = json.loads(body)
                for record in data.get("data", []):
                    for row in catalog_book_rows(record):
                        found[row["url"]] = row
                # Follow only the documented next page of this same public feed.
                next_url = data.get("links", {}).get("next")
                parsed = u.urlsplit(next_url or "")
                url = next_url if (parsed.scheme == "https" and parsed.netloc == "open.umn.edu"
                    and parsed.path == u.urlsplit(base).path and
                    re.fullmatch(r"page=\d+", parsed.query)) else None
            except (OSError, ValueError, TypeError, AttributeError):
                failed = True
                break
        changed = any(existing.get(k) != v and before.get(k) != v for k, v in found.items())
        policy.finish_source(state, source, time.time(), changed=changed,
            failed=failed or fetcher.errors > errors, incomplete=bool(url))
        if url and not failed:
            state['sources'][policy.source_key(source)]['cursor'] = url
    existing.update(found)
    print("Open Textbook Library:", len(found), "catalogue and direct PDF entries", flush=True)
    return found


def main():
    data = json.loads(INDEX.read_text(encoding="utf-8"))
    existing = {item["url"]: item for item in data["resources"]}
    state = policy.read_state(STATE)
    groups = collections.defaultdict(list)
    now = time.time()
    for source in json.loads(SOURCES.read_text(encoding="utf-8")):
        if policy.due(state, source, now):
            groups[u.urlsplit(source["url"]).hostname].append(source)
    # Separate bounded catalogue refresh. No per-user API requests.
    import_open_textbooks(existing, time.monotonic() + CATALOG_SECONDS, state)
    deadline = time.monotonic() + HTTP_SECONDS

    def crawl_host(sources):
        local = dict(existing)
        candidates = []
        fetcher = Fetcher(deadline, state)
        sources.sort(key=lambda source: state['sources'].get(policy.source_key(source), {}).get('lastCrawled', 0))
        for source in sources:
            if time.monotonic() >= deadline:
                break
            if not policy.due(state, source, time.time()):
                continue
            errors, successes = fetcher.errors, fetcher.successes
            fetcher.incomplete = False
            before = dict(local)
            if source["publisher"] == "Alpha Result":
                pages, papers = alpha_result_adapter.refresh(source, fetcher, Links, MAX_PAGE)
                found = pages
                # Only a successful complete publisher feed replaces prior
                # direct rows; a temporary failure leaves the index intact.
                if papers is not None:
                    for url, row in list(local.items()):
                        if row["publisher"] == "Alpha Result" and row["format"] == "pdf":
                            local.pop(url)
                    found.update(papers)
            else:
                found = crawl(source, fetcher, local, candidates)
            local.update(found)
            def stable(row):
                return {k: v for k, v in row.items() if k != 'checkedAt'}
            changed = set(before) != set(local) or any(
                url not in before or stable(before[url]) != stable(row) for url, row in found.items())
            for url, row in found.items():
                if (url in before and stable(before[url]) == stable(row) and before[url].get('checkedAt')
                        and "verifiedpdf" not in row.get("tags", "").split()):
                    local[url] = before[url]
            policy.finish_source(state, source, time.time(), changed=changed,
                failed=fetcher.errors > errors or (fetcher.successes == successes and not found and
                    not (source.get("title") and source["url"].lower().endswith(".pdf") and source["url"] in local)),
                incomplete=fetcher.incomplete)
            print(source["publisher"], len(found), "new or refreshed links", flush=True)
        return {url: row for url, row in local.items() if existing.get(url) != row}, set(existing) - set(local), candidates

    # Parallelize hosts, never simultaneous crawling within a host.
    # Oldest due host first; skipped hosts remain due for the next run.
    ordered = sorted(groups.values(), key=lambda group: min(
        state["sources"].get(policy.source_key(source), {}).get("lastCrawled", 0)
        for source in group))
    print("Due sources:", sum(map(len, ordered)), "hosts:", len(ordered), flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        results = list(pool.map(crawl_host, ordered))
    candidates = []
    for updates, removed, discovered in results:
        for url in removed:
            existing.pop(url, None)
        existing.update(updates)
        candidates.extend(discovered)
    public_resources.refresh(json.loads(PUBLIC_SOURCES.read_text(encoding='utf-8')),
        candidates, existing, Fetcher(time.monotonic() + PUBLIC_SECONDS, state))
    # Keep publisher/author catalogue entries even when the crawl reaches its cap.
    for name in ("books.json", "competitive.json"):
        catalog = json.loads((INDEX.parent / name).read_text(encoding="utf-8"))["resources"]
        for row in catalog:
            previous = existing.get(row["url"])
            if not previous or "verifiedpdf" not in previous.get("tags", "").split():
                existing[row["url"]] = row
    def indexable(row):
        if row["type"] != "book":
            return True
        title = row["title"].lower()
        path = u.urlsplit(row["url"]).path.lower()
        if re.search(r"\b(?:exams?|finals?|midterms?|quizzes?|homework|assignments?|solutions?|errata|slides?|handouts?|syllabus|question papers?|answer keys?|sample chapters?|prefaces?)\b", title):
            return False
        if re.search(r"(?:^|/)(?:exams?|homework|hw|midterms?|finals?|solutions?|slides?|assignments?)(?:[/._-]|$)", path):
            return False
        if "verifiedbook" in row["tags"].split():
            return True
        if u.urlsplit(row["url"]).hostname == "jeffe.cs.illinois.edu":
            return path in ("/teaching/algorithms/", "/teaching/algorithms/book/algorithms-jeffe.pdf")
        return not re.fullmatch(r"(?:final|all|download|view|open|index|pdf|home|chapter|lecture)(?:\s+(?:final|all|download|view|open|index|pdf|home|chapter|lecture|\d+))*", title.strip())
    rows = sorted((row for row in existing.values() if indexable(row)), key=lambda row: (
        "verifiedbook" not in row["tags"].split(), row["format"] != "pdf", not row["official"], row["title"], row["url"]))[:MAX_ITEMS]
    # Compact JSON saves bandwidth and permits substantially more documents.
    def encode(items):
        return json.dumps({"version": 1, "resources": items}, ensure_ascii=False,
                          separators=(",", ":")) + "\n"
    output = encode(rows)
    while rows and len(output.encode("utf-8")) > MAX_INDEX:
        rows = rows[:max(0, len(rows) - 100)]
        output = encode(rows)
    if not rows:
        raise RuntimeError("Refusing empty index")
    INDEX.write_text(output, encoding="utf-8")
    policy.write_state(STATE, state, time.time())
    print("Indexed", len(rows), "resources;", sum(row["format"] == "pdf" for row in rows), "PDF links")


if __name__ == "__main__":
    main()
