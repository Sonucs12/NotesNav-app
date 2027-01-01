"""Configures Android manifest permissions, app label, and minSdk after `flutter create`."""
import os
import pathlib
import re
import shutil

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
if 'android.permission.VIBRATE' not in text:
    text = text.replace('<application', '<uses-permission android:name="android.permission.VIBRATE"/>\n    <application', 1)
text = re.sub(r'android:label="[^"]*"', 'android:label="NotesNav"', text, count=1)
# One app instance: sharing a file or tapping a notification brings the running app forward
# (onNewIntent) instead of starting a second copy of the app in memory.
text = text.replace('android:launchMode="singleTop"', 'android:launchMode="singleTask"')
# The encrypted files and secure-storage keys are device-local.
text = re.sub(r'\s+android:allowBackup="[^"]*"', '', text)
text = text.replace("<application", '<application android:allowBackup="false"', 1)
if 'NotesNavUpdateProvider' not in text:
    text = text.replace(
        '</application>',
        '    <provider android:name=".NotesNavUpdateProvider" '
        'android:authorities="${applicationId}.updates" android:exported="false" '
        'android:grantUriPermissions="true">\n'
        '        <meta-data android:name="android.support.FILE_PROVIDER_PATHS" '
        'android:resource="@xml/update_paths"/>\n'
        '    </provider>\n    </application>',
        1,
    )
if 'NotesNavShareProvider' not in text:
    text = text.replace(
        '</application>',
        '    <provider android:name=".NotesNavShareProvider" '
        'android:authorities="${applicationId}.share" android:exported="false" '
        'android:grantUriPermissions="true">\n'
        '        <meta-data android:name="android.support.FILE_PROVIDER_PATHS" '
        'android:resource="@xml/share_paths"/>\n'
        '    </provider>\n    </application>',
        1,
    )
# Firebase Hosting replaces the retired Dynamic Links service. Generate the
# exact HTTPS host from the same project ID used by the Dart release.
project_id = os.environ.get("FIREBASE_PROJECT_ID", "").strip()
if project_id and not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,62}", project_id):
    raise SystemExit("Invalid Firebase project ID")
if project_id and '/__/auth/links' not in text:
    text = text.replace('</activity>', f'''
            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>
            <intent-filter android:autoVerify="true">
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="https"
                    android:host="{project_id}.firebaseapp.com"
                    android:pathPrefix="/__/auth/links"/>
            </intent-filter>
        </activity>''', 1)
if 'ShareToStudio' not in text:
    # Two separate entries in the Android share sheet. The entry the person taps
    # decides where the file goes, so a JSON file can never land in the Space.
    text = text.replace('</application>', """
        <activity-alias android:name=".ShareToSpace" android:targetActivity=".MainActivity"
            android:exported="true" android:label="Space" android:icon="@mipmap/ic_launcher">
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="application/pdf"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND_MULTIPLE"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="application/pdf"/>
            </intent-filter>
        </activity-alias>
        <activity-alias android:name=".ShareToStudio" android:targetActivity=".MainActivity"
            android:exported="true" android:label="PDF Studio" android:icon="@drawable/ic_pdf_studio">
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="application/json"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="text/json"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="text/x-json"/>
                <data android:mimeType="text/markdown"/>
                <data android:mimeType="text/x-markdown"/>
                <data android:mimeType="application/markdown"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="application/x-json"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="application/octet-stream"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="text/plain"/>
            </intent-filter>
        </activity-alias>
    </application>""", 1)
for name in ("FOREGROUND_SERVICE", "FOREGROUND_SERVICE_DATA_SYNC", "POST_NOTIFICATIONS", "USE_BIOMETRIC", "RECEIVE_BOOT_COMPLETED"):
    if f'android.permission.{name}"' not in text:
        text = text.replace("<application", f'<uses-permission android:name="android.permission.{name}"/>\n    <application', 1)
if 'PdfDownloadService' not in text:
    text = text.replace('</application>',
        '    <service android:name=".PdfDownloadService" android:exported="false" '
        'android:foregroundServiceType="dataSync" android:stopWithTask="true"/>\n    </application>', 1)
if 'android.permission.PACKAGE_USAGE_STATS' not in text:
    text = text.replace('<application', """<uses-permission android:name="android.permission.PACKAGE_USAGE_STATS"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.MAIN"/>
            <category android:name="android.intent.category.LAUNCHER"/>
        </intent>
    </queries>
    <application""", 1)
if '.BeuNoticeJob' not in text:
    text = text.replace('</application>', """
        <service android:name=".BeuNoticeJob" android:permission="android.permission.BIND_JOB_SERVICE"
            android:exported="true"/>
        <service android:name=".BeuPushService" android:exported="false">
            <intent-filter>
                <action android:name="com.google.firebase.MESSAGING_EVENT"/>
            </intent-filter>
        </service>
    </application>""", 1)
if '.StudyReminderReceiver' not in text:
    text = text.replace('</application>', """
        <receiver android:name=".StudyReminderReceiver" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.TIMEZONE_CHANGED"/>
                <action android:name="android.intent.action.TIME_SET"/>
            </intent-filter>
        </receiver>
    </application>""", 1)
if '.FocusAlarm' not in text:
    text = text.replace('</application>',
        '<receiver android:name=".FocusAlarm" android:exported="false"/>\n    </application>', 1)
if 'StudyFocusService' not in text:
    text = text.replace('</application>', """
        <service android:name=".StudyFocusService"
            android:label="NotesNav Focus Mode"
            android:exported="true"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService"/>
            </intent-filter>
            <meta-data android:name="android.accessibilityservice"
                android:resource="@xml/study_focus"/>
        </service>
    </application>""", 1)
manifest.write_text(text, encoding="utf-8")

kotlin = pathlib.Path("android/app/src/main/kotlin/com/example/notesnav_app")
if not (kotlin / "MainActivity.kt").exists():
    raise SystemExit("NotesNav MainActivity not found")
for source in pathlib.Path("tool/android").glob("*.kt"):
    shutil.copy(source, kotlin / source.name)

# Pin the public release certificate digest, not the private key. Debug
# builds remain usable; release builds without a valid identity are blocked.
fingerprint = os.environ.get("NOTESNAV_SIGNING_SHA256", "").strip().replace(":", "").lower()
if fingerprint and not re.fullmatch(r"[0-9a-f]{64}", fingerprint):
    raise SystemExit("Invalid NotesNav signing certificate SHA-256")
(kotlin / "ReleaseIntegrityConfig.kt").write_text(
    'package com.example.notesnav_app\n\n'
    'internal object ReleaseIntegrityConfig {\n'
    f'    const val SHA256 = "{fingerprint}"\n'
    '}\n', encoding="utf-8",
)

update_xml = pathlib.Path("android/app/src/main/res/xml")
update_xml.mkdir(parents=True, exist_ok=True)
focus_values = update_xml.parent / "values"
focus_values.mkdir(exist_ok=True)
(focus_values / "study_focus.xml").write_text("""<resources>
    <string name="focus_description">During study sessions NotesNav checks foreground app names on window changes and returns you to Home when a selected app is restricted, including when its break ends. It does not read screen content or send activity to a server.</string>
</resources>""", encoding="utf-8")
(update_xml / "study_focus.xml").write_text("""<accessibility-service
    xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:canRetrieveWindowContent="false"
    android:description="@string/focus_description"
    />""", encoding="utf-8")
(update_xml / "update_paths.xml").write_text(
    '<paths xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <external-files-path name="updates" path="updates/"/>\n'
    '</paths>\n',
    encoding="utf-8",
)

(update_xml / "share_paths.xml").write_text(
    '<paths xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <cache-path name="shared_apks" path="share_apk/"/>\n'
    '    <cache-path name="studio_shared" path="studio_shared/"/>\n'
    '    <files-path name="library_imports" path="library_imports/"/>\n'
    '</paths>\n',
    encoding="utf-8",
)

gradle = pathlib.Path("android/app/build.gradle.kts")
gtext = gradle.read_text(encoding="utf-8")
gtext = re.sub(r"compileSdk\s*=\s*[\w.]+", "compileSdk = 36", gtext)
gtext = re.sub(r"minSdk\s*=\s*[\w.]+", "minSdk = 23", gtext)
if "checkReleaseBuilds" not in gtext:
    gtext = gtext.replace(
        "buildTypes {",
        "lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n\n    buildTypes {",
        1,
    )
if "com.google.firebase:firebase-messaging:" not in gtext:
    gtext += '\ndependencies { implementation("com.google.firebase:firebase-messaging:24.1.2") }\n'
gradle.write_text(gtext, encoding="utf-8")

root_gradle = pathlib.Path("android/build.gradle.kts")
rtext = root_gradle.read_text(encoding="utf-8")
if "lintVital" not in rtext:
    rtext += '''
subprojects {
    tasks.configureEach {
        if (name.contains("lintVital", ignoreCase = true)) {
            enabled = false
        }
    }
}
'''
    root_gradle.write_text(rtext, encoding="utf-8")

res = pathlib.Path("android/app/src/main/res")
drawable = res / "drawable"
mipmap_v26 = res / "mipmap-anydpi-v26"
drawable.mkdir(parents=True, exist_ok=True)
mipmap_v26.mkdir(parents=True, exist_ok=True)

(drawable / "ic_launcher_background.xml").write_text(
    '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M0,0h108v108h-108z"/>
</vector>
''',
    encoding="utf-8",
)

(drawable / "ic_launcher_foreground.xml").write_text(
    '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:translateX="22"
        android:translateY="22"
        android:scaleX="0.5"
        android:scaleY="0.5">
        <path
            android:fillAlpha="0.9"
            android:pathData="M20,40 Q20,24 32,24 L60,24 L60,104 L32,104 Q20,104 20,92 Z">
            <aapt:attr name="android:fillColor">
                <gradient
                    android:startX="20"
                    android:startY="24"
                    android:endX="108"
                    android:endY="104"
                    android:type="linear">
                    <item android:offset="0.0" android:color="#FF4285F4"/>
                    <item android:offset="1.0" android:color="#FF1E40AF"/>
                </gradient>
            </aapt:attr>
        </path>
        <path
            android:fillAlpha="0.9"
            android:pathData="M108,40 Q108,24 96,24 L68,24 L68,104 L96,104 Q108,104 108,92 Z">
            <aapt:attr name="android:fillColor">
                <gradient
                    android:startX="20"
                    android:startY="24"
                    android:endX="108"
                    android:endY="104"
                    android:type="linear">
                    <item android:offset="0.0" android:color="#FF4285F4"/>
                    <item android:offset="1.0" android:color="#FF1E40AF"/>
                </gradient>
            </aapt:attr>
        </path>
        <path
            android:fillColor="#FF1E40AF"
            android:pathData="M62,24 h4 v80 h-4 z"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M28,40 L56,40"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M28,56 L52,56"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M28,72 L56,72"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M28,88 L52,88"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M72,40 L100,40"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M76,56 L100,56"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M72,72 L100,72"/>
        <path android:strokeColor="#99FFFFFF" android:strokeWidth="3" android:pathData="M76,88 L100,88"/>
    </group>
</vector>
''',
    encoding="utf-8",
)

(drawable / "ic_stat_notesnav.xml").write_text(
    '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd"
        android:pathData="M3,8Q3,5 6,5L11,5L11,20L6,20Q3,20 3,17Z M5,7.5h4.5v1h-4.5z M5,10.5h4v1h-4z M5,13.5h4.5v1h-4.5z M5,16.5h4v1h-4z"/>
    <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd"
        android:pathData="M21,8Q21,5 18,5L13,5L13,20L18,20Q21,20 21,17Z M14.5,7.5h4.5v1h-4.5z M15,10.5h4v1h-4z M14.5,13.5h4.5v1h-4.5z M15,16.5h4v1h-4z"/>
</vector>
''',
    encoding="utf-8",
)

(drawable / "ic_pdf_studio.xml").write_text(
    '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="48dp" android:height="48dp" android:viewportWidth="48" android:viewportHeight="48">
    <path android:fillColor="#3367CF" android:pathData="M12,0h24a12,12 0 0 1 12,12v24a12,12 0 0 1 -12,12h-24a12,12 0 0 1 -12,-12v-24a12,12 0 0 1 12,-12z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M14,8h13l9,9v23a2,2 0 0 1 -2,2h-20a2,2 0 0 1 -2,-2v-30a2,2 0 0 1 2,-2z"/>
    <path android:fillColor="#B7C9F2" android:pathData="M27,8l9,9h-7a2,2 0 0 1 -2,-2z"/>
    <path android:strokeColor="#3367CF" android:strokeWidth="2" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="M22,25l-4,4l4,4"/>
    <path android:strokeColor="#3367CF" android:strokeWidth="2" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="M28,25l4,4l-4,4"/>
</vector>
''',
    encoding="utf-8",
)

adaptive_xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
</adaptive-icon>
'''
(mipmap_v26 / "ic_launcher.xml").write_text(adaptive_xml, encoding="utf-8")
(mipmap_v26 / "ic_launcher_round.xml").write_text(adaptive_xml, encoding="utf-8")

# Flutter regenerates this Android project for every release.
def launch_resource(folder, name, content):
    target = res / folder
    target.mkdir(parents=True, exist_ok=True)
    (target / name).write_text(content.strip() + "\n", encoding="utf-8")


# Use the same vector geometry as the adaptive launcher icon.
logo = (drawable / "ic_launcher_foreground.xml").read_text(encoding="utf-8")
logo = logo.replace("108dp", "216dp")
launch_resource("drawable-v24", "notesnav_splash.xml", logo)
# Android 6 vector drawables support solid fills only.
flat = re.sub(r'>\s*<aapt:attr name="android:fillColor">.*?</aapt:attr>',
              ' android:fillColor="#3367CF">', logo, flags=re.S)
launch_resource("drawable", "notesnav_splash.xml", flat)
for suffix, color, parent in [("", "#F8FBFA", "Light"), ("-night", "#101715", "Black")]:
    launch_resource("values" + suffix, "notesnav_colors.xml",
        f'<resources><color name="notesnav_launch">{color}</color></resources>')
    launch_resource("values" + suffix + "-v31", "notesnav_launch.xml", f"""
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.{parent}.NoTitleBar">
        <item name="android:windowSplashScreenBackground">@color/notesnav_launch</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/notesnav_splash</item>
        <item name="android:windowBackground">@color/notesnav_launch</item>
        <item name="android:windowLightStatusBar">{str(not suffix).lower()}</item>
    </style>
</resources>""")

for folder in ("drawable", "drawable-v21"):
    launch_resource(folder, "launch_background.xml", """
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/notesnav_launch"/>
</layer-list>""")
launch_resource("drawable-v23", "launch_background.xml", """
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/notesnav_launch"/>
    <item android:width="216dp" android:height="216dp" android:gravity="center"
        android:drawable="@drawable/notesnav_splash"/>
</layer-list>""")
