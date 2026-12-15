import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Uses Android's own share picker; no network or sharing plugin required.
class AppShare {
  static const channel = MethodChannel('notesnav/share');
  static const downloadLink = 'https://notesnav.vercel.app/download-app?auto=1';
  static bool get supportsApk => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> shareLink() async {
    if (supportsApk) {
      await channel.invokeMethod<void>('shareLink');
    } else {
      await Clipboard.setData(const ClipboardData(text: downloadLink));
    }
  }

  static Future<void> shareApk() => channel.invokeMethod<void>('shareApk');
}
