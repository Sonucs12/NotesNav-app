import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../core/utils/account_scope.dart';
import '../features/library_space/library_store.dart';
import '../models/note_models.dart';
import 'web_resource_search.dart';

/// Account-scoped successful PDF opens. No query text or PDF bytes are stored.
class WebPdfRecents {
  WebPdfRecents(String? uid) : key = 'notesnav_web_recent_v1:${accountStorageScope(uid)}';
  final String key;
  static final _writes = <String, Future<void>>{};
  Future<List<LibraryEntry>> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List).map((row) => LibraryEntry.fromJson(row as Map))
        .where((e) => e.id.startsWith('web-') && WebResource.validUrl(e.uri ?? '')).toList();
    } catch (_) { return []; }
  }

  Future<List<LibraryEntry>> _update(List<LibraryEntry> Function(List<LibraryEntry>) change,
      bool Function() active) {
    final previous = _writes[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      final rows = await load();
      if (!active()) return rows;
      final updated = change(rows);
      final pinned = updated.where((e) => e.recentPinnedAt > 0).toList();
      final recent = updated.where((e) => e.recentPinnedAt == 0).toList()
        ..sort((a,b) => b.opened.compareTo(a.opened));
      final result = [...pinned, ...recent.take(50)];
      if (active()) {
        final prefs = await SharedPreferences.getInstance();
        if (active()) await prefs.setString(key, jsonEncode(result.map((e) => e.toJson()).toList()));
      }
      return result;
    });
    _writes[key] = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<List<LibraryEntry>> remember(PdfNote note, int size, bool Function() active) =>
    _update((rows) {
      final url = note.resolvedPdfUrl;
      if (url == null || !WebResource.validUrl(url) || !note.id.startsWith('web-')) return rows;
      final old = rows.where((e) => e.id == note.id).firstOrNull;
      final now = DateTime.now().millisecondsSinceEpoch;
      return [for (final row in rows) if (row.id != note.id) row,
        LibraryEntry(id: note.id, parent: note.isPyq ? 'pyq' : '', name: note.title,
          uri: url, size: size > 0 ? size : old?.size ?? 0,
          added: old?.added ?? now, opened: now, recentPinnedAt: old?.recentPinnedAt ?? 0)];
    }, active);

  Future<List<LibraryEntry>> togglePin(String id, bool Function() active) =>
    _update((rows) => [for (final e in rows) e.id == id
      ? e.copy(recentPinnedAt: e.recentPinnedAt > 0 ? 0 : DateTime.now().microsecondsSinceEpoch)
      : e], active);

  Future<List<LibraryEntry>> remove(String id, bool Function() active) =>
    _update((rows) => rows.where((e) => e.id != id).toList(), active);

  static PdfNote noteFor(LibraryEntry e) => PdfNote(id: e.id, title: e.name,
    filePath: e.uri ?? '', isPyq: e.parent == 'pyq', subjectId: 'external-web',
    subjectName: 'Web resources', semesterId: 'external', semesterName: 'External');
}
