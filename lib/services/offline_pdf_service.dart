import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/note_models.dart';
import 'app_errors.dart';

/// Stores downloaded PDFs inside the app's private documents directory so
/// premium notes remain available offline inside NotesNav without creating
/// a shareable `.pdf` file in the phone's public Downloads folder.
class OfflinePdfService {
  static const _folderName = 'offline_notes';
  static const _indexName = 'index.json';

  /// Active offline downloads keyed by `note.id`. Value is `0.0..1.0` when
  /// content length is known, or `null` while connecting / unknown length.
  static final ValueNotifier<Map<String, double?>> downloadProgress =
      ValueNotifier<Map<String, double?>>(const {});

  static bool isDownloading(String noteId) =>
      downloadProgress.value.containsKey(noteId);

  static void _setProgress(String noteId, double? progress) {
    final next = Map<String, double?>.from(downloadProgress.value);
    next[noteId] = progress;
    downloadProgress.value = next;
  }

  static void _clearProgress(String noteId) {
    if (!downloadProgress.value.containsKey(noteId)) return;
    final next = Map<String, double?>.from(downloadProgress.value);
    next.remove(noteId);
    downloadProgress.value = next;
  }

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
      throw const AppFailure('This note has no downloadable PDF.');
    }

    _setProgress(note.id, null);
    final client = http.Client();
    try {
      var uri = Uri.parse(url);
      var streamed = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 30));

      final contentType = streamed.headers['content-type']?.toLowerCase() ?? '';
      if (streamed.statusCode >= 200 &&
          streamed.statusCode < 300 &&
          contentType.contains('text/html') &&
          url.contains('drive.google.com')) {
        final html = await streamed.stream.bytesToString();
        final confirmMatch =
            RegExp(r'confirm=([0-9A-Za-z_-]+)').firstMatch(html);
        final uuidMatch = RegExp(r'uuid=([0-9A-Za-z_-]+)').firstMatch(html);
        final idMatch = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(url);
        if (idMatch != null) {
          final confirm = confirmMatch?.group(1) ?? 't';
          final uuidPart =
              uuidMatch != null ? '&uuid=${uuidMatch.group(1)}' : '';
          uri = Uri.parse(
            'https://drive.usercontent.google.com/download?id=${idMatch.group(1)}&export=download&confirm=$confirm$uuidPart',
          );
          streamed = await client
              .send(http.Request('GET', uri))
              .timeout(const Duration(seconds: 30));
        }
      }

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        throw const AppFailure(
          'Could not download this PDF. Check access and try again.',
        );
      }

      final total = streamed.contentLength;
      final totalBytes = (total != null && total > 0) ? total : null;

      final dir = await _dir();
      final safeId = note.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final outFile = File(p.join(dir.path, '$safeId.pdf'));
      final partFile = File('${outFile.path}.part');
      if (await partFile.exists()) await partFile.delete();

      final sink = partFile.openWrite();
      final headerBytes = <int>[];
      var received = 0;
      var lastUi = DateTime.fromMillisecondsSinceEpoch(0);

      try {
        await for (final chunk
            in streamed.stream.timeout(const Duration(seconds: 30))) {
          if (headerBytes.length < 4) {
            final need = 4 - headerBytes.length;
            headerBytes.addAll(chunk.take(need));
            if (headerBytes.length >= 4 &&
                String.fromCharCodes(headerBytes.sublist(0, 4)) != '%PDF') {
              throw const AppFailure(
                'This PDF cannot be saved offline from its current link.',
              );
            }
          }
          sink.add(chunk);
          received += chunk.length;

          final now = DateTime.now();
          if (now.difference(lastUi).inMilliseconds >= 100) {
            lastUi = now;
            _setProgress(
              note.id,
              totalBytes != null ? (received / totalBytes).clamp(0.0, 1.0) : null,
            );
          }
        }
        await sink.flush();
        await sink.close();
      } catch (e) {
        await sink.close();
        if (await partFile.exists()) await partFile.delete();
        rethrow;
      }

      if (headerBytes.length < 4 ||
          String.fromCharCodes(headerBytes.sublist(0, 4)) != '%PDF') {
        if (await partFile.exists()) await partFile.delete();
        throw const AppFailure(
          'This PDF cannot be saved offline from its current link.',
        );
      }

      if (await outFile.exists()) await outFile.delete();
      await partFile.rename(outFile.path);

      final meta = OfflineNoteMeta(
        id: note.id,
        title: note.title,
        isPremium: note.isPremium,
        filePath: outFile.path,
        sizeBytes: received,
        savedAtIso: DateTime.now().toIso8601String(),
      ).withNote(note);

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
    } finally {
      client.close();
      _clearProgress(note.id);
    }
  }

  /// Enrich only existing index records; never redownload or resurrect files.
  Future<void> updateOfflineMetadata(Map<String, PdfNote> notes) async {
    if (notes.isEmpty) return;
    final idx = await _indexFile();
    final existing = await listOfflineNotes();
    final updated = [
      for (final item in existing)
        notes.containsKey(item.id) ? item.withNote(notes[item.id]!) : item,
    ];
    idx.writeAsStringSync(jsonEncode(updated.map((e) => e.toJson()).toList()), flush: true);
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
