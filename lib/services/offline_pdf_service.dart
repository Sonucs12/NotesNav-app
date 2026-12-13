import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/note_models.dart';

/// Stores downloaded PDFs inside the app's private documents directory so
/// premium notes remain available offline inside NotesNav without creating
/// a shareable `.pdf` file in the phone's public Downloads folder.
class OfflinePdfService {
  static const _folderName = 'offline_notes';
  static const _indexName = 'index.json';

  Future<Directory> _dir() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, _folderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _dir();
    return File(p.join(dir.path, _indexName));
  }

  Future<List<OfflineNoteMeta>> listOfflineNotes() async {
    final file = await _indexFile();
    if (!await file.exists()) return const [];
    try {
      final raw = jsonDecode(await file.readAsString()) as List<dynamic>;
      final items = raw
          .whereType<Map<String, dynamic>>()
          .map(OfflineNoteMeta.fromJson)
          .where((item) => File(item.filePath).existsSync())
          .toList();
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<OfflineNoteMeta?> getOfflineNote(String noteId) async {
    final all = await listOfflineNotes();
    for (final item in all) {
      if (item.id == noteId) return item;
    }
    return null;
  }

  Future<OfflineNoteMeta> saveNoteOffline(PdfNote note) async {
    final url = note.resolvedPdfUrl;
    if (url == null || url.isEmpty) {
      throw Exception('No downloadable PDF URL is attached to this note.');
    }

    final response = await http.get(Uri.parse(url));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Failed to download PDF (HTTP ${response.statusCode}).');
    }

    final bytes = response.bodyBytes;
    if (bytes.length < 4 ||
        String.fromCharCodes(bytes.sublist(0, 4)) != '%PDF') {
      throw Exception(
        'This file is hosted behind a web viewer page (e.g. Google Drive) and cannot be saved offline directly.',
      );
    }

    final dir = await _dir();
    final safeId = note.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final outFile = File(p.join(dir.path, '$safeId.pdf'));
    await outFile.writeAsBytes(bytes, flush: true);

    final meta = OfflineNoteMeta(
      id: note.id,
      title: note.title,
      isPremium: note.isPremium,
      filePath: outFile.path,
      sizeBytes: bytes.length,
      savedAtIso: DateTime.now().toIso8601String(),
    );

    final existing = (await listOfflineNotes())
        .where((item) => item.id != note.id)
        .toList();
    existing.insert(0, meta);

    final idx = await _indexFile();
    await idx.writeAsString(
      jsonEncode(existing.map((e) => e.toJson()).toList()),
      flush: true,
    );
    return meta;
  }

  Future<void> removeOfflineNote(String noteId) async {
    final existing = await listOfflineNotes();
    final remaining = <OfflineNoteMeta>[];
    for (final item in existing) {
      if (item.id == noteId) {
        final f = File(item.filePath);
        if (await f.exists()) await f.delete();
      } else {
        remaining.add(item);
      }
    }
    final idx = await _indexFile();
    await idx.writeAsString(
      jsonEncode(remaining.map((e) => e.toJson()).toList()),
      flush: true,
    );
  }
}
