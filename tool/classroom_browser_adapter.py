"""Public Classroom subject notes; only publish independently verified PDF links."""
import re
import urllib.parse as u
from collections import deque
from crawl_education_search import canonical, title_for
from direct_pdf_discovery import candidate, safe_url, BAD_LABEL, DENIED

MAX_PAGES = 12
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
      href: a.href || a.getAttribute('data-href') || a.getAttribute('data-route') || '', label: [a.innerText, a.title, a.getAttribute('aria-label')].filter(Boolean).join(' ')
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
        # A subject route is navigation, never a PDF even if labelled Open Notes.
        try:
            p = u.urlsplit(u.urljoin(page, href))
        except ValueError:
            continue
        if (same_host(source, p.geturl()) and not p.query and p.path in ("", "/")
                and re.fullmatch(r"subject(?:[/_-][a-zA-Z0-9._/-]{1,100})?", p.fragment)
                and not DENIED.search("/"+p.fragment)):
            routes.append(p.geturl())
            continue
        target = candidate(page, href, 'download' if NOTES_BUTTON.fullmatch(label) else label,
                           canonical, lambda url: same_host(source, url))
        if target and safe_url(target):
            name = pdf_name(target, label, subject)
            if name and not re.fullmatch(r"(?:download|pdf|view|open|notes|document)", name, re.I):
                pdfs[target] = note_row(source, page if u.urlsplit(page).fragment.startswith(("subject-", "subject/", "subject_")) else source["url"], target, name)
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

def visible_links(session):
    return session.page.locator("a[href], [data-href], [data-route]").evaluate_all(LINKS_JS)

def visible_headings(session):
    return session.page.locator("h2,h3,h4,h5,[role=heading]").evaluate_all(
        """els => els.filter(e => e.getClientRects().length &&
          getComputedStyle(e).visibility !== 'hidden').map(e => e.innerText.trim()).filter(Boolean).slice(0, 40)""")

def subject_names(headings):
    """Discover actual rendered subject headings, without guessing URL paths."""
    names = []
    for value in headings:
        name = " ".join(value.split())
        if (len(name) < 4 or len(name) > 100 or len(name.split()) > 12
                or re.search(r"^(?:subjects?\s*(?:&\s*notes)?|core subjects|program electives?|electives?|recently opened|today|timetable|labs?|lab manuals?|lectures?|syllabus|semester syllabus|academic calendar|more|notes|choose one|unit\s*\d+|class v|sem(?:ester)?\s+v)\b", name, re.I)
                or BAD_LABEL.search(name)):
            continue
        names.append(name)
    return list(dict.fromkeys([*SUBJECTS, *names]))[:12]

def collect_subject(session, source, known_urls, found, subject=""):
    page = session.page.url
    if not same_host(source, page) or not re.fullmatch(r"subject[/_-][A-Za-z0-9._/-]+", u.urlsplit(page).fragment):
        return False
    if not subject:
        titles = subject_names(visible_headings(session))
        # Only use a heading actually visible on this page for generic URLs.
        visible = visible_headings(session)
        subject = next((name for name in titles if name in visible), "")
    links = visible_links(session)
    note_links = [item for item in links if NOTES_BUTTON.fullmatch(" ".join(item.get("label", "").split()))]
    pdfs, _ = candidates(source, page, note_links, subject)
    publish(session, pdfs, known_urls, found)
    if any(url in known_urls or url in found for url in pdfs):
        return True
    # A button may trigger a download rather than expose an anchor href.
    controls = session.page.get_by_text(NOTES_BUTTON)
    for i in range(min(3, controls.count())):
        control = controls.nth(i)
        if not control.is_visible():
            continue
        rows = capture_notes_button(session, source, control, subject)
        publish(session, rows, known_urls, found)
        if any(url in known_urls or url in found for url in rows):
            return True
    return False

def run(session, source, known_urls, found):
    from playwright.sync_api import Error
    session.start()
    root = source["url"]
    visited = set()
    # Collect rendered links and subject card headings from the full catalogue.
    links = visible_links(session)
    pdfs, routes = candidates(source, session.page.url, links)
    publish(session, pdfs, known_urls, found)
    names = subject_names(visible_headings(session))
    queue = deque(dict.fromkeys([AI_ROUTE, *routes]))
    def visit(url):
        if session.page.url != url:
            session.action(lambda: session.page.goto(url, wait_until="domcontentloaded", timeout=15000))
        session.guard_page()
    while queue and len(visited) < MAX_PAGES:
        url = queue.popleft()
        if url in visited or url == root or not same_host(source, url):
            continue
        visit(url)
        visited.add(url)
        try:
            collect_subject(session, source, known_urls, found,
                "Artificial Intelligence" if url == AI_ROUTE else "")
        except Error as exc:
            print("Classroom subject could not be read:", url, str(exc)[:150])
        if same_host(source, session.page.url):
            _, more = candidates(source, session.page.url, visible_links(session))
            queue.extend(route for route in more if route not in visited and route != root)
    # Some subjects are JS-only cards without hrefs. Inspect visible card names.
    for subject in names:
        if len(visited) >= MAX_PAGES:
            break
        visit(root)
        cards = session.page.get_by_text(subject, exact=True)
        visible = [cards.nth(i) for i in range(min(cards.count(), 10)) if cards.nth(i).is_visible()]
        if len(visible) != 1:
            continue
        try:
            session.action(lambda: visible[0].click(timeout=3000))
            page = session.page.url
            if page in visited or page == root or not same_host(source, page):
                continue
            visited.add(page)
            collect_subject(session, source, known_urls, found, subject)
        except Error as exc:
            print("Classroom card could not be read:", subject, str(exc)[:150])
    return len(visited)
