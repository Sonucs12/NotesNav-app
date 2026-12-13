import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase options for the existing NotesNav Firebase project.
///
/// Recommended setup:
///   1. Install FlutterFire CLI: `dart pub global activate flutterfire_cli`
///   2. Run `flutterfire configure` inside `notesnav_app/` to overwrite this file
///      with your exact Android + iOS Firebase app IDs.
///
/// Or pass `--dart-define=FIREBASE_API_KEY=...` etc. at build time.
class DefaultFirebaseOptions {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _messagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _storageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _androidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  static bool get isConfigured =>
      _apiKey.isNotEmpty && _projectId.isNotEmpty && _androidAppId.isNotEmpty;

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Use the NotesNav web app for Web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return const FirebaseOptions(
          apiKey: _apiKey,
          appId: _androidAppId,
          messagingSenderId: _messagingSenderId,
          projectId: _projectId,
          storageBucket: _storageBucket,
        );
      case TargetPlatform.iOS:
        // No `const` here: `isNotEmpty` is not allowed in a constant.
        return FirebaseOptions(
          apiKey: _apiKey,
          appId: _iosAppId.isNotEmpty ? _iosAppId : _androidAppId,
          messagingSenderId: _messagingSenderId,
          projectId: _projectId,
          storageBucket: _storageBucket,
        );
      default:
        return const FirebaseOptions(
          apiKey: _apiKey,
          appId: _androidAppId,
          messagingSenderId: _messagingSenderId,
          projectId: _projectId,
          storageBucket: _storageBucket,
        );
    }
  }
}
