"""Public Classroom subject notes; only publish independently verified PDF links."""
import re
import urllib.parse as u
from collections import deque
from crawl_education_search import canonical, title_for
from direct_pdf_discovery import candidate, safe_url, BAD_LABEL, DENIED

MAX_PAGES = 6
# Exact public card titles visible in the supplied classroom screenshots.
SUBJECTS = ("Artificial Intelligence", "Linear Algebra & Optimization",
            "Artificial Neural Networks", "Software Engineering")
NOTES_BUTTON = re.compile(r"^(?:Open\s+Notes|Notes\s*[·•]\s*p\.?\s*\d+)\s*$", re.I)
AI_ROUTE = "https://classroom.abhishekinfo.com/#subject-ai"
CLASSROOM_TAGS = "beu btech cse aiml semester5 classroom abhishekinfo notes verifiedpdf"

def note_row(source, page, target, title):
    return dict(title=title, url=target, sourceUrl=page,
        publisher=source["publisher"], official=False, type="notes",
        format="pdf", tags=CLASSROOM_TAGS)

def pdf_name(url, label, subject=""):
    if NOTES_BUTTON.fullmatch(label):
        filename = u.unquote(u.urlsplit(url).path.rsplit("/", 1)[-1])
        if filename.lower().endswith(".pdf"):
            filename = re.sub(r"[_-]+", " ", filename[:-4]).strip()
            if filename and not re.fullmatch(r"(?:notes|pdf|file|download|\d+)", filename, re.I):
                return filename[:300]
        return (subject + " Notes") if subject else ""
    return title_for(url, label)[:300]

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

def candidates(source, page, links, subject=""):
    pdfs, routes = {}, []
    for item in links:
        href = item.get("href") or ""
        label = " ".join(str(item.get("label") or "").split())[:300]
        if not href or BAD_LABEL.search(label):
            continue
        target = candidate(page, href, 'download' if NOTES_BUTTON.fullmatch(label) else label,
                           canonical, lambda url: same_host(source, url))
        if target and safe_url(target):
            name = pdf_name(target, label, subject)
            if name and not re.fullmatch(r"(?:download|pdf|view|open|notes|document)", name, re.I):
                pdfs[target] = note_row(source, page if u.urlsplit(page).fragment.startswith("subject-") else source["url"], target, name)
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

def publish(session, rows, known_urls, found):
    for target, row in rows.items():
        if target in known_urls or target in found:
            continue
        if session.validate_pdf(target):
            found[target] = row

def capture_notes_button(session, source, button, subject):
    """Observe only public GET requests made by a visible Notes control.
    Abort candidate downloads before the full file is transferred.
    """
    from playwright.sync_api import Error
    captured = {}
    page = session.page.url
    original_pages = set(session.context.pages)
    def observe(request):
        if request.method != "GET":
            return False
        url = canonical(session.page.url, request.url)
        if not url or not same_host(source, url) or not safe_url(url):
            return False
        p = u.urlsplit(url)
        if not (p.path.lower().endswith(".pdf") or
                re.search(r"(?:^|/)(?:download|pdf)(?:[./_-]|$)", p.path, re.I) or
                (request.is_navigation_request() and p.path not in ("", "/"))):
            return False
        title = pdf_name(url, "Notes · p.1", subject)
        if title:
            captured[url] = note_row(source, page, url, title)
        return True
    session.capture_request = observe
    try:
        try:
            session.action(lambda: button.click(timeout=3000))
        except Error:
            if not captured:
                raise
        session.guard_page()
    finally:
        session.capture_request = None
        for page in session.context.pages:
            if page not in original_pages:
                page.close()
    return captured

def run(session, source, known_urls, found):
    session.start()
    # A user-reviewed subject route may be rendered only after JS navigation.
    # Try the actual Open Notes download control before the generic subject crawl.
    if same_host(source, AI_ROUTE):
        session.action(lambda: session.page.goto(AI_ROUTE, wait_until="domcontentloaded", timeout=15000))
        session.guard_page()
        if u.urlsplit(session.page.url).fragment == "subject-ai":
            links = session.page.locator("a[href]").evaluate_all(LINKS_JS)
            links = [item for item in links if NOTES_BUTTON.fullmatch(" ".join(item.get("label", "").split()))]
            pdfs, _ = candidates(source, session.page.url, links, "Artificial Intelligence")
            publish(session, pdfs, known_urls, found)
            if not any(url in known_urls or url in found for url in pdfs):
                controls = session.page.get_by_text(NOTES_BUTTON)
                for i in range(min(3, controls.count())):
                    control = controls.nth(i)
                    if not control.is_visible():
                        continue
                    rows = capture_notes_button(session, source, control, "Artificial Intelligence")
                    publish(session, rows, known_urls, found)
                    if any(url in known_urls or url in found for url in rows):
                        break
        session.action(lambda: session.page.goto(source["url"], wait_until="domcontentloaded", timeout=15000))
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
        publish(session, pdfs, known_urls, found)
        queue.extend(route for route in routes if route not in visited)

    # The rendered classroom may use JS click handlers instead of anchor links.
    # Reopen the known public subject list and follow only unique visible cards.
    for subject in SUBJECTS:
        session.action(lambda: session.page.goto(source["url"], wait_until="domcontentloaded", timeout=15000))
        card = session.page.get_by_text(subject, exact=True)
        if card.count() != 1 or not card.is_visible():
            continue
        session.action(lambda: card.click(timeout=3000))
        if not same_host(source, session.page.url):
            break
        # Require the actual unit Notes controls before using this subject label.
        controls = session.page.get_by_text(NOTES_BUTTON)
        if not controls.count():
            continue
        links = session.page.locator("a[href]").evaluate_all(LINKS_JS)
        pdfs, _ = candidates(source, session.page.url, links, subject)
        publish(session, pdfs, known_urls, found)
        if pdfs:
            continue
        # The screenshot shows page offsets into a subject PDF. Probe the first
        # two visible Notes controls, never the unrelated Find Lectures links.
        for i in range(min(2, controls.count())):
            control = controls.nth(i)
            if not control.is_visible():
                continue
            rows = capture_notes_button(session, source, control, subject)
            publish(session, rows, known_urls, found)
            if rows:
                break
        visited.add("card:" + subject)
    return len(visited)
