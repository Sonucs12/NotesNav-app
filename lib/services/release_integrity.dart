import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _integrity = MethodChannel('notesnav/integrity');

/// One local startup check for official Android release builds. Other
/// platforms and development builds do not use the Android certificate gate.
Future<bool> checkReleaseIntegrity({
  @visibleForTesting bool? enforce,
  @visibleForTesting Future<bool?> Function()? verify,
}) async {
  if (!(enforce ?? (kReleaseMode && !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android))) {
    return true;
  }
  try {
    final result = await (verify?.call() ??
        _integrity.invokeMethod<bool>('isTrustedInstallation'))
        .timeout(const Duration(seconds: 3));
    return result == true;
  } catch (_) {
    return false;
  }
}
