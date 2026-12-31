"""Package exactly the verified Android engine; never include app source or secrets."""
import hashlib
import json
from pathlib import Path
import zipfile
from render import verify_engine

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
ENGINE = ROOT / "assets" / "pdf_engine"
OUT = ROOT / "dist" / "NotesNav-PDF-Engine-Kit.zip"

def main():
    manifest = verify_engine(ENGINE)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name in ("manifest.json", "index.html", "engine.js", "worker.js", "app-logo.png"):
            z.write(ENGINE / name, "engine/" + name)
        for name in ("render.py", "requirements.txt", "settings.json", "README.md", "sample.json", "sample-flexible.json", "sample-math.json"):
            z.write(HERE / name, name)
    digest = hashlib.sha256(OUT.read_bytes()).hexdigest()
    print(json.dumps({"revision": manifest["revision"], "size": OUT.stat().st_size, "sha256": digest}))

if __name__ == "__main__":
    main()
