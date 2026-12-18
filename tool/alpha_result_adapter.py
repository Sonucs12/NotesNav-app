"""Alpha Result discovery and opt-in publisher-authorized public PDF feed.

Never infer PDF addresses from subject codes, execute scripts, or use a login.
"""
import json
import os
import re
import urllib.parse as u
import xml.etree.ElementTree as ET

HOST = "www.alpharesult.in"
ROOT = "https://" + HOST + "/pyq/download"
ROUTE = re.compile(r"/pyq/download/([0-9]{1,8})/sem-([1-8])/?$")
MAX_FEED = 6 * 1024 * 1024
BRANCH_NAMES = {
    "civil": "Civil Engineering", "mechanical": "Mechanical Engineering",
    "electrical": "Electrical Engineering", "ece": "Electronics and Communication Engineering",
    "cse": "Computer Science and Engineering", "eee": "Electrical and Electronics Engineering",
}


def public_url(value, base=ROOT):
    if not isinstance(value, str) or len(value) > 1500:
        return None
    try:
        parsed = u.urlsplit(u.urljoin(base, value))
        host = parsed.hostname or ""
        if (parsed.scheme != "https" or parsed.username or parsed.password
                or parsed.port not in (None, 443)
                or not re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)+", host)
                or host.endswith((".local", ".internal", ".test", ".localhost"))
                or not re.search("[a-z]", host.split(".")[-1])):
            return None
        return u.urlunsplit(("https", parsed.netloc, parsed.path, parsed.query, ""))
    except ValueError:
        return None


def semester_route(value):
    url = public_url(value)
    if not url:
        return None
    parts = u.urlsplit(url)
    match = ROUTE.fullmatch(parts.path)
    if parts.hostname not in (HOST, "alpharesult.in") or parts.query or not match:
        return None
    return ROOT + "/" + match[1] + "/sem-" + match[2], match[1], int(match[2])


def sitemap_entries(body):
    if len(body) > MAX_FEED or b"<!DOCTYPE" in body.upper() or b"<!ENTITY" in body.upper():
        return [], []
    try:
        root = ET.fromstring(body)
    except ET.ParseError:
        return [], []
    tag = root.tag.rsplit("}", 1)[-1]
    if tag not in ("urlset", "sitemapindex"):
        return [], []
    links = [el.text.strip() for el in root.iter() if el.tag.rsplit("}", 1)[-1] == "loc" and el.text]
    if tag == "urlset":
        return [route for url in links if (route := semester_route(url))], []
    children = []
    for link in links:
        url = public_url(link)
        if not url:
            continue
        parsed = u.urlsplit(url)
        if parsed.hostname == HOST and not parsed.query and parsed.path.endswith(".xml"):
            children.append(url)
    return [], children[:10]


def discover_routes(source, fetcher, links_parser, max_page):
    routes = {}
    if fetcher.permitted(ROOT):
        try:
            body, content_type = fetcher.request(ROOT, max_page)
            if len(body) <= max_page and "html" in content_type.lower():
                parser = links_parser()
                parser.feed(body.decode("utf-8", "replace"))
                for href, _ in parser.links:
                    route = semester_route(href)
                    if route:
                        routes[route[0]] = route
        except (OSError, ValueError):
            pass
    queue = ["https://" + HOST + "/sitemap.xml"]
    seen = set()
    while queue and len(seen) < 6:
        url = queue.pop(0)
        if url in seen:
            continue
        seen.add(url)
        try:
            if not fetcher.permitted(url):
                continue
            body, _ = fetcher.request(url, MAX_FEED)
            entries, children = sitemap_entries(body)
            routes.update({entry[0]: entry for entry in entries})
            queue.extend(children)
        except (OSError, ValueError):
            continue
    rows = {}
    for url, code, sem in routes.values():
        branch = source.get("branches", {}).get(code, "")
        name = BRANCH_NAMES.get(branch, "Branch " + code)
        rows[url] = dict(title=f"BEU {name} semester {sem} question paper collection",
            url=url, sourceUrl=ROOT, publisher="Alpha Result", official=False,
            type="pyq", format="page",
            tags=f"beu btech alpha result alpharesult {branch} branchcode{code} semester{sem}")
    return rows


def feed_rows(data, approved_hosts):
    """A publisher-approved v1 export. Explicit fields, no synthesized PDF links."""
    if not isinstance(data, dict) or data.get("version") != 1 or not isinstance(data.get("papers"), list):
        return {}
    rows = {}
    for paper in data["papers"][:6000]:
        if not isinstance(paper, dict) or paper.get("public") is not True:
            continue
        subject = paper.get("subject")
        code = paper.get("subjectCode")
        branch = paper.get("branch")
        sem = paper.get("semester")
        year = paper.get("year")
        exam = paper.get("examType", "")
        route = semester_route(paper.get("sourceUrl"))
        pdf = public_url(paper.get("pdfUrl"))
        if (not isinstance(subject, str) or not subject.strip() or len(subject) > 180
                or not isinstance(code, str) or not re.fullmatch(r"[A-Za-z0-9-]{1,32}", code)
                or not isinstance(branch, str) or not branch.strip() or len(branch) > 100
                or type(sem) is not int or not 1 <= sem <= 8
                or type(year) is not int or not 1900 <= year <= 2100
                or not isinstance(exam, str) or len(exam) > 50
                or not route or route[2] != sem or not pdf):
            continue
        parsed = u.urlsplit(pdf)
        if parsed.hostname not in approved_hosts or parsed.query or not parsed.path.lower().endswith(".pdf"):
            continue
        # The publisher supplies the subject name and code for each individual
        # paper. A changed code is a new record, not a guessed replacement.
        subject = " ".join(subject.split())
        branch = " ".join(branch.split())
        exam = " ".join(exam.split())
        title = f"{subject} — {year}" + (f" ({exam})" if exam else "")
        row = dict(title=title, url=pdf, sourceUrl=route[0], publisher="Alpha Result",
            official=False, type="pyq", format="pdf",
            tags=f"beu btech alpha result alpharesult {branch} branchcode{route[1]} semester{sem} {code} {year} {subject} {exam}".strip())
        previous = rows.get(pdf)
        if previous and previous["title"] == title:
            row["tags"] = " ".join(dict.fromkeys((previous["tags"] + " " + row["tags"]).split()))
        rows[pdf] = row
    return rows


def refresh(source, fetcher, links_parser, max_page):
    pages = discover_routes(source, fetcher, links_parser, max_page)
    feed_url = public_url(os.environ.get("ALPHA_RESULT_PUBLIC_FEED", ""))
    if not feed_url or not os.environ.get("ALPHA_RESULT_PUBLIC_FEED", "").strip():
        print("Alpha Result: public route discovery only; publisher feed not configured", flush=True)
        return pages, None
    parsed = u.urlsplit(feed_url)
    if parsed.hostname != HOST or parsed.query or not parsed.path.endswith(".json"):
        print("Alpha Result: rejected feed URL", flush=True)
        return pages, None
    approved = {HOST, "alpharesult.in"}
    approved.update(h.strip().lower() for h in os.environ.get("ALPHA_RESULT_PDF_HOSTS", "").split(",")
        if re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)+", h.strip().lower()))
    try:
        if not fetcher.permitted(feed_url):
            return pages, None
        body, content_type = fetcher.request(feed_url, MAX_FEED)
        if len(body) > MAX_FEED or "json" not in content_type.lower():
            return pages, None
        data = json.loads(body)
        if not isinstance(data, dict) or data.get("version") != 1 or not isinstance(data.get("papers"), list):
            return pages, None
        papers = feed_rows(data, approved)
        # Never persist a link disallowed by the file host's robots rules.
        papers = {url: row for url, row in papers.items() if fetcher.permitted(url)}
        print("Alpha Result: publisher feed supplied", len(papers), "PDF links", flush=True)
        return pages, papers
    except (OSError, ValueError):
        return pages, None
