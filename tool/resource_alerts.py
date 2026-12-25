"""Create an alert only for newly published, verified study PDFs."""
import json
import os
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit, parse_qs

INDEX = "assets/education_search/index.json"
FEED = Path("assets/education_search/alerts.json")

def identity(row):
    u = urlsplit(row["url"])
    if u.hostname in ("drive.google.com", "drive.usercontent.google.com"):
        parts = u.path.split("/")
        key = parse_qs(u.query).get("id", [parts[3] if len(parts)>3 and parts[1:3]==["file","d"] else ""])[0]
        if key:
            return "drive:" + key
    return u._replace(fragment="").geturl()

def additions(old, new):
    seen = {identity(r) for r in old}
    result = []
    for r in new:
        key = identity(r)
        if key in seen or r.get("format") != "pdf" or r.get("type") not in ("pyq","notes","book","syllabus") or "verifiedpdf" not in r.get("tags","").split():
            continue
        seen.add(key)
        result.append(r)
    return result

def prepare():
    old = json.loads(subprocess.check_output(["git","show","HEAD:"+INDEX]))["resources"]
    new = json.loads(Path(INDEX).read_text())["resources"]
    rows = additions(old,new)
    if not rows:
        return
    previous = json.loads(FEED.read_text())
    counts = {k:sum(r["type"]==k for r in rows) for k in ("pyq","notes","book","syllabus")}
    labels = {"pyq":"PYQs","notes":"notes","book":"books","syllabus":"syllabi"}
    title = f"{len(rows)} new verified PDFs: " + ", ".join(f"{n} {labels[k]}" for k,n in counts.items() if n)
    FEED.write_text(json.dumps({"version":max(int(time.time()*1000),previous["version"]+1),"title":title})+"\n")

def push():
    from google.oauth2 import service_account
    from google.auth.transport.requests import AuthorizedSession
    creds = service_account.Credentials.from_service_account_info(json.loads(os.environ["BEU_FCM_SERVICE_ACCOUNT"]), scopes=["https://www.googleapis.com/auth/firebase.messaging"])
    item = json.loads(FEED.read_text())
    if item["version"] <= 0:
        return
    response = AuthorizedSession(creds).post(f"https://fcm.googleapis.com/v1/projects/{creds.project_id}/messages:send",json={"message":{"topic":"resources_notices","android":{"priority":"high","ttl":"86400s"},"data":{"source":"resources","version":str(item["version"]),"title":item["title"]}}},timeout=25)
    response.raise_for_status()
    print("FCM accepted:",response.json().get("name"))

if __name__ == "__main__":
    push() if sys.argv[1:]==["push"] else prepare()
