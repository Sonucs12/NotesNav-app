"""Bundle the pinned, verified PDF engine independently of web deployments."""
import hashlib
import io
import json
import os
import subprocess
import tempfile
from pathlib import Path
import time
import urllib.request
import zipfile

BASE = "https://notesnav.vercel.app/mobile-pdf-engine/"
FILES = ("index.html", "engine.js", "worker.js", "app-logo.png")
OUT = Path("assets/pdf_engine")
EXPECTED_REVISION = "06246fd7ea2d221ccf2668c3aacd079faa416b2b"
RELEASE_REVISION = "e905cd20b7c8b7d2a23b751d96fc61e80265873e"
# This successful signed APK contains exactly the pinned engine revision.
# Keep the source and its release-asset SHA-256 fixed. Never use latest.apk.
RELEASE_APK = "https://github.com/Sonucs12/NotesNav-app/releases/download/build-85/NotesNav-armv7.apk"
RELEASE_SHA256 = "2edc8dcd961da4836ba2f15f1c022b1f2125caa3dd049d920c7327495d74476f"
APK_PREFIX = "assets/flutter_assets/assets/pdf_engine/"
MAX_ASSET = 30 * 1024 * 1024

def download(url, limit, *, web=False):
    req = urllib.request.Request(url, headers={
        "Cache-Control": "no-cache", "User-Agent": "NotesNav-build"
    })
    with urllib.request.urlopen(req, timeout=45) as response:
        final_url = response.geturl()
        if web and not final_url.startswith(BASE):
            raise ValueError("Unexpected engine download origin")
        if not final_url.startswith("https://"):
            raise ValueError("Expected HTTPS download")
        content = response.read(limit + 1)
    if len(content) > limit:
        raise ValueError("Engine download exceeds size limit")
    return content

def verify(raw, read_asset):
    if len(raw) > 20000:
        raise ValueError("Engine manifest too large")
    manifest = json.loads(raw)
    if manifest.get("protocol") != 1 or set(manifest["files"]) != set(FILES):
        raise ValueError("Invalid PDF engine protocol")
    if manifest.get("revision") != EXPECTED_REVISION:
        raise ValueError("PDF engine revision does not match the app pin")
    payload = {}
    for name in FILES:
        meta = manifest["files"][name]
        data = read_asset(name)
        if not 0 < len(data) <= MAX_ASSET:
            raise ValueError("Invalid engine asset size: " + name)
        if len(data) != meta["size"] or hashlib.sha256(data).hexdigest() != meta["sha256"]:
            raise ValueError("Engine asset integrity check failed: " + name)
        payload[name] = data
    return payload

def download_pinned_apk():
    # Use the CI token only through gh, which handles authenticated asset
    # redirects without forwarding credentials to the download origin.
    if os.environ.get("GH_TOKEN"):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "NotesNav-armv7.apk"
            subprocess.run(
                ["gh", "release", "download", "build-85",
                 "--repo", "Sonucs12/NotesNav-app",
                 "--pattern", "NotesNav-armv7.apk", "--dir", folder],
                check=True, timeout=120,
            )
            if not 0 < target.stat().st_size <= 64 * 1024 * 1024:
                raise ValueError("Invalid pinned APK size")
            return target.read_bytes()
    return download(RELEASE_APK, 64 * 1024 * 1024)

def from_release():
    apk = download_pinned_apk()
    if hashlib.sha256(apk).hexdigest() != RELEASE_SHA256:
        raise ValueError("Pinned APK SHA-256 mismatch")
    with zipfile.ZipFile(io.BytesIO(apk)) as archive:
        def read(name):
            entry = archive.getinfo(APK_PREFIX + name)
            limit = 20000 if name == "manifest.json" else MAX_ASSET
            if not 0 < entry.file_size <= limit:
                raise ValueError("Invalid archived asset size: " + name)
            return archive.read(entry)
        raw = read("manifest.json")
        return raw, verify(raw, read)

def from_web():
    raw = download(BASE + "manifest.json", 20000, web=True)
    return raw, verify(raw, lambda name: download(BASE + name, MAX_ASSET, web=True))

def from_cache():
    raw = (OUT / "manifest.json").read_bytes()
    return raw, verify(raw, lambda name: (OUT / name).read_bytes())

def install():
    # Reuse the verified bundle; old release assets cannot satisfy a new pin.
    try:
        raw, payload = from_cache()
        source = "verified local cache"
    except Exception:
        if EXPECTED_REVISION == RELEASE_REVISION:
            try:
                raw, payload = from_release()
                source = "verified release APK"
            except Exception:
                raw, payload = from_web()
                source = "matching web deployment"
        else:
            raw, payload = from_web()
            source = "matching web deployment"
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in payload.items():
        (OUT / name).write_bytes(data)
    (OUT / "manifest.json").write_bytes(raw)
    print("Bundled PDF engine", EXPECTED_REVISION, "from", source)

if __name__ == "__main__":
    for attempt in range(12):
        try:
            install()
            break
        except Exception as error:
            print("Engine bundle not ready:", error, flush=True)
            if attempt == 11:
                raise SystemExit("PDF engine missing or mismatched; keeping previous released APK intact")
            time.sleep(15)
