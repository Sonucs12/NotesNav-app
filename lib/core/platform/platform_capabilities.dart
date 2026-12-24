import 'package:flutter/foundation.dart';

/// Native integrations currently shipped by NotesNav's Kotlin Android host.
/// Keep checks here so shared screens need not know about method channels.
class PlatformCapabilities {
  const PlatformCapabilities({required this.android});
  final bool android;

  static PlatformCapabilities get current => PlatformCapabilities(
    android: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );

  bool get pdfStudio => android;
  bool get focusMode => android;
  bool get deviceFiles => android;
  bool get nativeNotifications => android;
  bool get apkUpdates => android;

  static const studioUnavailable = 'Offline PDF Studio is currently available on Android.';
  static const focusUnavailable = 'Focus Mode app blocking is currently available on Android.';
  static const filesUnavailable = 'Linking and sharing device PDFs is currently available on Android. NotesNav and web PDF references still work.';
  static const updatesUnavailable = 'APK installation and in-app updates are available on Android.';
}
