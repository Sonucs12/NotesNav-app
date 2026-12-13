"""Configures Android manifest permissions, app label, and minSdk after `flutter create`."""
import pathlib
import re

PERMISSIONS = [
    ("INTERNET", ""),
    ("ACCESS_NETWORK_STATE", ""),
    ("REQUEST_INSTALL_PACKAGES", ""),
]

manifest = pathlib.Path("android/app/src/main/AndroidManifest.xml")
text = manifest.read_text(encoding="utf-8")
if "REQUEST_INSTALL_PACKAGES" not in text:
    perms = "".join(
        f'    <uses-permission android:name="android.permission.{name}"{extra}/>\n'
        for name, extra in PERMISSIONS
    )
    text = text.replace("<application", perms + "    <application", 1)
text = re.sub(r'android:label="[^"]*"', 'android:label="NotesNav"', text, count=1)
manifest.write_text(text, encoding="utf-8")

gradle = pathlib.Path("android/app/build.gradle.kts")
gtext = gradle.read_text(encoding="utf-8")
gtext = re.sub(r"compileSdk\s*=\s*[\w.]+", "compileSdk = 36", gtext)
gtext = re.sub(r"minSdk\s*=\s*[\w.]+", "minSdk = 23", gtext)
gradle.write_text(gtext, encoding="utf-8")
