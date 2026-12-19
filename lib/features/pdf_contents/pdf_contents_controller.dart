import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pdf_heading_detector.dart';
import 'pdf_font_weight.dart';

class PdfContentsEntry {
  const PdfContentsEntry({required this.title, required this.page, required this.depth,
    this.rect, this.destination});
  final String title;
  final int page, depth;
  final PdfRect? rect;
  final PdfDest? destination;

  Map<String, dynamic> toJson() => {
    'title': title, 'page': page, 'depth': depth,
    if (rect != null) 'rect': [rect!.left, rect!.top, rect!.right, rect!.bottom],
  };

  static PdfContentsEntry fromJson(Map row) {
    final bounds = row['rect'] as List?;
    return PdfContentsEntry(title: row['title'] as String,
      page: row['page'] as int, depth: row['depth'] as int,
      rect: bounds == null ? null : PdfRect(
        (bounds[0] as num).toDouble(), (bounds[1] as num).toDouble(),
        (bounds[2] as num).toDouble(), (bounds[3] as num).toDouble()));
  }
}

class PdfContentsState {
  const PdfContentsState({this.entries = const [], this.scanned = 0, this.total = 0,
    this.running = false, this.finished = false, this.original = false,
    this.hasText = false, this.incomplete = false});
  final List<PdfContentsEntry> entries;
  final int scanned, total;
  final bool running, finished, original, hasText, incomplete;
}

/// Load only on demand. Never persist extracted premium headings.
class PdfContentsController {
  final state = ValueNotifier(const PdfContentsState());
  int _generation = 0;
  bool _disposed = false;
  PdfDocument? _document;
  bool get ready => !_disposed && _document != null;

  void attach(PdfDocument document) {
    if (identical(_document, document)) return;
    reset();
    _document = document;
  }

  void reset() {
    _generation++;
    _document = null;
    if (!_disposed) state.value = const PdfContentsState();
  }

  void cancel() {
    _generation++;
    if (!_disposed && state.value.running) {
      final old = state.value;
      state.value = PdfContentsState(entries: old.entries, scanned: old.scanned,
        total: old.total, hasText: old.hasText);
    }
  }

  void dispose() {
    _generation++;
    _disposed = true;
    _document = null;
    state.dispose();
  }

  Future<void> load({required String accountScope, required String? filePath,
    required bool protected}) async {
    final doc = _document;
    if (_disposed || doc == null || state.value.running || state.value.finished) return;
    final token = ++_generation;
    bool active() => !_disposed && token == _generation && identical(doc, _document);
    final total = doc.pages.length;
    state.value = PdfContentsState(running: true, total: total);
    final entries = <PdfContentsEntry>[];
    var scanned = 0, textPages = 0, failed = 0;
    var truncated = false;
    String? cacheId;
    try {
      try {
        final outline = await doc.loadOutline();
        if (!active()) return;
        void visit(List<PdfOutlineNode> nodes, int depth) {
          if (depth > 24) return;
          for (final node in nodes) {
            if (entries.length >= 2000) { truncated = true; return; }
            final dest = node.dest;
            final page = dest?.pageNumber;
            if (page != null && page >= 1 && page <= total && node.title.trim().isNotEmpty) {
              entries.add(PdfContentsEntry(title: node.title.trim(), page: page,
                depth: depth, destination: dest));
              visit(node.children, depth + 1);
            } else {
              visit(node.children, depth);
            }
          }
        }
        visit(outline, 0);
        if (entries.isNotEmpty) {
          state.value = PdfContentsState(entries: List.unmodifiable(entries), total: total,
            scanned: total, finished: true, original: true, incomplete: truncated);
          return;
        }
      } catch (_) {
        if (!active()) return;
      }
      if (!protected && filePath != null) {
        try {
          final digest = await sha256.bind(File(filePath).openRead()).first;
          if (!active()) return;
          cacheId = digest.toString();
          final cached = await _readCache(accountScope, cacheId, total);
          if (!active()) return;
          if (cached != null) {
            state.value = PdfContentsState(entries: cached, total: total, scanned: total,
              hasText: true, finished: true);
            return;
          }
        } catch (_) { if (!active()) return; }
      }
      final batch = <PdfHeadingPage>[];
      var inSection = false;
      for (var i = 0; i < total; i++) {
        if (!active()) return;
        try {
          final page = doc.pages[i];
          final text = await page.loadStructuredText(ensureLoaded: true);
          if (!active()) return;
          final plain = text.fullText;
          if (plain.trim().isNotEmpty) textPages++;
          final lines = <PdfHeadingLine>[];
          // Limit pathological page text; character bounds are in PDF coordinates.
          final limit = plain.length < 100000 ? plain.length : 100000;
          if (limit < plain.length) truncated = true;
          final sample = plain.substring(0,limit);
          for (final match in RegExp(r'[^\r\n]+').allMatches(sample)) {
            final line = match.group(0)!.trim();
            if (line.isEmpty || line.length > 500) continue;
            double? left, right, top, bottom;
            final heights = <double>[];
            for (var c = match.start; c < match.end && c < text.charRects.length; c++) {
              if (plain[c].trim().isEmpty) continue;
              final rect = text.charRects[c];
              if (rect.height <= 0 || !rect.height.isFinite || !rect.left.isFinite ||
                  !rect.right.isFinite || !rect.top.isFinite || !rect.bottom.isFinite) continue;
              left = left == null || rect.left < left ? rect.left : left;
              right = right == null || rect.right > right ? rect.right : right;
              top = top == null || rect.top > top ? rect.top : top;
              bottom = bottom == null || rect.bottom < bottom ? rect.bottom : bottom;
              heights.add(rect.height);
            }
            if (heights.isEmpty) continue;
            heights.sort();
            lines.add((text: line, height: heights[heights.length ~/ 2],
              left: left!, right: right!, top: top!, bottom: bottom!, boldFraction: null));
          }
          if (lines.isNotEmpty) {
            final weighted = await addPdfFontWeights(doc, i, lines);
            if (!active()) return;
            batch.add((page: i + 1, height: page.height, lines: weighted));
          }
        } catch (_) { failed++; }
        scanned = i+1;
        if (scanned % 4 == 0 || scanned == total) {
          if (!active()) return;
          final found = batch.isEmpty ? <DetectedPdfHeading>[] : await compute(
            detectPdfHeadingBatch, (pages: List<PdfHeadingPage>.of(batch),
              inSection: inSection, previousDepth: entries.isEmpty ? null : entries.last.depth));
          batch.clear();
          if (!active()) return;
          for (final item in found) {
            if (entries.length >= 2000) { truncated = true; break; }
            // Repeated running headers are not useful navigation entries.
            final recent = entries.isEmpty ? null : entries.last;
            if (recent != null && recent.title.toLowerCase() == item.title.toLowerCase() &&
                item.page - recent.page <= 1) continue;
            final section = isPdfSectionHeading(item.title);
            if (section) inSection = true;
            entries.add(PdfContentsEntry(title: item.title, page: item.page, depth: item.depth,
              rect: PdfRect(item.left,item.top,item.right,item.bottom)));
          }
          state.value = PdfContentsState(entries: List.unmodifiable(entries), scanned: scanned,
            total: total, running: true, hasText: textPages > 0, incomplete: truncated || failed > 0);
          // Yield to the PDF rendering and touch pipeline.
          await Future<void>.delayed(const Duration(milliseconds: 16));
        }
      }
      if (!active()) return;
      state.value = PdfContentsState(entries: List.unmodifiable(entries), scanned: scanned,
        total: total, finished: true, hasText: textPages > 0, incomplete: truncated || failed > 0);
      if (cacheId != null && entries.isNotEmpty && failed == 0 && !truncated) {
        unawaited(_writeCache(accountScope, cacheId, entries, active));
      }
    } catch (_) {
      if (active()) state.value = PdfContentsState(entries: List.unmodifiable(entries),
        scanned: scanned, total: total, finished: true, hasText: textPages > 0, incomplete: true);
    }
  }

  static String _key(String scope) => 'notesnav_pdf_contents_v4:$scope';
  static Future<List<PdfContentsEntry>?> _readCache(String scope, String id, int pages) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(scope));
    if (raw == null || raw.length > 1500000) return null;
    final all = jsonDecode(raw) as Map;
    final rows = all[id] as List?;
    if (rows == null || rows.length > 2000) return null;
    final entries = rows.map((row) => PdfContentsEntry.fromJson(row as Map)).toList();
    return entries.every((entry) => entry.page > 0 && entry.page <= pages &&
      entry.depth >= 0 && entry.depth <= 2) ? List.unmodifiable(entries) : null;
  }

  static Future<void> _writeCache(String scope, String id, List<PdfContentsEntry> entries,
      bool Function() active) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(scope);
      final raw = prefs.getString(key);
      final all = raw == null || raw.length > 1500000 ? <String,dynamic>{}
          : Map<String,dynamic>.from(jsonDecode(raw) as Map);
      all.remove(id);
      all[id] = entries.map((entry) => entry.toJson()).toList();
      while (all.length > 12) { all.remove(all.keys.first); }
      var encoded = jsonEncode(all);
      while (encoded.length > 1200000 && all.length > 1) {
        all.remove(all.keys.first);
        encoded = jsonEncode(all);
      }
      if (active() && encoded.length <= 1200000) await prefs.setString(key, encoded);
    } catch (_) { /* Cache failure must never block reading. */ }
  }
}
