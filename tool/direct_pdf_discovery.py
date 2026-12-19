"""Bounded anonymous PDF resolution for approved educational source scopes."""
import re
import urllib.error
import urllib.parse as u

DENIED = re.compile(r"(?:^|[/_.-])(?:login|signin|sign-in|signup|register|checkout|purchase|payment|premium|locked|private|restricted|paid|cart|account|admin)(?:[/_.-]|$)", re.I)
BAD_LABEL = re.compile(r"₹|\b(?:premium|locked|paid|purchase|private|restricted|sample|preview|excerpt|errata|solutions?)\b", re.I)
DOWNLOAD = re.compile(r"\b(?:download|pdf)\b", re.I)
KEYS = {"id", "file", "filename", "format", "type", "download", "attachment_id", "paper", "document", "doc", "export"}

def safe_url(url):
    try:
        p = u.urlsplit(url)
        if (p.scheme != "https" or p.username or p.password or p.port not in (None, 443)
                or not p.hostname or not re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)+", p.hostname)
                or not re.search(r"[a-z]", p.hostname.split(".")[-1])
                or p.hostname.endswith((".local", ".internal", ".localhost", ".test"))
                or DENIED.search(u.unquote(p.path))
                or any(part in (".", "..") for part in u.unquote(p.path).split("/"))):
            return False
        q = u.parse_qs(p.query, keep_blank_values=True)
        return all(k in KEYS and len(v) == 1 and re.fullmatch(r"[A-Za-z0-9_. -]{1,150}", v[0])
                   and ".." not in v[0] for k, v in q.items())
    except (TypeError, ValueError, AttributeError):
        return False

def candidate(page, href, label, canonical, allowed):
    if BAD_LABEL.search(label or ""):
        return None
    url = canonical(page, href)
    if not url:
        return None
    p = u.urlsplit(url)
    # PDF.js viewer: only resolve a visibly linked file, within the source scope.
    if p.path.lower().endswith("/viewer.html"):
        values = u.parse_qs(p.query)
        files = values.get("file", [])
        if len(files) != 1:
            return None
        url = canonical(url, files[0])
        if not url:
            return None
        p = u.urlsplit(url)
    if not safe_url(url) or not allowed(url):
        return None
    if p.path.lower().endswith(".pdf") or DOWNLOAD.search(label or "") or DOWNLOAD.search(p.path):
        return url
    if any(v.lower() == "pdf" for v in u.parse_qs(p.query).get("format", []) + u.parse_qs(p.query).get("type", [])):
        return url
    return None

def verify(url, fetcher, canonical, allowed):
    """Return (state, final_url); read at most 8 bytes, never a complete PDF.
    'unknown' preserves previous discoveries on transient failure or crawl denial.
    """
    current = url
    seen = set()
    for _ in range(4):
        if current in seen or not safe_url(current) or not allowed(current):
            return "unknown", None
        seen.add(current)
        if not fetcher.permitted(current):
            return "unknown", None
        try:
            body, kind = fetcher.request(current, 7, extra_headers={"Range": "bytes=0-7"})
            if body.startswith(b"%PDF-") and kind.split(";")[0].strip().lower() in (
                    "application/pdf", "application/octet-stream", "binary/octet-stream"):
                return "pdf", current
            return "not_pdf", None
        except urllib.error.HTTPError as exc:
            if exc.code in (404, 410):
                return "gone", None
            if exc.code not in (301, 302, 303, 307, 308):
                return "unknown", None
            current = canonical(current, exc.headers.get("Location", ""))
            if not current:
                return "unknown", None
        except (OSError, ValueError):
            return "unknown", None
    return "unknown", None
