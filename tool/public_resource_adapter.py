"""Discover public educational resources without credentials or PDF hosting."""
import json
import os
import drive_folder_adapter
import pathlib
import re
import time
import urllib.error
import urllib.parse as u
import crawl_policy as policy

DRIVE_HOSTS = {"drive.google.com", "drive.usercontent.google.com"}
TOKEN = re.compile(r"[A-Za-z0-9_-]{8,200}")
REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
TYPES = {"notes", "pyq", "syllabus", "book"}
BLOCKED_LABEL = re.compile(r"₹|\b(?:premium|locked|paid|purchase|private|restricted)\b", re.I)

def parsed(url):
    try:
        p = u.urlsplit(url)
        if p.scheme != "https" or p.username or p.password or p.port not in (None,443):
            return None
        return p
    except (ValueError, TypeError, AttributeError):
        return None

def drive_link(url):
    p = parsed(url)
    if not p or p.hostname not in DRIVE_HOSTS:
        return None
    q = u.parse_qs(p.query)
    match = re.fullmatch(r"/file/d/([A-Za-z0-9_-]+)/(?:view|preview)/?", p.path)
    if match and p.hostname == "drive.google.com":
        file_id = match[1]
    elif p.path in ("/uc", "/open", "/download"):
        file_id = q.get("id", [""])[0]
    else:
        return None
    key = q.get("resourcekey", [""])[0]
    if not TOKEN.fullmatch(file_id) or (key and not TOKEN.fullmatch(key)):
        return None
    # Retain public sharing keys; never retain credentials, cookies or tokens.
    if set(q) - {"id", "export", "resourcekey", "usp", "authuser"}:
        return None
    args = {"export": "download", "id": file_id}
    if key:
        args["resourcekey"] = key
    return "https://drive.google.com/uc?" + u.urlencode(args)

def drive_identity(url):
    normalized = drive_link(url)
    return u.parse_qs(u.urlsplit(normalized).query)["id"][0] if normalized else None

def clean(value):
    return " ".join(str(value or "").split())[:300]

def candidate(source, page, url, label, hint=""):
    if not source.get("generalNotes") and not source.get("publicDrive"):
        return None
    link = drive_link(url)
    if not link or BLOCKED_LABEL.search(label):
        return None
    title = clean(label)
    if not title or re.fullmatch(r"(?:download|open|view|click here|pdf)(?: pdf| notes)?", title, re.I):
        # A generic link is only meaningful on a single-subject page.
        if source.get("catalogOnly"):
            return None
        title = clean(hint or source.get("title"))
    if not title or BLOCKED_LABEL.search(title):
        return None
    return dict(title=title, url=link, sourceUrl=page,
        publisher=source["publisher"], official=False, type=source["type"],
        format="pdf", tags=clean(source["tags"] + " google drive"))

def verify_drive(row, fetcher):
    """Read only the signature of an anonymously downloadable PDF."""
    current = row["url"]
    seen = set()
    for _ in range(4):
        p = parsed(current)
        if not p or p.hostname not in DRIVE_HOSTS or current in seen:
            return False
        seen.add(current)
        if not fetcher.permitted(current):
            return False
        try:
            body, kind = fetcher.request(current, 7, extra_headers={"Range": "bytes=0-7"})
            # A login, warning, HTML preview or disabled download is not a PDF.
            return body.startswith(b"%PDF-") and kind.split(";")[0].strip().lower() in (
                "application/pdf", "application/octet-stream")
        except urllib.error.HTTPError as exc:
            if exc.code not in (301,302,303,307,308):
                return False
            target = exc.headers.get("Location", "")
            if not target:
                return False
            current = u.urljoin(current, target)
        except (OSError, ValueError):
            return False
    return False

def github_rows(config, metadata, tree):
    name = config["repository"]
    if metadata.get("private") is not False or metadata.get("full_name", "").lower() != name.lower():
        return {}
    branch = metadata.get("default_branch")
    if not isinstance(branch, str) or not branch or len(branch) > 150:
        return {}
    if tree.get("truncated") or not isinstance(tree.get("tree"), list):
        return {}
    rows = {}
    for file in tree["tree"]:
        path = file.get("path")
        size = file.get("size")
        if (file.get("type") != "blob" or file.get("mode") != "100644" or
                not isinstance(path, str) or not path.lower().endswith(".pdf") or
                not isinstance(size, int) or not 1024 <= size <= 100*1024*1024):
            continue
        parts = path.split("/")
        if any(part in ("", ".", "..") or part.startswith(".") for part in parts):
            continue
        if not any(path.startswith(prefix) for prefix in config["prefixes"]):
            continue
        if BLOCKED_LABEL.search(path):
            continue
        subject = re.sub(r"\s*\[[^\]]+\]|\s*\([^)]*\)", "", parts[0]).strip()
        file_title = re.sub(r"[_-]+", " ", pathlib.PurePosixPath(path).stem).strip()
        title = clean(subject + " — " + file_title)
        encoded = u.quote(branch, safe="") + "/" + u.quote(path, safe="/")
        url = "https://raw.githubusercontent.com/" + name + "/" + encoded
        rows[url] = dict(title=title, url=url, sourceUrl="https://github.com/" + name + "/blob/" + encoded,
            publisher=config["publisher"], official=False, type="notes", format="pdf",
            tags=clean("generalnotes github " + subject + " " + config.get("tags", "")))
        if len(rows) >= 150:
            break
    return rows

def refresh_github(config, fetcher):
    name = config.get("repository", "")
    if not REPO.fullmatch(name):
        return None
    root = "https://api.github.com/repos/" + name
    try:
        if not fetcher.permitted(root):
            return None
        body, _ = fetcher.request(root, 512*1024)
        metadata = json.loads(body)
        if metadata.get("private") is not False:
            return None
        branch = metadata.get("default_branch")
        if not isinstance(branch, str) or not branch:
            return None
        url = root + "/git/trees/" + u.quote(branch, safe="") + "?recursive=1"
        if not fetcher.permitted(url):
            return None
        body, _ = fetcher.request(url, 4*1024*1024)
        rows = github_rows(config, metadata, json.loads(body))
        if not rows:
            return None
        return {url: row for url, row in rows.items() if fetcher.permitted(url)}
    except (OSError, ValueError, AttributeError, TypeError):
        return None

def approved_submission(entry):
    # Admin-reviewed author-provided links only. Never fetch LinkedIn itself.
    if (entry.get("approved") is not True or entry.get("permission") is not True or
            entry.get("type") not in TYPES):
        return None
    title, publisher = clean(entry.get("title")), clean(entry.get("publisher"))
    url, source_url = entry.get("url"), entry.get("sourceUrl")
    p, origin = parsed(url), parsed(source_url)
    if not title or not publisher or not p or not origin or BLOCKED_LABEL.search(title):
        return None
    link = drive_link(url)
    if link:
        return dict(title=title, url=link, sourceUrl=source_url, publisher=publisher,
            official=False, type=entry["type"], format="pdf",
            tags=clean("generalnotes google drive " + entry.get("tags", "")))
    # Reviewed, explicitly downloadable educational images, not viewer tiles.
    # Never fetch images from document-sharing services or their CDN hosts.
    if (entry.get("imageAuthorized") is True and p.hostname == origin.hostname
            and entry.get("directDownload") is True and not p.query and not p.fragment
            and p.path.lower().endswith((".png", ".jpg", ".jpeg", ".webp"))
            and not re.search(r"(?:scribd|studocu|scribdassets|scdn|studycdn)", p.hostname, re.I)
            and not BLOCKED_LABEL.search(p.path)):
        return dict(title=title, url=url, sourceUrl=source_url, publisher=publisher,
            official=False, type=entry["type"], format="image",
            tags=clean(entry.get("tags", "") + " approvedimage"))
    # Only an explicitly authorized public post link, not a scraped PDF endpoint.
    if (entry.get("linkedinLinkAuthorized") is True and p.hostname in ("www.linkedin.com", "linkedin.com")
            and p.path.startswith(("/posts/", "/feed/update/")) and not p.query and not p.fragment):
        return dict(title=title, url=url, sourceUrl=url, publisher=publisher,
            official=False, type=entry["type"], format="page",
            tags=clean("generalnotes linkedin " + entry.get("tags", "")))
    return None

def verify_image(row, fetcher):
    if not fetcher.permitted(row["url"]):
        return False
    try:
        body, kind = fetcher.request(row["url"], 15, extra_headers={"Range":"bytes=0-15"})
        mime = kind.split(";")[0].strip().lower()
        return ((mime == "image/png" and body.startswith(b"\x89PNG\r\n\x1a\n"))
            or (mime == "image/jpeg" and body.startswith(b"\xff\xd8\xff"))
            or (mime == "image/webp" and body.startswith(b"RIFF") and body[8:12] == b"WEBP"))
    except (OSError, ValueError):
        return False

def refresh(config, candidates, existing, fetcher):
    state = fetcher.state
    now = time.time()
    drive_folder_adapter.refresh(config.get("driveFolders", []), existing, fetcher,
        os.environ.get("DRIVE_API_KEY", ""), verify_drive, drive_identity)
    for repo in config.get("github", [])[:12]:
        if time.monotonic() >= fetcher.deadline:
            break
        source = {"url": "https://api.github.com/repos/" + repo["repository"],
                  "type": "notes", "generalNotes": True, "repository": repo}
        if not policy.due(state, source, now):
            continue
        rows = refresh_github(repo, fetcher)
        changed = False
        if rows:
            prefix = "https://raw.githubusercontent.com/" + repo["repository"] + "/"
            stale = [url for url in existing if url.startswith(prefix) and url not in rows]
            changed = bool(stale) or any(existing.get(url) != row for url,row in rows.items())
            for url in stale:
                existing.pop(url, None)
            existing.update(rows)
        policy.finish_source(state, source, time.time(), changed=changed, failed=not rows)
        print(repo["repository"], len(rows or {}), "public GitHub PDFs", flush=True)
    approved = [row for entry in config.get("submissions", [])[:200]
                if (row := approved_submission(entry))]
    # Withdraw revoked image contributions; do not retain access after permission is removed.
    approved_images = {row["url"] for row in approved if row["format"] == "image"}
    for url, row in list(existing.items()):
        if row.get("format") == "image" and "approvedimage" in row.get("tags", "").split() and url not in approved_images:
            existing.pop(url, None)
    # Check reviewed images at most once per crawl interval; keep metadata only.
    image_attempts = 0
    for row in approved:
        if row["format"] != "image" or image_attempts >= 20 or time.monotonic() >= fetcher.deadline:
            continue
        source = {"url": row["url"], "type": row["type"], "generalNotes": True}
        if not policy.due(state, source, now):
            continue
        image_attempts += 1
        ok = verify_image(row, fetcher)
        changed = False
        if ok:
            row = dict(row, tags=clean("verifiedimage " + row["tags"]))
            changed = existing.get(row["url"]) != row
            existing[row["url"]] = row
        policy.finish_source(state, source, time.time(), changed=changed, failed=not ok)
    # Prioritize reviewed contributions. A public file may have been shared by several sources.
    known = {drive_identity(url): url for url in existing if drive_identity(url)}
    queue = {}
    # Retain the bounded frontier if the daily time budget or a cooldown
    # prevents checking every discovered link.
    pending = state.get("drivePending", [])
    if not isinstance(pending, list):
        pending = []
    for row in [*approved, *candidates, *pending, *(
            row for row in existing.values() if "verifieddrive" in row.get("tags", "").split()
            and "drivefolder" not in row.get("tags", "").split())]:
        if row["format"] == "page":
            existing[row["url"]] = row
        elif (file_id := drive_identity(row["url"])):
            queue.setdefault(file_id, row)
    def scheduled(item):
        row = item[1]
        source = {"url": row["url"], "type": row["type"], "generalNotes": True}
        return state["sources"].get(policy.source_key(source), {}).get("lastCrawled", 0)
    queue = dict(sorted(queue.items(), key=scheduled)[:300])
    attempts = 0
    for file_id, row in list(queue.items()):
        if time.monotonic() >= fetcher.deadline or attempts >= 30:
            break
        old = known.get(file_id)
        source = {"url": row["url"], "type": row["type"], "generalNotes": True}
        if not policy.due(state, source, now):
            continue
        attempts += 1
        ok = verify_drive(row, fetcher)
        changed = False
        if ok:
            row = dict(row, tags=clean("verifieddrive " + row["tags"].replace("verifieddrive", "")))
            changed = existing.get(row["url"]) != row
            if old and old != row["url"]:
                existing.pop(old, None)
            existing[row["url"]] = row
            queue.pop(file_id, None)
        policy.finish_source(state, source, time.time(), changed=changed, failed=not ok)
    # Only public link candidates and metadata, never PDF bytes.
    state["drivePending"] = [row for file_id,row in queue.items()
        if file_id not in known or "verifieddrive" not in existing.get(known[file_id], {}).get("tags", "").split()][:300]
    print("Public Drive candidates:", len(queue), "checked:", attempts, flush=True)
