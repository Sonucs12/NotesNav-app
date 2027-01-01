import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';

import '../models/studio_models.dart';

/// A JSON file shared from another app.
class SharedStudioJson {
  const SharedStudioJson({required this.name, required this.text, this.markdown = false});
  final String name, text;
  final bool markdown;

  Future<StudioMode?> detectMode() async {
    final mode = await detectStudioMode(text);
    if (mode != null) return mode;
    if ((markdown || RegExp(r'\.(md|markdown)$', caseSensitive: false).hasMatch(name) ||
        name == 'Shared text') && isStudioMarkdown(text)) return StudioMode.notes;
    return null;
  }
}

class StudioShareReceiver {
  static const channel = MethodChannel('notesnav/studio_share');

  static Future<SharedStudioJson?> take() async {
    final value = await channel.invokeMapMethod<String, dynamic>('take');
    if (value == null) return null;
    return SharedStudioJson(
      name: value['name'] as String? ?? 'Shared JSON',
      text: value['text'] as String? ?? '',
      markdown: value['markdown'] == 'true',
    );
  }
}

bool isStudioMarkdown(String raw) {
  final text = raw.trimLeft();
  return text.isNotEmpty && !RegExp(r'^(?:\{|\[\s*(?:\{|\d|\])|\x60{3,}json\b)', caseSensitive: false).hasMatch(text);
}

/// The Studio mode that fits this JSON, or null when it cannot tell.
StudioMode? studioModeOf(String raw) {
  try {
    final text = raw.trim().replaceFirst(RegExp(r'^\uFEFF'), '').trim();
    if (RegExp(r'^(?:---\s*\n|#{1,6}\s|\x60{3,}(?:md|markdown)\s|\$\$|\\\[)', caseSensitive: false).hasMatch(text)) {
      return StudioMode.notes;
    }
    final unfenced = text
        .replaceFirst(RegExp(r'^\x60\x60\x60(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\x60\x60\x60\s*$'), '')
        .trim();
    final root = jsonDecode(unfenced);
    if (root is! Map) return null;
    if (root['questions'] is List) return StudioMode.pyq;
    final sections = root['sections'];
    if (sections is! List) return null;

    // Compact h2/p blocks are supported by BOTH notes and lab manuals.
    // Classify using actual document structure, not shared block syntax.
    final meta = root['meta'];
    final unit = meta is Map ? meta['unit']?.toString().trim() ?? '' : '';
    final title = meta is Map ? meta['title']?.toString() ?? '' : '';
    final subject = meta is Map ? meta['subject']?.toString() ?? '' : '';
    final experimentLabel = RegExp(
        r'^\s*(?:experiment|exp\.?|practical|lab)(?:\s*(?:no\.?|number))?\s*[:#.-]?\s*\d+\b',
        caseSensitive: false);
    final unitLabel = RegExp(r'^\s*(?:sample\s+)?unit\b', caseSensitive: false);
    final dividerTypes = {'unitdivider', 'unit_divider', 'divider', 'unitheader', 'unit_header'};
    var hasExperiment = false;
    var hasUnit = unit.isNotEmpty;
    final headings = <String>{};

    void inspect(Map block) {
      final type = block['type']?.toString().trim().toLowerCase();
      if (dividerTypes.contains(type)) {
        final label = block['label']?.toString() ?? '';
        hasExperiment |= experimentLabel.hasMatch(label);
        hasUnit |= unitLabel.hasMatch(label);
      }
      final heading = block['h2'] ?? (type == 'heading' || type == 'h2' ? block['text'] : null);
      if (heading is String) headings.add(heading.trim().toLowerCase());
    }

    for (final section in sections) {
      if (section is! Map) continue;
      inspect(section);
      final heading = section['heading'];
      if (heading is String) headings.add(heading.trim().toLowerCase());
      final blocks = section['blocks'];
      if (blocks is List) {
        for (final block in blocks) {
          if (block is Map) inspect(block);
        }
      }
    }
    if (hasExperiment) return StudioMode.lab;
    if (hasUnit) return StudioMode.notes;
    if (RegExp(r'\blab(?:oratory)?\s+manual\b', caseSensitive: false).hasMatch(title) ||
        RegExp(r'\b(?:lab|laboratory)\s*$', caseSensitive: false).hasMatch(subject)) {
      return StudioMode.lab;
    }
    // Legacy lab JSON without experiment banners can still be recognized by
    // its combined practical headings. A single heading is never enough.
    if (headings.contains('aim') &&
        (headings.contains('procedure') || headings.contains('algorithm')) &&
        headings.any((h) => RegExp(r'^(?:observation|result|output|conclusion)\b').hasMatch(h))) {
      return StudioMode.lab;
    }
    return StudioMode.notes;
  } catch (_) {
    return null;
  }
}

Future<StudioMode?> detectStudioMode(String raw) =>
    raw.length > 200000 ? compute(studioModeOf, raw) : Future.value(studioModeOf(raw));
