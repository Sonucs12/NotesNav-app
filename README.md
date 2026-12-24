# NotesNav Mobile App (Flutter — Android AD IOS)

Built with the **DeviceStream** Material 3 UI (`#00897B` Teal seed, `CardThemeData` 16px rounded cards, `SectionCard`, `PageBody`, `NavigationBar` / `NavigationRail`, and `light`/`dark`/`system` theme) and connected directly to your **existing NotesNav Firebase** (`universities`, `branches`, `semesters`, `subjects`, `pdfNotes`, `purchases`, `users`).

## Features
- **Explore**: Browse NotesNav PDFs by University → Branch → Semester → Subject, with instant title search and in-memory caching.
- **My Purchases**: Shows all premium notes granted or purchased for your signed-in NotesNav account (synced with Web).
- **Offline Library**: Saves unlocked PDFs into **private app storage** (`getApplicationDocumentsDirectory()/offline_notes`) so students can read offline without a shareable `.pdf` file in their Downloads folder.
- **In-App PDF Reader**: Renders PDFs via `pdfrx`.
- **Share JSON to PDF Studio**: Share a NotesNav notes, PYQ or lab JSON file from another app and pick NotesNav. A sheet asks before it replaces the JSON in the matching Studio editor; the PDF is generated only when you press Generate.
- **Premium Unlock Sheet**: Shows UPI payment details, UPI deep-link button, and WhatsApp / Email contact buttons.

## Install on Android (no ZIP)

Download the signed APK directly from the latest GitHub Release:

- [ARM64 APK — recommended for most modern Android phones](https://github.com/Sonucs12/NotesNav-app/releases/latest/download/NotesNav-arm64.apk)
- [ARMv7 APK — older 32-bit Android devices](https://github.com/Sonucs12/NotesNav-app/releases/latest/download/NotesNav-armv7.apk)
- [Universal APK — if you are unsure which architecture to use](https://github.com/Sonucs12/NotesNav-app/releases/latest/download/NotesNav.apk)
- [x86-64 APK — supported Intel/AMD Android devices](https://github.com/Sonucs12/NotesNav-app/releases/latest/download/NotesNav-x64.apk)

Open the downloaded APK and approve Android's installation prompt. If Android asks, allow your browser or file manager to install this app. The ZIP under Actions is for build artifacts, not normal installation. Do not extract it for a regular install.

### App updates

Open **Settings → App update → Download update**. Android downloads the appropriate APK in the background and shows a system notification. The download can continue while you use other screens or leave the app, subject to Android's network and background restrictions. Reopen NotesNav to recover the existing download; when complete, tap **Install update** and confirm Android's installer. Downloading on mobile data still requires permission unless you enabled it in Settings. Updates are signed with the same permanent key and preserve your account and offline library when installed over the existing app.

## Setup (Local or CI)
Since Flutter SDK was not installed on this machine when scaffolding, run these commands once Flutter is installed:

```bash
cd notesnav_app
flutter create --platforms=android,ios .
flutter pub get
```

### Connect to Your Existing NotesNav Firebase
**Option A (Recommended):**
```bash
dart pub global activate flutterfire_cli
flutterfire configure
```
Select your existing NotesNav Firebase project (`NEXT_PUBLIC_FIREBASE_PROJECT_ID`).

**Option B (Build with `--dart-define` or GitHub Actions Secrets):**
Pass `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_ANDROID_APP_ID` (and `FIREBASE_IOS_APP_ID` for iOS) via `--dart-define` or GitHub Actions repository secrets (see `.github/workflows/build-android.yml`).

### Release hardening

Official CI APKs use Dart obfuscation and split debug info for both split and universal builds. Flutter's default R8 release optimization remains enabled. Before compiling, CI derives the SHA-256 fingerprint from the single permanent PKCS#12 signing key already configured in Actions. All APKs are checked against that fingerprint after signing. Android release startup checks the installed package and its current signer locally before initializing Firebase. Debug/profile development builds are unaffected. Local release builds must export `NOTESNAV_SIGNING_SHA256` (the actual release certificate SHA-256) before `python3 tool/configure_android.py` and sign the resulting APK with that key; unconfigured or incorrectly signed release builds show an integrity error.

Keep the private key and password in Actions secrets. Debug symbols and R8 mappings are not published by public-repository builds. Private-repository builds retain them for 30 days in a separate Actions artifact. For long-term symbolication, retain symbols from the exact build privately; public-repository CI symbols are discarded when the runner is cleaned up. Obfuscation and local signature checks are deterrents, not unbreakable DRM: they cannot hide code already in a public source repository, or substitute for server authorization. No premium PDF, Firebase rules, or App Check changes are made here.

### Android email verification links

Enable Email/Password in Firebase Authentication. In Project settings, register Android package `com.example.notesnav_app` with the permanent release SHA-1 and SHA-256 (available in the Android signing job summary). Use Firebase's default Hosting domain `<project-id>.firebaseapp.com` and ensure its Android Digital Asset Links association is active. The build script generates the verified `/__/auth/links` intent filter from the existing `FIREBASE_PROJECT_ID` secret. For local builds, export that project ID before running `python3 tool/configure_android.py`.

New verification emails open the installed Android app when Android verifies the domain association; otherwise Firebase's standard browser action handler verifies the email. No Firebase Dynamic Links, custom email API, extra Firestore reads, or new website deployment are required. Existing email links remain valid in the browser. After verification on another device, sign in normally; the link does not sign in or switch accounts. Verify on a release-signed APK with both cold and warm launches. See [Firebase Android email action setup](https://firebase.google.com/docs/auth/android/passing-state-in-email-actions).

### Google sign-in on Android

In the existing Firebase project, enable Google under Authentication → Sign-in method. Register Android package `com.example.notesnav_app` and the SHA-1 and SHA-256 fingerprints of the permanent release certificate (shown in the GitHub Actions Android job summary after signing). Use the OAuth **Web application** client ID from the same project, not the Android client ID. Set repository Actions variable or secret `GOOGLE_WEB_CLIENT_ID` to that ID (ends in `.apps.googleusercontent.com`), then rebuild. Local builds can pass `--dart-define=GOOGLE_WEB_CLIENT_ID=...`. Do not use a client secret or replace the permanent signing key.

## Educational web search

Open **Search notes → Web search** in the Android app. This feature searches a public resource index, separate from NotesNav's uploaded notes. It uses no paid search or AI API and does not query Firestore for search results.

- The bundled starter index includes official syllabus links and third-party academic archives.
- The daily [crawler workflow](.github/workflows/education-search.yml) discovers links from the curated sources in `tool/education_search_sources.json`. It respects robots.txt, stays within allowed hosts and paths, bounds requests, and checks PDF headers before indexing discovered PDFs.
- The app downloads the compact public index at most once per day per successful refresh, retains a local cached copy, and ranks results on-device. Queries are not sent to a search provider.
- PDFs open in the existing reader and can be saved to Offline Library. Ordinary web pages open at their original source. External resources may disappear or restrict access; a third-party link is not proof of an authentic examination paper.

To refresh the index manually, open **Actions → Refresh educational web index → Run workflow**, or run `python tool/crawl_education_search.py` from the repository root. Add additional allowed public sources by reviewing their crawling and access policies first. The crawler indexes link metadata, not the entire internet or the full text of PDF documents.

AKU Bihar is an automated crawl source. Scribd and Studocu are curated, link-only sources: their document pages can appear in results, but the crawler does not access those platforms or extract their restricted PDFs. Users open the original page under the publisher's normal access rules.

## Architecture maintenance

- Home account/session, file actions, dashboard caching and navigation state live in `lib/features/home/controllers/`. The Home screen retains route presentation.
- The web search public API remains `lib/services/web_resource_search.dart`; model, query normalization, index, ranking, discovery persistence, and catalog refresh are separate modules in the same Dart library.
- Quiz history uses the `QuizAttemptStore` boundary. Mobile hosts with application support storage use a private, account-scoped, versioned append-only journal, which migrates the existing scoped v2 preference history once. Unsupported storage hosts use the preference compatibility store. No history is silently limited to 50 attempts. A future SQL store can implement the same interface.
- New attempts save IDs (or deterministic content IDs for legacy question catalogs), a question version fingerprint, and the exact answered question snapshot. Older index-only attempts retain their score and history, but cannot safely show a detailed question review against a mutable catalog.
- Native feature availability is centralized in `lib/core/platform/platform_capabilities.dart`. Android-only tools explain their limitation on other platforms; ordinary catalog and PDF-reference features remain accessible. This does not claim full iOS or web support.
- Pull requests run Flutter analysis and tests without signing or publishing release APKs.
