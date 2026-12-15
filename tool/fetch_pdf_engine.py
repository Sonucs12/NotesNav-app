"""Fetch and verify the shared browser engine during APK builds only."""
import hashlib
import json
import os
from pathlib import Path
import time
import urllib.request

BASE = "https://notesnav.vercel.app/mobile-pdf-engine/"
FILES = ("index.html", "engine.js", "worker.js", "app-logo.png")
OUT = Path("assets/pdf_engine")
EXPECTED_REVISION = "e905cd20b7c8b7d2a23b751d96fc61e80265873e"

def fetch(name, limit):
    req = urllib.request.Request(BASE + name, headers={"Cache-Control": "no-cache", "User-Agent": "NotesNav-build"})
    with urllib.request.urlopen(req, timeout=45) as response:
        if not response.geturl().startswith(BASE):
            raise ValueError("Unexpected engine download origin")
        content = response.read(limit + 1)
    if len(content) > limit:
        raise ValueError("Engine asset exceeds size limit")
    return content

def install():
    raw = fetch("manifest.json", 20000)
    manifest = json.loads(raw)
    if manifest.get("protocol") != 1 or set(manifest["files"]) != set(FILES):
        raise ValueError("Invalid PDF engine protocol")
    # The web deployment must publish the initial mobile-compatible engine.
    if manifest.get("revision") != EXPECTED_REVISION:
        raise ValueError("Expected web engine revision has not been deployed; update the pin for future engine releases")
    payload = {}
    for name in FILES:
        meta = manifest["files"][name]
        data = fetch(name, 30 * 1024 * 1024)
        if len(data) != meta["size"] or hashlib.sha256(data).hexdigest() != meta["sha256"]:
            raise ValueError("Engine asset integrity check failed: " + name)
        payload[name] = data
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in payload.items():
        (OUT / name).write_bytes(data)
    (OUT / "manifest.json").write_bytes(raw)
    print("Bundled PDF engine", manifest["revision"])

for attempt in range(8):
    try:
        install()
        break
    except Exception as error:
        print("Engine bundle not ready:", error, flush=True)
        if attempt == 7:
            raise SystemExit("PDF engine missing or mismatched; keeping previous released APK intact")
        time.sleep(20)
