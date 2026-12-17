import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/studio_models.dart';
import '../../../core/utils/account_scope.dart';

class StudioStorage {
  StudioStorage(this.userId, {Future<Directory> Function()? documents})
    : _documents = documents ?? getApplicationDocumentsDirectory;
  final Future<Directory> Function() _documents;
  final String? userId;
  Future<Directory>? _rootFuture;
  Future<void> _writes = Future.value();
  int _sequence = 0;
  Future<void> _savedWrites = Future.value();
  Future<List<StudioPdf>>? _savedCache;

  Future<Directory> get root => _rootFuture ??= () async {
    final base = await _documents();
    final scope = accountStorageScope(userId, uidPrefix: '');
    return Directory(p.join(base.path, 'pdf_studio_v1', scope)).create(recursive: true);
  }();

  Future<Map<StudioMode, StudioDraft>> loadDrafts() async {
    final file = File(p.join((await root).path, 'drafts.json'));
    try {
      final raw = await file.readAsString();
      return raw.length > 24000 ? await compute(_decodeDrafts, raw) : _decodeDrafts(raw);
    } catch (_) { return {}; }
  }

  Future<void> saveDrafts(Map<StudioMode, StudioDraft> drafts) {
    final snapshot = {for (final entry in drafts.entries) entry.key.name: entry.value.toJson()};
    final task = _writes.then((_) async {
      final file = File(p.join((await root).path, 'drafts.json'));
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(await compute(_encodeDrafts, snapshot), flush: true);
      await tmp.rename(file.path);
    });
    _writes = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<String> importImage(String source, String name) async {
    final ext = p.extension(name).toLowerCase();
    if (!['.png', '.jpg', '.jpeg', '.svg'].contains(ext)) {
      throw const FormatException('Select a PNG, JPEG or SVG image.');
    }
    final input = File(source);
    if (await input.length() > 12 * 1024 * 1024) {
      throw const FormatException('Each image must be smaller than 12 MB.');
    }
    final folder = await Directory(p.join((await root).path, 'images')).create(recursive: true);
    final destination = p.join(folder.path, '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}$ext');
    return (await input.copy(destination)).path;
  }

  Future<StudioPdf> savePdf({required File source, required StudioMode mode,
      required StudioDraft draft, required String fileName, required int pages}) {
    final snapshot = StudioDraft.fromJson(draft.toJson());
    final task = _savedWrites.then((_) => _savePdf(source: source, mode: mode,
      draft: snapshot, fileName: fileName, pages: pages));
    _savedWrites = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<StudioPdf> _savePdf({required File source, required StudioMode mode,
      required StudioDraft draft, required String fileName, required int pages}) async {
    final name = p.basename(fileName).replaceAll(RegExp(r'[^a-zA-Z0-9._ ()-]'), '_');
    final safeName = name.toLowerCase().endsWith('.pdf') && name.length > 4 ? name : 'NotesNav.pdf';
    final parent = await Directory(p.join((await root).path, 'saved')).create(recursive: true);
    final existing = await (_savedCache ??= _readSaved());
    final title = await compute(studioDocumentTitle, (mode: mode, json: draft.json));
    final matches = <StudioPdf>[];
    for (final item in existing.where((e) => e.mode == mode)) {
      if (item.fileName == safeName || (title.isNotEmpty &&
          item.documentTitle == title)) {
        matches.add(item);
      }
    }
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    final dir = await Directory(p.join(parent.path, id)).create();
    try {
      final file = await source.copy(p.join(dir.path, safeName));
      final created = DateTime.now().millisecondsSinceEpoch;
      final size = await file.length();
      final savedDraft = StudioDraft.fromJson(draft.toJson());
      final metadata = <String, dynamic>{
        'mode': mode.name, 'fileName': safeName, 'pages': pages, 'size': size,
        'createdAt': created, 'draft': savedDraft.toJson(), 'documentTitle': title,
      };
      final meta = File(p.join(dir.path, 'entry.json.tmp'));
      await meta.writeAsString(await compute(jsonEncode, metadata), flush: true);
      await meta.rename(p.join(dir.path, 'entry.json'));
      final pdf = StudioPdf(id: id, mode: mode, fileName: safeName, path: file.path,
        pages: pages, size: size, json: savedDraft.json, createdAt: created, draft: savedDraft, documentTitle: title);
      // Commit the complete new document before deleting replaced versions.
      final removed = <String>{};
      for (final old in matches) {
        try { await _deleteSaved(old); removed.add(old.id); } on FileSystemException { /* Keep any version that cannot be removed. */ }
      }
      _savedCache = Future.value(List.unmodifiable([pdf, ...existing.where((e) => !removed.contains(e.id))]));
      return pdf;
    } catch (_) { await dir.delete(recursive: true); rethrow; }
  }

  Future<List<StudioPdf>> list() async {
    await _savedWrites;
    return _savedCache ??= _readSaved();
  }

  Future<List<StudioPdf>> _readSaved() async {
    final dir = Directory(p.join((await root).path, 'saved'));
    if (!await dir.exists()) return [];
    final result = <StudioPdf>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      try {
        final raw = await File(p.join(entity.path, 'entry.json')).readAsString();
        final meta = raw.length > 24000 ? await compute(_decodeEntry, raw) : _decodeEntry(raw);
        final name = p.basename(meta['fileName'] as String);
        final file = File(p.join(entity.path, name));
        if (!await file.exists()) continue;
        final draft = StudioDraft.fromJson(Map<String, dynamic>.from(meta['draft'] as Map));
        final mode = StudioMode.values.byName(meta['mode'] as String);
        final storedTitle = meta['documentTitle'] as String?;
        final String title = storedTitle != null ? storedTitle : await compute<({StudioMode mode, String json}), String>(
          studioDocumentTitle, (mode: mode, json: draft.json));
        result.add(StudioPdf(id: p.basename(entity.path),
          mode: mode, fileName: name, path: file.path,
          pages: meta['pages'] as int, size: await file.length(),
          createdAt: meta['createdAt'] as int, json: draft.json, draft: draft, documentTitle: title));
      } catch (_) {}
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(result);
  }

  Future<void> remove(StudioPdf pdf) {
    final task = _savedWrites.then((_) async {
      await _deleteSaved(pdf);
      final cached = _savedCache;
      if (cached != null) _savedCache = Future.value(List.unmodifiable((await cached).where((e) => e.id != pdf.id)));
    });
    _savedWrites = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<void> _deleteSaved(StudioPdf pdf) async {
    if (!RegExp(r'^\d+-\d+$').hasMatch(pdf.id)) return;
    final dir = Directory(p.join((await root).path, 'saved', pdf.id));
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

Map<StudioMode, StudioDraft> _decodeDrafts(String raw) {
  final data = jsonDecode(raw) as Map;
  return {for (final mode in StudioMode.values)
    if (data[mode.name] is Map) mode: StudioDraft.fromJson(Map<String, dynamic>.from(data[mode.name] as Map))};
}
String _encodeDrafts(Map<String, Map<String, dynamic>> snapshot) => jsonEncode(snapshot);

Map<String, dynamic> _decodeEntry(String raw) => Map<String, dynamic>.from(jsonDecode(raw) as Map);

String studioDocumentTitle(({StudioMode mode, String json}) input) {
  try {
    final root = jsonDecode(input.json) as Map;
    final m = root['meta'] as Map;
    final subject = m['subject']?.toString().trim() ?? '';
    if (subject.isEmpty) return '';
    if (input.mode == StudioMode.pyq) {
      return '$subject|${m['year'] ?? ''}|${m['paperTitle'] ?? ''}';
    }
    final sections = root['sections'];
    final first = sections is List && sections.isNotEmpty && sections.first is Map
      ? (sections.first as Map)['heading'] : null;
    return '$subject|${m['unit'] ?? ''}|${m['title'] ?? first ?? ''}';
  } catch (_) { return ''; }
}
