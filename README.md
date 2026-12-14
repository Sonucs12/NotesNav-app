# NotesNav Mobile App (Flutter — Android & iOS)

Built with the **DeviceStream** Material 3 UI (`#00897B` Teal seed, `CardThemeData` 16px rounded cards, `SectionCard`, `PageBody`, `NavigationBar` / `NavigationRail`, and `light`/`dark`/`system` theme) and connected directly to your **existing NotesNav Firebase** (`universities`, `branches`, `semesters`, `subjects`, `pdfNotes`, `purchases`, `users`).

## Features
- **Explore**: Browse NotesNav PDFs by University → Branch → Semester → Subject, with instant title search and in-memory caching.
- **My Purchases**: Shows all premium notes granted or purchased for your signed-in NotesNav account (synced with Web).
- **Offline Library**: Saves unlocked PDFs into **private app storage** (`getApplicationDocumentsDirectory()/offline_notes`) so students can read offline without a shareable `.pdf` file in their Downloads folder.
- **In-App PDF Reader**: Renders PDFs via `pdfrx`.
- **Premium Unlock Sheet**: Shows UPI payment details, UPI deep-link button, and WhatsApp / Email contact buttons.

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

### Google sign-in on Android

In the existing Firebase project, enable Google under Authentication → Sign-in method. Register Android package `com.example.notesnav_app` and the SHA-1 and SHA-256 fingerprints of the permanent release certificate (shown in the GitHub Actions Android job summary after signing). Use the OAuth **Web application** client ID from the same project, not the Android client ID. Set repository Actions variable or secret `GOOGLE_WEB_CLIENT_ID` to that ID (ends in `.apps.googleusercontent.com`), then rebuild. Local builds can pass `--dart-define=GOOGLE_WEB_CLIENT_ID=...`. Do not use a client secret or replace the permanent signing key.
