"""Public Classroom subject notes; only publish independently verified PDF links."""
import re
import urllib.parse as u
from collections import deque
from crawl_education_search import canonical, title_for
from direct_pdf_discovery import candidate, safe_url, BAD_LABEL, DENIED

MAX_PAGES = 6
LINKS_JS = """els => els.filter(a => a.getClientRects().length &&
    getComputedStyle(a).visibility !== 'hidden').slice(0, 500).map(a => ({
      href: a.href, label: [a.innerText, a.title, a.getAttribute('aria-label')].filter(Boolean).join(' ')
    }))"""

def same_host(source, url):
    try:
        p = u.urlsplit(url)
        return (p.scheme == "https" and p.hostname == u.urlsplit(source["url"]).hostname
                and p.port in (None,443) and not p.username and not p.password
                and not DENIED.search(u.unquote(p.path)))
    except ValueError:
        return False

def candidates(source, page, links):
    pdfs, routes = {}, []
    for item in links:
        href = item.get("href") or ""
        label = " ".join(str(item.get("label") or "").split())[:300]
        if not href or BAD_LABEL.search(label):
            continue
        target = candidate(page, href, label, canonical, lambda url: same_host(source, url))
        if target and safe_url(target):
            name = title_for(target, label)[:300]
            if name and not re.fullmatch(r"(?:download|pdf|view|open|notes|document)", name, re.I):
                pdfs[target] = dict(title=name, url=target, sourceUrl=source["url"],
                    publisher=source["publisher"], official=False, type="notes",
                    format="pdf", tags="classroom abhishekinfo notes verifiedpdf")
            continue
        try:
            p = u.urlsplit(u.urljoin(page, href))
        except ValueError:
            continue
        # Only visibly linked subject subroutes, not arbitrary actions or endpoints.
        if (same_host(source, p.geturl()) and not p.query and p.path in ("", "/")
                and re.fullmatch(r"subject(?:[/_-][a-zA-Z0-9._/-]{1,100})?", p.fragment)
                and not DENIED.search("/"+p.fragment)):
            routes.append(p.geturl())
    return pdfs, list(dict.fromkeys(routes))

def run(session, source, known_urls, found):
    session.start()
    queue = deque([source["url"]])
    visited = set()
    while queue and len(visited) < MAX_PAGES:
        url = queue.popleft()
        if url in visited:
            continue
        if visited:
            session.action(lambda: session.page.goto(url, wait_until="domcontentloaded", timeout=15000))
        session.guard_page()
        if not same_host(source, session.page.url):
            break
        if not u.urlsplit(session.page.url).fragment.startswith("subject"):
            break
        visited.add(url)
        links = session.page.locator("a[href]").evaluate_all(LINKS_JS)
        pdfs, routes = candidates(source, session.page.url, links)
        for target, row in pdfs.items():
            if target in known_urls or target in found:
                continue
            if session.validate_pdf(target):
                found[target] = row
        queue.extend(route for route in routes if route not in visited)
    return len(visited)
