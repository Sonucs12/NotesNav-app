import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';

import '../models/studio_models.dart';

/// A JSON file shared from another app.
class SharedStudioJson {
  const SharedStudioJson({required this.name, required this.text});
  final String name, text;
}

class StudioShareReceiver {
  static const channel = MethodChannel('notesnav/studio_share');

  static Future<SharedStudioJson?> take() async {
    final value = await channel.invokeMapMethod<String, dynamic>('take');
    if (value == null) return null;
    return SharedStudioJson(
      name: value['name'] as String? ?? 'Shared JSON',
      text: value['text'] as String? ?? '',
    );
  }
}

/// The Studio mode that fits this JSON, or null when it cannot tell.
StudioMode? studioModeOf(String raw) {
  try {
    final root = jsonDecode(raw);
    if (root is! Map) return null;
    if (root['questions'] is List) return StudioMode.pyq;
    final sections = root['sections'];
    if (sections is! List) return null;
    for (final section in sections) {
      if (section is! Map) continue;
      // Multi-unit notes use unit dividers too ("Unit 1"), so only an experiment divider means a lab manual.
      if (section['type'] == 'unitdivider' &&
          RegExp(r'^\s*(experiment|exp\b|practical|lab)', caseSensitive: false)
              .hasMatch(section['label']?.toString() ?? '')) return StudioMode.lab;
      final blocks = section['blocks'];
      if (blocks is List && blocks.any((b) => b is Map && (b.containsKey('p') || b.containsKey('h2')))) {
        return StudioMode.lab;
      }
    }
    return StudioMode.notes;
  } catch (_) {
    return null;
  }
}

Future<StudioMode?> detectStudioMode(String raw) =>
    raw.length > 200000 ? compute(studioModeOf, raw) : Future.value(studioModeOf(raw));
