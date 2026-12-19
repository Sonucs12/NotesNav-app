"""Resolve public PDF endpoints without downloading full documents."""
import re
import urllib.error
import urllib.parse as u

RESTRICTED = re.compile(r"(?:^|[\W_])(?:login|sign-in|signin|signup|register|checkout|payment|purchase|buy|premium|paid|private|restricted|locked|admin|account|cart|sample|preview|excerpt|errata)(?:$|[\W_])|₹", re.I)
QUERY_KEYS = {"id", "file", "filename", "document", "doc", "download", "format", "type", "page", "v"}
def safe_query(url):
    query = u.urlsplit(url).query
    if not query:
        return True
    try:
        fields = u.parse_qsl(query, keep_blank_values=True, max_num_fields=6)
        return bool(fields) and len({k for k,v in fields}) == len(fields) and all(
            k.lower() in QUERY_KEYS and len(v) <= 200 and not re.search(r"[:/\\]|\.\.", v) for k,v in fields)
    except ValueError:
        return False

def candidate(source, url, label, allowed):
    if not url or source.get("pageOnly") or not allowed(source, url):
        return False
    path = u.unquote(u.urlsplit(url).path)
    if RESTRICTED.search(path) or RESTRICTED.search(label) or not safe_query(url):
        return False
    return bool(path.lower().endswith(".pdf") or re.search(r"\b(?:pdf|download)\b", label, re.I) or
        re.search(r"(?:^|/)(?:download|pdf)(?:[./_-]|$)", path, re.I) or
        any(k.lower() in {"download", "format", "type"} and v.lower() in {"pdf", "1", "download"}
            for k,v in u.parse_qsl(u.urlsplit(url).query)))

def resolve(source, url, fetcher, allowed, canonical):
    """Return the confirmed public PDF URL; never follow out-of-scope redirects."""
    current = url
    seen = set()
    for _ in range(4):
        if (not current or current in seen or not allowed(source, current) or
            not safe_query(current) or RESTRICTED.search(u.unquote(u.urlsplit(current).path)) or
            not fetcher.permitted(current)):
            return None
        seen.add(current)
        try:
            body, kind = fetcher.request(current, 7, extra_headers={"Range": "bytes=0-7"})
            return current if body.startswith(b"%PDF-") and kind.split(";")[0].strip().lower() in (
                "application/pdf", "application/octet-stream", "binary/octet-stream") else None
        except urllib.error.HTTPError as exc:
            if exc.code not in (301, 302, 303, 307, 308):
                return None
            current = canonical(current, exc.headers.get("Location", "")) if exc.headers.get("Location") else None
        except (OSError, ValueError):
            return None
    return None
