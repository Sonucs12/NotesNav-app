import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

typedef StudioPickedFile = ({String name, String path});

/// Native Android document picker and PDF export. No additional plugins.
class StudioFiles {
  static const channel = MethodChannel('notesnav/studio_files');

  static Future<List<StudioPickedFile>> pick({required bool images, bool multiple = false}) async {
    final rows = await channel.invokeListMethod<dynamic>('pick', {
      'kind': images ? 'images' : 'json',
      'multiple': images && multiple,
    });
    return [
      for (final row in rows ?? [])
        (name: (row as Map)['name'] as String, path: row['path'] as String),
    ];
  }

  static Future<bool> exportPdf(String path, String fileName) async =>
    await channel.invokeMethod<bool>('exportPdf', {'path': path, 'name': fileName}) ?? false;

  static Future<void> sharePdf(String path) =>
    channel.invokeMethod<void>('sharePdf', {'path': path});

  static Future<void> sharePdfs(List<String> paths) =>
    channel.invokeMethod<void>('sharePdfs', {'paths': paths});

  /// Temporary imports are removed once copied to the persistent draft.
  static Future<void> release(StudioPickedFile file) async {
    if (p.basename(p.dirname(p.dirname(file.path))) != 'studio_imports') return;
    try {
      await Directory(p.dirname(file.path)).delete(recursive: true);
    } on FileSystemException { /* Already removed. */ }
  }
}
