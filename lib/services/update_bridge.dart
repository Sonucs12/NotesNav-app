import 'dart:io';

import 'package:flutter/services.dart';

/// Native Android update operations. Network checks fail closed.
class UpdateBridge {
  static const _channel = MethodChannel('notesnav/update');

  static Future<bool> isMetered() async {
    if (!Platform.isAndroid) return true;
    return await _channel.invokeMethod<bool>('isMetered') ?? true;
  }

  static Future<int> startDownload(String url, {required bool mobileData}) async {
    final id = await _channel.invokeMethod<int>('startDownload', {
      'url': url,
      'mobileData': mobileData,
    });
    if (id == null) throw const FileSystemException('Could not start download.');
    return id;
  }

  static Future<int?> existingDownload(String url) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<int>('existingDownload', url);
  }

  static Future<Map<Object?, Object?>> downloadState(int id) async =>
      await _channel.invokeMapMethod<Object?, Object?>('downloadState', id) ??
      const {};

  static Future<void> cancelDownload(int id) =>
      _channel.invokeMethod<void>('cancelDownload', id);

  /// False means Android opened the unknown-app installation settings.
  static Future<bool> installApk(String path) async =>
      await _channel.invokeMethod<bool>('installApk', path) ?? false;
}
