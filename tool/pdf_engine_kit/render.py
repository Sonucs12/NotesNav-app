#!/usr/bin/env python3
"""Render with the original NotesNav engine, using an offline browser bridge."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import time

FILES = ("index.html", "engine.js", "worker.js", "app-logo.png")
MAX_ASSET = 30 * 1024 * 1024
MAX_PDF = 100 * 1024 * 1024
DEFAULTS = {
    "fontFamily": "Patrick Hand", "fontSize": 16, "paper": "white",
    "removeSvgBackground": True, "boxDefinition": True, "boxExample": True,
    "showAnswers": True, "showExplanations": True, "authorName": "",
    "session": "", "showPromoPage": True, "autoPlaceImages": True,
}

def verify_engine(folder):
    raw = (folder / "manifest.json").read_bytes()
    if len(raw) > 20000:
        raise ValueError("Engine manifest too large")
    manifest = json.loads(raw)
    if (manifest.get("protocol") != 1
        or not re.fullmatch(r"[0-9a-f]{40}", manifest.get("revision", ""))
        or set(manifest["files"]) != set(FILES)):
        raise ValueError("Unsupported engine manifest")
    for name in FILES:
        path = folder / name
        meta = manifest["files"][name]
        if not 0 < path.stat().st_size <= MAX_ASSET:
            raise ValueError("Invalid asset size: " + name)
        data = path.read_bytes()
        if len(data) != meta["size"] or hashlib.sha256(data).hexdigest() != meta["sha256"]:
            raise ValueError("Engine file integrity mismatch: " + name)
    return manifest

def render(args):
    from playwright.sync_api import sync_playwright
    manifest = verify_engine(args.engine)
    if args.revision and manifest["revision"] != args.revision:
        raise ValueError("Unexpected engine revision")
    options = dict(DEFAULTS)
    if args.settings:
        extra = json.loads(args.settings.read_text(encoding="utf-8"))
        if not isinstance(extra, dict):
            raise ValueError("Settings must be a JSON object")
        allowed = set(DEFAULTS) | {"simpleLayout", "compress", "supportImageData", "imageFiles"}
        unknown = set(extra) - allowed
        if unknown:
            raise ValueError("Unknown PDF settings: " + ", ".join(sorted(unknown)))
        options.update(extra)
    request = {"op": "generate", "mode": args.mode,
               "json": args.json_file.read_text(encoding="utf-8-sig"), "options": options}
    chunks, result, errors = [], {}, []
    total = 0

    def write(chunk):
        nonlocal total
        data = base64.b64decode(chunk, validate=True)
        total += len(data)
        if total > MAX_PDF:
            raise ValueError("PDF exceeds 100 MB")
        chunks.append(data)

    with sync_playwright() as pw:
        executable = args.chromium or os.environ.get("NOTESNAV_CHROMIUM") or shutil.which("chromium") or shutil.which("chromium-browser")
        launch = {"headless": True}
        if executable:
            launch["executable_path"] = executable
        browser = pw.chromium.launch(**launch)
        try:
            context = browser.new_context(offline=True, service_workers="block")
            page = context.new_page()
            page.route("**/*", lambda route: route.abort())
            page.set_content('<!doctype html><html><head><meta charset="utf-8"></head><body></body></html>')
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.on("console", lambda m: print("browser:", m.type, m.text[:300], flush=True)
                    if m.type in ("error", "warning") else None)
            page.expose_function("hostProgress", lambda step, percent: print(f"{percent}% {step}", flush=True))
            page.expose_function("hostWrite", write)
            page.expose_function("hostComplete", lambda raw: result.update(json.loads(raw)))
            page.expose_function("hostFail", lambda err: errors.append(str(err)))
            page.evaluate("""({request,worker,logo}) => {
              const nativeFetch=window.fetch.bind(window);
              const workerURL=URL.createObjectURL(new Blob([worker],{type:'application/javascript'}));
              const OriginalWorker=window.Worker;
              window.Worker=class extends OriginalWorker {
                constructor(url,options) {
                  if(url!=='/worker.js') throw Error('Unexpected worker URL');
                  super(workerURL,options);
                }
              };
              const OriginalImage=window.Image;
              window.Image=class extends OriginalImage {
                set src(value) { super.src=value==='/app-logo.png'?logo:value; }
                get src() {return super.src;}
              };
              window.fetch=async (url,opts) => {
                if(url==='/request.json') return new Response(JSON.stringify(request),{headers:{'content-type':'application/json'}});
                if(url==='/app-logo.png') return new Response(Uint8Array.from(atob(logo.split(',')[1]),c=>c.charCodeAt(0)),{headers:{'content-type':'image/png'}});
                if(typeof url==='string' && (url.startsWith('data:') || url.startsWith('blob:'))) return nativeFetch(url,opts);
                throw Error('External fetch not allowed by local PDF adapter');
              };
              let pending=Promise.resolve();
              window.NotesNavNative={
                progress:(...args)=>window.hostProgress(...args),
                writePdf:(data)=>{pending=pending.then(()=>window.hostWrite(data));},
                complete:(json)=>{pending.then(()=>window.hostComplete(json),e=>window.hostFail(String(e)));},
                fail:(message)=>window.hostFail(message)
              };
            }""", {"request": request, "worker": (args.engine / "worker.js").read_text(encoding="utf-8"),
                    "logo": "data:image/png;base64," + base64.b64encode((args.engine / "app-logo.png").read_bytes()).decode()})
            page.add_script_tag(content=(args.engine / "engine.js").read_text(encoding="utf-8"))
            page.evaluate("() => { void window.NotesNavEngine.run(); }")
            deadline = time.monotonic() + args.timeout
            while not result and not errors and time.monotonic() < deadline:
                page.wait_for_timeout(100)
        finally:
            browser.close()
    if errors:
        raise RuntimeError("; ".join(errors))
    if not result.get("ok") or not chunks:
        raise RuntimeError(f"No PDF generated: {result or 'timeout'}")
    pdf = b"".join(chunks)
    if not pdf.startswith(b"%PDF-") or len(pdf) != result.get("size"):
        raise RuntimeError("Incomplete PDF")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    temporary = args.output.with_suffix(args.output.suffix + ".part")
    temporary.write_bytes(pdf)
    temporary.replace(args.output)
    print(json.dumps({"revision": manifest["revision"], **result, "output": str(args.output)}, ensure_ascii=False))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("json_file", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--engine", type=Path, default=Path(__file__).resolve().parent / "engine")
    parser.add_argument("--mode", choices=["notes", "pyq", "lab", "flexible"], default="notes")
    parser.add_argument("--settings", type=Path)
    parser.add_argument("--revision", help="Require an exact engine Git revision")
    parser.add_argument("--chromium", help="Existing Chromium executable; otherwise use Playwright")
    parser.add_argument("--timeout", type=int, default=180)
    args = parser.parse_args()
    if not 1 <= args.timeout <= 900:
        parser.error("timeout must be 1–900 seconds")
    render(args)

if __name__ == "__main__":
    main()
