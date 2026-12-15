import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/note_models.dart';
import 'app_errors.dart';
import 'premium_pdf_cipher.dart';

/// Stores downloaded PDFs inside the app's private documents directory so
/// premium notes remain available offline inside NotesNav without creating
/// a shareable `.pdf` file in the phone's public Downloads folder.
class OfflinePdfService {
  OfflinePdfService({this.userId, Future<Directory> Function()? documents,
    Future<Directory> Function()? temporary, Future<void>? previousCleanup,
    PremiumPdfCipher? cipher})
      : _documents = documents ?? getApplicationDocumentsDirectory,
        _temporary = temporary ?? getTemporaryDirectory,
        _previousCleanup = previousCleanup ?? Future<void>.value(),
        _cipher = cipher ?? PremiumPdfCipher.instance;

  final String? userId;
  final Future<Directory> Function() _documents;
  final Future<Directory> Function() _temporary;
  final Future<void> _previousCleanup;
  final PremiumPdfCipher _cipher;
  static int _nextSession = 0;
  final String sessionTag = '${DateTime.now().microsecondsSinceEpoch}-${_nextSession++}';
  final active = ValueNotifier<bool>(true);
  final _clients = <http.Client>{};
  Set<String>? _entitled;
  static const _folderName = 'offline_notes';
  static const _tempLimit = 100 * 1024 * 1024;
  static const _tempLifetime = Duration(days: 7);
  String get scope => userId == null ? 'guest' :
      'uid-${sha256.convert(utf8.encode(userId!))}';

  void requireActive() {
    if (!active.value) throw const AppFailure('Account changed. Open the PDF again.');
  }

  void setEntitlements(Iterable<PdfNote> notes) {
    _entitled = {for (final note in notes) ...[
      note.id, if (note.originalPdfId != null) note.originalPdfId!,
    ]};
  }

  bool _allowed(OfflineNoteMeta item) => !item.isPremium ||
      (userId != null && (_entitled == null || _entitled!.contains(item.id) ||
        _entitled!.contains(item.originalPdfId)));

  http.Client openClient() {
    requireActive();
    final client = http.Client();
    _clients.add(client);
    return client;
  }

  void closeClient(http.Client client) {
    _clients.remove(client);
    client.close();
  }

  Future<void> deactivate() async {
    if (!active.value) return;
    active.value = false;
    for (final client in _clients.toList()) {
      closeClient(client);
    }
    downloadProgress.value = const {};
    try {
      await _previousCleanup;
      final root = await _temporary();
      final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    } catch (_) {}
  }

  Future<Directory> temporaryDirectory() async {
    requireActive();
    await _previousCleanup;
    final root = await _temporary();
    requireActive();
    final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
    folder.createSync(recursive: true);
    pruneTemporary(folder);
    return folder;
  }

  void pruneTemporary(Directory folder, {String? keep}) {
    requireActive();
    if (!folder.existsSync()) return;
    final now = DateTime.now();
    final files = <({File file, FileStat stat})>[];
    for (final entity in folder.listSync(followLinks: false)) {
      if (entity is! File || !(entity.path.endsWith('.pdf') || entity.path.endsWith('.npdf'))) continue;
      final stat = entity.statSync();
      if (entity.path != keep && now.difference(stat.modified) >= _tempLifetime) {
        entity.deleteSync();
      } else {
        files.add((file: entity, stat: stat));
      }
    }
    files.sort((a,b) => a.stat.modified.compareTo(b.stat.modified));
    var total = files.fold<int>(0, (sum, item) => sum + item.stat.size);
    for (final item in files) {
      if (total <= _tempLimit) break;
      if (item.file.path == keep) continue;
      item.file.deleteSync();
      total -= item.stat.size;
    }
  }

  /// Old shared files have no recorded owner. Keep them intact but inaccessible
  /// to all new account scopes. No automatic ownership assignment.
  static Future<void> clearLegacyTemporary() async {
    try {
      final root = await getTemporaryDirectory();
      for (final name in ['pdf_cache', 'pdf_cache_v2']) {
        final legacy = Directory(p.join(root.path, name));
        if (legacy.existsSync()) legacy.deleteSync(recursive: true);
      }
    } catch (_) {}
  }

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
    requireActive();
    await _previousCleanup;
    final root = await _documents();
    requireActive();
    final dir = Directory(p.join(root.path, _folderName, scope));
    dir.createSync(recursive: true);
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _dir();
    return File(p.join(dir.path, _indexName));
  }

  List<OfflineNoteMeta> _readIndex(File file) {
    if (!file.existsSync()) return [];
    try {
      final raw = jsonDecode(file.readAsStringSync()) as List<dynamic>;
      return raw.whereType<Map<String, dynamic>>()
          .map(OfflineNoteMeta.fromJson)
          .where((item) => p.isWithin(file.parent.path, item.filePath) &&
              File(item.filePath).existsSync()).toList();
    } catch (_) {
      return [];
    }
  }

  void _writeIndex(File file, List<OfflineNoteMeta> items) {
    requireActive();
    file.writeAsStringSync(jsonEncode(items.map((e) => e.toJson()).toList()), flush: true);
  }

  Future<List<OfflineNoteMeta>> listOfflineNotes() async {
    if (!active.value) return [];
    final file = await _indexFile();
    if (!active.value) return [];
    return _readIndex(file).where(_allowed).toList();
  }

  Future<OfflineNoteMeta?> getOfflineNote(String noteId) async {
    final all = await listOfflineNotes();
    for (final item in all) {
      if (item.id == noteId) return item;
    }
    return null;
  }

  void _requirePremiumOwner() {
    requireActive();
    if (userId == null) throw const AppFailure('Sign in to open premium notes.');
  }

  /// New premium cache files contain only authenticated ciphertext.
  Future<void> writePremiumFile(File file, String noteId, Uint8List bytes) async {
    _requirePremiumOwner();
    final encrypted = await _cipher.encrypt(bytes, scope, noteId);
    requireActive();
    final part = File('${file.path}.$sessionTag.encrypted.part');
    try {
      part.writeAsBytesSync(encrypted, flush: true);
      part.renameSync(file.path);
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  Future<Uint8List> readPremiumFile(File file, String noteId,
      {bool migrateLegacy = false}) async {
    _requirePremiumOwner();
    if (migrateLegacy) {
      final idx = await _indexFile();
      requireActive();
      final indexed = _readIndex(idx).any((item) => item.id == noteId &&
          p.equals(item.filePath, file.path) && _allowed(item));
      if (!indexed) throw const AppFailure('This saved PDF does not belong to this account.');
    } else {
      final root = await _temporary();
      requireActive();
      final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
      if (!p.isWithin(folder.path, file.path)) {
        throw const AppFailure('This cached PDF does not belong to this account.');
      }
    }
    if (await file.length() > PremiumPdfCipher.maxPdfBytes + PremiumPdfCipher.overhead) {
      throw const AppFailure('Premium PDF exceeds the 32 MB viewer limit.');
    }
    final bytes = await file.readAsBytes();
    requireActive();
    if (migrateLegacy && PremiumPdfCipher.isPdf(bytes)) {
      // Existing account-scoped files are converted atomically on first open.
      await writePremiumFile(file, noteId, bytes);
      requireActive();
      return bytes;
    }
    final plain = await _cipher.decrypt(bytes, scope, noteId);
    requireActive();
    return plain;
  }

  Future<OfflineNoteMeta> saveNoteOffline(PdfNote note, {Uint8List? premiumBytes}) async {
    requireActive();
    if (note.isPremium && (userId == null || _entitled == null ||
        !(_entitled!.contains(note.id) || _entitled!.contains(note.originalPdfId)))) {
      throw const AppFailure('Sign in with the account that purchased this PDF.');
    }
    if (isDownloading(note.id)) throw const AppFailure('This PDF is already downloading.');
    if (note.isPremium && premiumBytes != null) {
      _setProgress(note.id, null);
      try {
        final dir = await _dir();
        final safeId = sha256.convert(utf8.encode(note.id)).toString();
        final file = File(p.join(dir.path, '$safeId.npdf'));
        await writePremiumFile(file, note.id, premiumBytes);
        return _recordSaved(note, file, premiumBytes.length);
      } finally {
        if (active.value) _clearProgress(note.id);
      }
    }
    final url = note.resolvedPdfUrl;
    if (url == null || url.isEmpty) {
      throw const AppFailure('This note has no downloadable PDF.');
    }

    _setProgress(note.id, null);
    final client = openClient();
    File? partial;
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
      final safeId = sha256.convert(utf8.encode(note.id)).toString();
      final outFile = File(p.join(dir.path, note.isPremium ? '$safeId.npdf' : '$safeId.pdf'));
      final partFile = File('${outFile.path}.$sessionTag.part');
      partial = partFile;
      if (await partFile.exists()) await partFile.delete();

      final premiumBuffer = note.isPremium ? BytesBuilder(copy: false) : null;
      final sink = note.isPremium ? null : partFile.openWrite();
      final headerBytes = <int>[];
      var received = 0;
      var lastUi = DateTime.fromMillisecondsSinceEpoch(0);

      try {
        await for (final chunk
            in streamed.stream.timeout(const Duration(seconds: 30))) {
          requireActive();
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
          if (premiumBuffer != null && received + chunk.length > PremiumPdfCipher.maxPdfBytes) {
            throw const AppFailure('Premium PDF exceeds the 32 MB viewer limit.');
          }
          premiumBuffer?.add(chunk);
          sink?.add(chunk);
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
        await sink?.flush();
        await sink?.close();
      } catch (e) {
        await sink?.close();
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

      requireActive();
      if (premiumBuffer != null) {
        await writePremiumFile(outFile, note.id, premiumBuffer.takeBytes());
      } else {
        if (outFile.existsSync()) outFile.deleteSync();
        partFile.renameSync(outFile.path);
      }
      return _recordSaved(note, outFile, received);
    } finally {
      closeClient(client);
      try { if (partial?.existsSync() == true) partial!.deleteSync(); } catch (_) {}
      if (active.value) _clearProgress(note.id);
    }
  }

  OfflineNoteMeta _recordSaved(PdfNote note, File outFile, int size) {
    requireActive();
    final idx = File(p.join(outFile.parent.path, _indexName));
    final previous = _readIndex(idx);
    final meta = OfflineNoteMeta(
      id: note.id, title: note.title, isPremium: note.isPremium,
      filePath: outFile.path, sizeBytes: size,
      savedAtIso: DateTime.now().toIso8601String(),
    ).withNote(note);
    _writeIndex(idx, [meta, ...previous.where((item) => item.id != note.id)]);
    for (final item in previous.where((item) => item.id == note.id && item.filePath != outFile.path)) {
      try { File(item.filePath).deleteSync(); } catch (_) {}
    }
    return meta;
  }

  /// Enrich only existing index records; never redownload or resurrect files.
  Future<void> updateOfflineMetadata(Map<String, PdfNote> notes) async {
    if (notes.isEmpty) return;
    final idx = await _indexFile();
    requireActive();
    final existing = _readIndex(idx);
    final updated = [
      for (final item in existing)
        notes.containsKey(item.id) ? item.withNote(notes[item.id]!) : item,
    ];
    _writeIndex(idx, updated);
  }

  /// Count the actual saved PDF bytes for this account only, including
  /// encrypted files and any orphaned PDFs. Viewer cache is separate.
  Future<({int count, int bytes})> storageUsage() async {
    final folder = await _dir();
    requireActive();
    var count = 0;
    var bytes = 0;
    for (final entity in folder.listSync(followLinks: false)) {
      if (entity is File && (entity.path.endsWith('.pdf') || entity.path.endsWith('.npdf'))) {
        count++;
        bytes += entity.lengthSync();
      }
    }
    return (count: count, bytes: bytes);
  }

  /// Delete only this account's saved-download directory. Reject clearing
  /// during active downloads, so no in-flight save can recreate deleted files.
  Future<void> clearOfflineNotes() async {
    final folder = await _dir();
    requireActive();
    if (downloadProgress.value.isNotEmpty) {
      throw const AppFailure('Finish active downloads before clearing storage.');
    }
    folder.deleteSync(recursive: true);
  }

  Future<void> removeOfflineNote(String noteId) async {
    final idx = await _indexFile();
    requireActive();
    final existing = _readIndex(idx);
    for (final item in existing) {
      if (item.id == noteId && _allowed(item)) {
        final file = File(item.filePath);
        if (file.existsSync()) file.deleteSync();
      }
    }
    _writeIndex(idx, existing.where((item) => item.id != noteId || !_allowed(item)).toList());
  }
}
