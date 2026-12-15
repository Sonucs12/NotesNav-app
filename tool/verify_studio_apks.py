"""Prevent release of an APK missing the bundled PDF engine."""
import pathlib
import zipfile

required = {
    "assets/flutter_assets/assets/pdf_engine/" + name
    for name in ("index.html", "engine.js", "worker.js", "app-logo.png", "manifest.json")
}
apks = list(pathlib.Path("release-apks").glob("*.apk"))
assert len(apks) == 4, "Expected four APK variants"
for apk in apks:
    with zipfile.ZipFile(apk) as z:
        missing = required - set(z.namelist())
        if missing:
            raise SystemExit(f"{apk}: missing {sorted(missing)}")
        for asset in required:
            if z.getinfo(asset).file_size == 0:
                raise SystemExit(f"{apk}: empty {asset}")
        print(f"PASS: {apk.name} contains the PDF engine")
