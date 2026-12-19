"""List approved public folders using the documented Drive API, never private accounts."""
import collections
import json
import re
import time
import urllib.parse as u
import crawl_policy as policy

TOKEN = re.compile(r"[A-Za-z0-9_-]{8,200}")
FOLDER = "application/vnd.google-apps.folder"
API = "https://www.googleapis.com/drive/v3/files"
TYPES = {"notes", "pyq", "syllabus", "book"}

def config_folder(entry):
    if entry.get("approved") is not True or entry.get("permission") is not True or entry.get("type") not in TYPES:
        return None
    try:
        url = u.urlsplit(entry.get("url", ""))
        match = re.fullmatch(r"/(?:drive/(?:u/\d+/)?)?folders/([A-Za-z0-9_-]{8,200})/?", url.path)
        if url.scheme != "https" or url.netloc != "drive.google.com" or not match:
            return None
        key = u.parse_qs(url.query).get("resourcekey", [""])[0]
        if key and not TOKEN.fullmatch(key):
            return None
        return match[1], key
    except (TypeError, ValueError):
        return None

def folder_url(folder_id, key=""):
    return "https://drive.google.com/drive/folders/" + folder_id + (
        "?" + u.urlencode({"resourcekey": key}) if key else "")

def scan(entry, api_key, fetcher):
    """Bounded breadth-first traversal; return partial metadata safely on errors."""
    root = config_folder(entry)
    if not root or not api_key:
        return {}, False
    queue = collections.deque([(root[0], root[1], "", 0)])
    visited = set()
    rows = {}
    requests = 0
    complete = True
    source = folder_url(*root)
    while queue:
        parent, resource_key, path, depth = queue.popleft()
        if parent in visited:
            continue
        visited.add(parent)
        page = ""
        seen_pages = set()
        while True:
            if requests >= 20 or len(rows) >= 500 or time.monotonic() >= fetcher.deadline:
                return rows, False
            args = {"q": "'" + parent + "' in parents and trashed = false",
                    "pageSize": "100", "fields": "nextPageToken,files(id,name,mimeType,resourceKey,capabilities(canDownload))",
                    "supportsAllDrives": "true", "includeItemsFromAllDrives": "true"}
            if page:
                args["pageToken"] = page
            headers = {"X-Goog-Api-Key": api_key}
            if resource_key:
                headers["X-Goog-Drive-Resource-Keys"] = parent + "/" + resource_key
            try:
                requests += 1
                body, _ = fetcher.request(API + "?" + u.urlencode(args), 1024*1024, extra_headers=headers)
                data = json.loads(body)
                if not isinstance(data.get("files"), list):
                    return rows, False
            except (OSError, ValueError, AttributeError):
                return rows, False
            for item in data["files"]:
                file_id, name = item.get("id", ""), item.get("name", "")
                key = item.get("resourceKey", "") or ""
                if (not isinstance(file_id, str) or not TOKEN.fullmatch(file_id)
                        or not isinstance(name, str) or not name.strip()
                        or not isinstance(key, str) or (key and not TOKEN.fullmatch(key))):
                    continue
                if re.search(r"\b(?:private|restricted|premium|paid|locked)\b", name, re.I):
                    continue
                if item.get("mimeType") == FOLDER:
                    if depth < 5:
                        queue.append((file_id, key, (path + " " + name).strip()[:180], depth+1))
                    else:
                        complete = False
                    continue
                if item.get("mimeType") != "application/pdf":
                    continue
                params = {"resourcekey": key} if key else {}
                view = "https://drive.google.com/file/d/" + file_id + "/view"
                if params:
                    view += "?" + u.urlencode(params)
                direct = "https://drive.google.com/uc?" + u.urlencode({"export":"download","id":file_id,**params})
                title = " ".join(re.sub(r"\.pdf$", "", name, flags=re.I).split())[:300]
                if not title:
                    continue
                tags = " ".join((str(entry.get("tags", "")) + " google drive drivefolder " + path).split())[:300]
                rows[file_id] = (dict(title=title, url=view, sourceUrl=source,
                    publisher=str(entry.get("publisher") or "Google Drive")[:100], official=False,
                    type=entry["type"], format="page", tags=tags),
                    direct if item.get("capabilities", {}).get("canDownload") is True else None)
                if len(rows) >= 500:
                    return rows, False
            page = data.get("nextPageToken") or ""
            if not page:
                break
            if not isinstance(page, str) or page in seen_pages:
                return rows, False
            seen_pages.add(page)
    return rows, complete

def refresh(config, existing, fetcher, api_key, verify_drive, identity):
    roots = [(entry, config_folder(entry)) for entry in config]
    approved = {folder_url(*root) for _, root in roots if root}
    def belongs(row):
        return "drivefolder" in row.get("tags", "").split()
    for url, row in list(existing.items()):
        if belongs(row) and row["sourceUrl"] not in approved:
            existing.pop(url, None)
    if not api_key:
        if approved:
            print("Public Drive folders configured; DRIVE_API_KEY not set.")
        return
    probes = 0
    for entry, root in roots[:10]:
        if not root or time.monotonic() >= fetcher.deadline:
            continue
        source_url = folder_url(*root)
        source = {"url": source_url, "type": entry["type"], "generalNotes": True, "folder": entry}
        if not policy.due(fetcher.state, source, time.time()):
            continue
        rows, complete = scan(entry, api_key, fetcher)
        prior = {identity(url): row for url, row in existing.items()
                 if belongs(row) and row["sourceUrl"] == source_url}
        changed = False
        for file_id, (page, direct) in rows.items():
            old = prior.get(file_id)
            row = page
            # Preserve verified links only when Drive still reports download permission.
            if direct and old and old["format"] == "pdf" and old["url"] == direct:
                row = dict(page, url=direct, format="pdf", tags=page["tags"]+" verifieddrive")
            elif direct and probes < 12 and time.monotonic() < fetcher.deadline:
                probes += 1
                candidate = dict(page, url=direct, format="pdf")
                if verify_drive(candidate, fetcher):
                    row = dict(candidate, tags=page["tags"]+" verifieddrive")
            # Do not overwrite unrelated verified records for the same URL.
            if old and old["url"] != row["url"]:
                existing.pop(old["url"], None)
            if row["url"] not in existing or belongs(existing[row["url"]]):
                changed |= existing.get(row["url"]) != row
                existing[row["url"]] = row
        if complete:
            for file_id, old in prior.items():
                if file_id not in rows:
                    existing.pop(old["url"], None)
                    changed = True
        policy.finish_source(fetcher.state, source, time.time(), changed=changed,
                             failed=not complete and not rows, incomplete=not complete)
        print("Public Drive folder:", source_url, len(rows), "PDF records;", "complete" if complete else "partial")
