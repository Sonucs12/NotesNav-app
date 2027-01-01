import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/note_models.dart';
import '../core/utils/account_scope.dart';
import 'app_errors.dart';
import 'premium_pdf_cipher.dart';
import 'pdf_transfer.dart';
import 'network_monitor.dart';

/// Stores downloaded PDFs inside the app's private documents directory so
/// premium notes remain available offline inside NotesNav without creating
/// a shareable `.pdf` file in the phone's public Downloads folder.
class OfflinePdfService {
  OfflinePdfService({this.userId, Future<Directory> Function()? documents,
    Future<Directory> Function()? temporary, Future<void>? previousCleanup,
    PremiumPdfCipher? cipher, Future<bool?> Function()? checkNetwork,
    Future<String> Function(PdfNote)? authorizePremium})
      : _documents = documents ?? getApplicationDocumentsDirectory,
        _temporary = temporary ?? getTemporaryDirectory,
        _previousCleanup = previousCleanup ?? Future<void>.value(),
        _cipher = cipher ?? PremiumPdfCipher.instance,
        _checkNetwork = checkNetwork ?? NetworkMonitor.instance.refresh,
        _authorizePremium = authorizePremium;

  final String? userId;
  final Future<Directory> Function() _documents;
  final Future<Directory> Function() _temporary;
  final Future<void> _previousCleanup;
  final PremiumPdfCipher _cipher;
  final Future<bool?> Function() _checkNetwork;
  final Future<String> Function(PdfNote)? _authorizePremium;
  final _accessInFlight = <String, Future<String>>{};

  /// Resolve only when a real transfer is needed. Do not persist access URLs.
  Future<String> resolveDownloadUrl(PdfNote note) async {
    requireNoteAccess(note);
    if (!note.isPremium) {
      final url = note.resolvedPdfUrl;
      if (url == null || url.isEmpty) throw const AppFailure('This note has no downloadable PDF.');
      return url;
    }
    if (userId == null) throw const AppFailure('Sign in to open premium notes.');
    final pending = _accessInFlight[note.id];
    if (pending != null) {
      final url = await pending;
      requireNoteAccess(note);
      return url;
    }
    final request = (_authorizePremium ?? _requestPremiumAccess)(note);
    _accessInFlight[note.id] = request;
    try {
      final url = await request;
      requireNoteAccess(note);
      return url;
    } finally {
      if (identical(_accessInFlight[note.id], request)) _accessInFlight.remove(note.id);
    }
  }

  Future<String> _requestPremiumAccess(PdfNote note) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != userId) throw const AppFailure('Sign in with the purchasing account.');
    final token = await user.getIdToken();
    requireActive();
    if (token == null || token.isEmpty) throw const AppFailure('Sign in again to verify PDF access.');
    const base = String.fromEnvironment('NOTESNAV_WEB_URL', defaultValue: 'https://notesnav.vercel.app');
    final uri = Uri.parse(base).resolve('/api/pdf/access').replace(queryParameters: {'pdfId': note.id});
    if (uri.scheme != 'https') throw const AppFailure('Secure PDF access is unavailable.');
    final client = openClient();
    try {
      final response = await client.get(uri, headers: {'Authorization': 'Bearer $token', 'Cache-Control': 'no-store'})
          .timeout(const Duration(seconds: 15));
      requireActive();
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AppFailure('Purchase or sign in again to access this PDF.');
      }
      if (response.statusCode != 200) throw const AppFailure('Could not verify PDF access. Try again.');
      final raw = jsonDecode(response.body);
      if (raw is! Map<String, dynamic>) throw const AppFailure('Invalid PDF access response.');
      final url = PdfNote.fromJson({...raw, 'id': note.id, 'title': note.title}).resolvedPdfUrl;
      if (url == null || Uri.tryParse(url)?.scheme != 'https') throw const AppFailure('Secure PDF link is unavailable.');
      return url;
    } finally { closeClient(client); }
  }

  Future<void> requireDownloadNetwork() async {
    final online = await _checkNetwork();
    requireActive();
    if (online == false) throw const AppFailure('No internet connection.');
  }
  static int _nextSession = 0;
  final String sessionTag = '${DateTime.now().microsecondsSinceEpoch}-${_nextSession++}';
  final active = ValueNotifier<bool>(true);
  final _clients = <http.Client>{};
  final _ownedTransfers = <String, PdfTransfer>{};
  final activeDownloads = ValueNotifier<List<PdfNote>>(const []);
  final savedIds = ValueNotifier<Set<String>>(const {});
  final savedRevision = ValueNotifier<int>(0);
  final _cancelledDownloads = <String>{};
  static const _foreground = MethodChannel('notesnav/pdf_downloads');

  static Timer? _notificationTimer;

  // One native notification publisher for all PDF lists and account services.
  static void _updateForeground({bool immediate = false}) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (immediate) {
      _notificationTimer?.cancel();
      _notificationTimer = null;
      _publishForeground();
    } else {
      _notificationTimer ??= Timer(const Duration(seconds: 1), () {
        _notificationTimer = null;
        _publishForeground();
      });
    }
  }

  static void _publishForeground() {
    final rows = <Map<String, Object?>>[];
    for (final entry in _transfers.entries) {
      final owner = _downloadOwners[entry.key];
      if (owner == null || !owner.active.value) continue;
      for (final note in owner.activeDownloads.value) {
        if (note.id != entry.key) continue;
        final transfer = entry.value;
        rows.add({
          'id': '${owner.sessionTag}:${note.id}',
          'title': note.title,
          'received': transfer.received,
          'total': transfer.total,
          'phase': transfer.phase.name,
        });
        break;
      }
    }
    unawaited(_foreground.invokeMethod<void>('setDownloads', rows)
      .catchError((Object _) {}));
  }
  static final _transfers = <String, PdfTransfer>{};
  Set<String>? _entitled;
  // Account-scoped catalog metadata, supplied by the existing shared cache.
  // No requests or timers are created by the offline service.
  final _catalogNotes = <String, PdfNote>{};
  final accessRevision = ValueNotifier<int>(0);

  PdfNote currentNote(PdfNote note) =>
      _catalogNotes[note.id] ?? _catalogNotes[note.originalPdfId] ?? note;

  bool _hasEntitlement(String id, String? originalId) =>
      userId != null && (_entitled == null ||
        _entitled!.contains(id) || _entitled!.contains(originalId));

  bool canUseNote(PdfNote note) {
    if (!active.value) return false;
    final current = currentNote(note);
    // Never use a stale free reader/download for a now-premium PDF, even
    // for purchasers: its next copy must use the encrypted premium path.
    if (current.isPremium && !note.isPremium) return false;
    return !note.isPremium || _hasEntitlement(note.id, current.originalPdfId ?? note.originalPdfId);
  }

  void requireNoteAccess(PdfNote note) {
    requireActive();
    if (!canUseNote(note)) {
      throw const AppFailure('PDF access has changed. Reopen it from the notes list.');
    }
  }
  static const _folderName = 'offline_notes';
  static const _tempLimit = 100 * 1024 * 1024;
  static const _tempLifetime = Duration(days: 7);
  String get scope => accountStorageScope(userId);

  void requireActive() {
    if (!active.value) throw const AppFailure('Account changed. Open the PDF again.');
  }

  void setEntitlements(Iterable<PdfNote> notes) {
    final next = {for (final note in notes) ...[
      note.id, if (note.originalPdfId != null) note.originalPdfId!,
    ]};
    if (setEquals(_entitled, next)) return;
    _entitled = next;
    _visibleIndex = null;
    accessRevision.value++;
    savedRevision.value++;
  }

  PdfNote? _catalogFor(OfflineNoteMeta item) =>
      _catalogNotes[item.id] ?? _catalogNotes[item.originalPdfId];

  bool _allowed(OfflineNoteMeta item) {
    final current = _catalogFor(item);
    if (!item.isPremium && current?.isPremium == true) return false;
    return !item.isPremium || _hasEntitlement(item.id, current?.originalPdfId ?? item.originalPdfId);
  }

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
    _cachedIndex = null;
    _visibleIndex = null;
    for (final entry in _ownedTransfers.entries) {
      entry.value.cancel();
      if (identical(_transfers[entry.key], entry.value)) {
        _transfers.remove(entry.key);
        _clearProgress(entry.key);
      }
    }
    _ownedTransfers.clear();
    _downloadOwners.removeWhere((_, owner) => identical(owner, this));
    _updateForeground(immediate: true);
    activeDownloads.value = const [];
    savedIds.value = const {};
    for (final client in _clients.toList()) {
      closeClient(client);
    }
    downloadProgress.value = const {};
    downloadActivity.value = false;
    try {
      await _previousCleanup;
      await _indexTail;
      final root = await _temporary();
      final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
      if (await folder.exists()) await folder.delete(recursive: true);
    } catch (_) {}
  }

  /// Read the existing viewer cache without a network request or new copy.
  Future<int> cachedPdfSize(PdfNote note) async {
    if (!canUseNote(note) || note.isPremium) return 0;
    try {
      final saved = await getOfflineNote(note.id);
      if (!active.value) return 0;
      if (saved != null) return await File(saved.filePath).length();
      final root = await _temporary();
      if (!active.value) return 0;
      final id = sha256.convert(utf8.encode(note.id)).toString();
      final file = File(p.join(root.path, 'pdf_cache_v3', scope, '$id.pdf'));
      return await file.exists() ? await file.length() : 0;
    } catch (_) { return 0; }
  }

  Future<Directory> temporaryDirectory() async {
    requireActive();
    await _previousCleanup;
    final root = await _temporary();
    requireActive();
    final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
    await folder.create(recursive: true);
    await pruneTemporary(folder);
    requireActive();
    return folder;
  }

  Future<void> pruneTemporary(Directory folder, {String? keep}) async {
    requireActive();
    if (!await folder.exists()) return;
    final now = DateTime.now();
    final files = <({File file, FileStat stat})>[];
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File || !(entity.path.endsWith('.pdf') || entity.path.endsWith('.npdf'))) continue;
      final stat = await entity.stat();
      if (entity.path != keep && now.difference(stat.modified) >= _tempLifetime) {
        requireActive();
        try { await entity.delete(); } on FileSystemException { continue; }
      } else {
        files.add((file: entity, stat: stat));
      }
    }
    files.sort((a,b) => a.stat.modified.compareTo(b.stat.modified));
    var total = files.fold<int>(0, (sum, item) => sum + item.stat.size);
    for (final item in files) {
      if (total <= _tempLimit) break;
      if (item.file.path == keep) continue;
      requireActive();
      try { await item.file.delete(); } on FileSystemException { continue; }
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
        if (await legacy.exists()) await legacy.delete(recursive: true);
      }
    } catch (_) {}
  }

  static const _indexName = 'index.json';

  /// Active offline downloads keyed by `note.id`. Value is `0.0..1.0` when
  /// content length is known, or `null` while connecting / unknown length.
  static final ValueNotifier<bool> downloadActivity = ValueNotifier(false);
  static final ValueNotifier<Map<String, double?>> downloadProgress =
      ValueNotifier<Map<String, double?>>(const {});

  // A transfer can change phase without changing its percentage.
  static final _listeners = <String, Set<VoidCallback>>{};
  static Set<String> _lastActive = {};
  static void listenToDownload(String id, VoidCallback listener) {
    if (_listeners.isEmpty) {
      _lastActive = downloadProgress.value.keys.toSet();
      downloadProgress.addListener(_dispatchDownloads);
    }
    (_listeners[id] ??= {}).add(listener);
  }

  static void stopListeningToDownload(String id, VoidCallback listener) {
    final callbacks = _listeners[id];
    if (callbacks == null) return;
    callbacks.remove(listener);
    if (callbacks.isEmpty) _listeners.remove(id);
    if (_listeners.isEmpty) {
      downloadProgress.removeListener(_dispatchDownloads);
      _lastActive = {};
    }
  }

  static String? _changedDownload;

  static void _publishProgress(String id, Map<String, double?> next) {
    final previous = _changedDownload;
    _changedDownload = id;
    try {
      downloadProgress.value = next;
      if (downloadActivity.value != next.isNotEmpty) {
        downloadActivity.value = next.isNotEmpty;
      }
    } finally {
      _changedDownload = previous;
    }
  }

  static void _dispatchDownloads() {
    final changed = _changedDownload;
    final active = downloadProgress.value.keys.toSet();
    final affected = changed == null ? {..._lastActive, ...active} : {changed};
    _lastActive = active;
    for (final id in affected) {
      final callbacks = _listeners[id];
      if (callbacks == null) continue;
      for (final listener in callbacks.toList()) {
        if (callbacks.contains(listener)) listener();
      }
    }
  }

  static PdfTransferPhase? downloadPhase(String noteId) => _transfers[noteId]?.phase;
  static ({int received, int? total}) downloadBytes(String noteId) {
    final transfer = _transfers[noteId];
    return (received: transfer?.received ?? 0, total: transfer?.total);
  }

  static final _downloadOwners = <String, OfflinePdfService>{};
  static OfflinePdfService? downloadOwner(String noteId) {
    final owner = _downloadOwners[noteId];
    return owner?.active.value == true ? owner : null;
  }
  static Object? downloadIdentity(String noteId) => _transfers[noteId];

  void cancelDownload(String noteId) {
    final transfer = _ownedTransfers[noteId];
    if (transfer == null || transfer.phase == PdfTransferPhase.finishing) return;
    _cancelledDownloads.add(noteId);
    transfer.cancel();
  }

  bool wasDownloadCancelled(String noteId) => _cancelledDownloads.contains(noteId);

  static void toggleDownloadPause(String noteId) => _transfers[noteId]?.togglePause();

  static bool isDownloading(String noteId) =>
      downloadProgress.value.containsKey(noteId);

  static void _setProgress(String noteId, double? progress) {
    final next = Map<String, double?>.from(downloadProgress.value);
    next[noteId] = progress;
    _publishProgress(noteId, next);
  }

  static void _clearProgress(String noteId) {
    if (!downloadProgress.value.containsKey(noteId)) return;
    final next = Map<String, double?>.from(downloadProgress.value);
    next.remove(noteId);
    _publishProgress(noteId, next);
  }

  Future<Directory> _dir() async {
    requireActive();
    await _previousCleanup;
    final root = await _documents();
    requireActive();
    final dir = Directory(p.join(root.path, _folderName, scope));
    await dir.create(recursive: true);
    requireActive();
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _dir();
    return File(p.join(dir.path, _indexName));
  }

  Future<void> _indexTail = Future.value();
  List<OfflineNoteMeta>? _cachedIndex, _visibleIndex;
  (String, int, DateTime, DateTime)? _stamp;

  Future<T> _serial<T>(Future<T> Function() action) {
    final task = _indexTail.then((_) => action());
    _indexTail = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }

  Future<(String, int, DateTime, DateTime)> _signature(File file) async {
    final stat = await file.stat();
    return (file.path, stat.size, stat.modified, (await file.parent.stat()).modified);
  }

  Future<List<OfflineNoteMeta>> _readIndex(File file, {bool verify = false}) async {
    final stamp = await _signature(file);
    requireActive();
    if (!verify && _cachedIndex != null && stamp == _stamp) return _cachedIndex!;
    final items = stamp.$2 <= 0 ? <OfflineNoteMeta>[] : await compute(_scanIndex, file.path);
    requireActive();
    _stamp = stamp;
    _visibleIndex = null;
    return _cachedIndex = List<OfflineNoteMeta>.unmodifiable(items);
  }

  Future<void> _writeIndex(File file, List<OfflineNoteMeta> items) async {
    requireActive();
    final temp = File('${file.path}.$sessionTag.tmp');
    try {
      final raw = items.length > 100 ? await compute(_encodeIndex, items) : _encodeIndex(items);
      await temp.writeAsString(raw, flush: true);
      requireActive();
      await temp.rename(file.path);
      _stamp = await _signature(file);
      requireActive();
      _cachedIndex = List.unmodifiable(items);
      _visibleIndex = null;
    } catch (_) {
      _stamp = null;
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
  }

  Future<List<OfflineNoteMeta>> listOfflineNotes() => _serial(() async {
    if (!active.value) return <OfflineNoteMeta>[];
    try {
      final all = await _readIndex(await _indexFile());
      if (!active.value) return <OfflineNoteMeta>[];
      final items = _visibleIndex ??= List<OfflineNoteMeta>.unmodifiable(all.where(_allowed));
      _publishSavedIds(items);
      return items;
    } catch (_) {
      if (!active.value) return <OfflineNoteMeta>[];
      rethrow;
    }
  });

  Future<OfflineNoteMeta?> getOfflineNote(String noteId) async {
    final all = await listOfflineNotes();
    for (final item in all) {
      if (item.id != noteId) continue;
      if (!await File(item.filePath).exists()) {
        _stamp = null;
        await listOfflineNotes();
        return null;
      }
      return active.value && _allowed(item) ? item : null;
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
      await part.writeAsBytes(encrypted, flush: true);
      requireActive();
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
      final all = await _serial(() => _readIndex(idx, verify: true));
      final indexed = all.any((item) => item.id == noteId &&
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

  void _publishSavedIds(List<OfflineNoteMeta> items) {
    final next = items.map((e) => e.id).toSet();
    if (!setEquals(savedIds.value, next)) savedIds.value = Set.unmodifiable(next);
  }

  Future<OfflineNoteMeta> saveNoteOffline(PdfNote note, {Uint8List? premiumBytes}) async {
    requireNoteAccess(note);
    if (note.isPremium && (userId == null || _entitled == null ||
        !(_entitled!.contains(note.id) || _entitled!.contains(note.originalPdfId)))) {
      throw const AppFailure('Sign in with the account that purchased this PDF.');
    }
    if (isDownloading(note.id)) throw const AppFailure('This PDF is already downloading.');
    _cancelledDownloads.remove(note.id);
    _downloadOwners[note.id] = this;
    _setProgress(note.id, null);
    activeDownloads.value = List.unmodifiable([...activeDownloads.value, note]);
    try {
      return await _saveNoteOffline(note, premiumBytes: premiumBytes);
    } finally {
      if (identical(_downloadOwners[note.id], this)) _downloadOwners.remove(note.id);
      if (active.value) {
        _clearProgress(note.id);
        activeDownloads.value = List.unmodifiable(activeDownloads.value.where((n) => n.id != note.id));
      }
    }
  }

  Future<OfflineNoteMeta> _saveNoteOffline(PdfNote note, {Uint8List? premiumBytes}) async {
    try {
      final existing = await getOfflineNote(note.id);
      if (existing != null) {
        return existing;
      }
      final cached = await _saveCachedCopy(note, premiumBytes);
      if (cached != null) {
        return cached;
      }
      await requireDownloadNetwork();
    } catch (_) {
      rethrow;
    }
    late final String url;
    try { url = await resolveDownloadUrl(note); }
    catch (_) { rethrow; }

    late final PdfTransfer transfer;
    transfer = PdfTransfer(
      openClient: openClient,
      closeClient: closeClient,
      requireActive: () => requireNoteAccess(note),
      onChanged: () {
        if (active.value && identical(_transfers[note.id], transfer)) {
          _setProgress(note.id, transfer.progress);
          _updateForeground();
        }
      },
    );
    _ownedTransfers[note.id] = transfer;
    _transfers[note.id] = transfer;
    _updateForeground(immediate: true);
    _setProgress(note.id, null);
    File? partial;
    try {
      final dir = await _dir();
      final safeId = sha256.convert(utf8.encode(note.id)).toString();
      final outFile = File(p.join(dir.path, note.isPremium ? '$safeId.npdf' : '$safeId.pdf'));
      final partFile = File('${outFile.path}.$sessionTag.part');
      partial = partFile;
      final result = await transfer.download(url, partial: partFile, premium: note.isPremium);
      requireNoteAccess(note);
      if (result.bytes != null) {
        await writePremiumFile(outFile, note.id, result.bytes!);
      } else {
        if (outFile.existsSync()) outFile.deleteSync();
        partFile.renameSync(outFile.path);
      }
      return await _recordSaved(note, outFile, result.length);
    } finally {
      try { if (partial != null && await partial.exists()) await partial.delete(); } catch (_) {}
      _ownedTransfers.remove(note.id);
      if (identical(_transfers[note.id], transfer)) {
        _transfers.remove(note.id);
      }
      if (active.value) _updateForeground(immediate: true);
    }
  }

  /// Reuse a complete account-scoped viewer cache. Never promote partials
  /// or write premium plaintext to disk.
  Future<OfflineNoteMeta?> _saveCachedCopy(PdfNote note, Uint8List? premiumBytes) async {
    final safeId = sha256.convert(utf8.encode(note.id)).toString();
    final filename = note.isPremium ? '$safeId.npdf' : '$safeId.pdf';
    final root = await _temporary();
    requireActive();
    final cached = File(p.join(root.path, 'pdf_cache_v3', scope, filename));
    final dir = await _dir();
    final out = File(p.join(dir.path, filename));
    final part = File('${out.path}.$sessionTag.cache.part');
    try {
      if (note.isPremium && premiumBytes != null) {
        await writePremiumFile(out, note.id, premiumBytes);
        return await _recordSaved(note, out, premiumBytes.length);
      }
      if (!await cached.exists()) return null;
      int size;
      if (note.isPremium) {
        try {
          size = (await readPremiumFile(cached, note.id)).length;
        } catch (_) {
          requireActive();
          return null;
        }
      } else {
        size = await cached.length();
        if (size < 4) return null;
        final head = await cached.openRead(0, 4).first;
        if (!PremiumPdfCipher.isPdf(head)) return null;
      }
      requireActive();
      await cached.copy(part.path);
      requireNoteAccess(note);
      part.renameSync(out.path);
      return await _recordSaved(note, out, size);
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  Future<OfflineNoteMeta> _recordSaved(PdfNote note, File outFile, int size) => _serial(() async {
    requireActive();
    final idx = File(p.join(outFile.parent.path, _indexName));
    final previous = await _readIndex(idx);
    if (!canUseNote(note)) {
      if (await outFile.exists()) await outFile.delete();
      requireNoteAccess(note);
    }
    final meta = OfflineNoteMeta(
      id: note.id, title: note.title, isPremium: note.isPremium,
      filePath: outFile.path, sizeBytes: size,
      savedAtIso: DateTime.now().toIso8601String(),
    ).withNote(note);
    final updated = [meta, ...previous.where((item) => item.id != note.id)];
    await _writeIndex(idx, updated);
    _publishSavedIds(updated.where(_allowed).toList());
    savedRevision.value++;
    for (final item in previous.where((item) => item.id == note.id && item.filePath != outFile.path)) {
      try { File(item.filePath).deleteSync(); } catch (_) {}
    }
    return meta;
  });

  /// Consume a shared catalog result. Hide stale free entries immediately,
  /// cancel transfers, then serialize file/index cleanup with existing saves.
  /// Approved users can download the new encrypted premium copy normally.
  Future<void> updateOfflineMetadata(Map<String, PdfNote> notes) {
    if (!active.value || notes.isEmpty) return Future.value();
    final changed = <String>{};
    final newlyPremium = <String>{};
    for (final entry in notes.entries) {
      final note = entry.value.withoutPremiumDelivery();
      for (final id in {entry.key, note.id, if (note.originalPdfId != null) note.originalPdfId!}) {
        final previous = _catalogNotes[id];
        if (previous?.isPremium != note.isPremium) {
          changed.add(id);
          if (note.isPremium) newlyPremium.add(id);
        }
        _catalogNotes[id] = note;
      }
    }
    if (changed.isNotEmpty) {
      _visibleIndex = null;
      for (final note in activeDownloads.value) {
        if (!canUseNote(note)) cancelDownload(note.id);
      }
      accessRevision.value++;
    }
    return _serial(() async {
      if (!active.value) return;
      final idx = await _indexFile();
      final existing = await _readIndex(idx);
      final updated = <OfflineNoteMeta>[];
      final purge = <String>{...newlyPremium};
      var modified = false;
      for (final item in existing) {
        final note = _catalogFor(item);
        if (!item.isPremium && note?.isPremium == true) {
          // Keep no plaintext saved copy of a now-premium note.
          purge.add(item.id);
          if (item.originalPdfId != null) purge.add(item.originalPdfId!);
          final file = File(item.filePath);
          if (await file.exists()) await file.delete();
          modified = true;
          continue;
        }
        final next = note == null ? item : item.withNote(note);
        if (jsonEncode(next.toJson()) != jsonEncode(item.toJson())) modified = true;
        updated.add(next);
      }
      if (purge.isNotEmpty) {
        final root = await _temporary();
        requireActive();
        final folder = Directory(p.join(root.path, 'pdf_cache_v3', scope));
        for (final id in purge) {
          final hash = sha256.convert(utf8.encode(id)).toString();
          final file = File(p.join(folder.path, '$hash.pdf'));
          if (await file.exists()) await file.delete();
        }
      }
      if (modified) await _writeIndex(idx, updated);
      _publishSavedIds(updated.where(_allowed).toList());
      if (modified || changed.isNotEmpty) savedRevision.value++;
    });
  }

  /// Count the actual saved PDF bytes for this account only, including
  /// encrypted files and any orphaned PDFs. Viewer cache is separate.
  Future<({int count, int bytes})> storageUsage() async {
    final folder = await _dir();
    requireActive();
    var count = 0;
    var bytes = 0;
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is File && (entity.path.endsWith('.pdf') || entity.path.endsWith('.npdf'))) {
        final stat = await entity.stat();
        if (stat.type == FileSystemEntityType.notFound) continue;
        count++;
        bytes += stat.size;
      }
    }
    return (count: count, bytes: bytes);
  }

  /// Delete only this account's saved-download directory. Reject clearing
  /// during active downloads, so no in-flight save can recreate deleted files.
  Future<void> clearOfflineNotes() => _serial(() async {
    final folder = await _dir();
    requireActive();
    if (downloadProgress.value.isNotEmpty) {
      throw const AppFailure('Finish active downloads before clearing storage.');
    }
    await folder.delete(recursive: true);
    _stamp = null;
    _cachedIndex = null;
    _visibleIndex = null;
    savedIds.value = const {};
    savedRevision.value++;
  });

  Future<void> removeOfflineNote(String noteId) => _serial(() async {
    final idx = await _indexFile();
    requireActive();
    final existing = await _readIndex(idx);
    for (final item in existing) {
      if (item.id == noteId && _allowed(item)) {
        final file = File(item.filePath);
        if (await file.exists()) await file.delete();
      }
    }
    final remaining = existing.where((item) => item.id != noteId || !_allowed(item)).toList();
    await _writeIndex(idx, remaining);
    _publishSavedIds(remaining.where(_allowed).toList());
    savedRevision.value++;
  });
}

String _encodeIndex(List<OfflineNoteMeta> items) =>
    jsonEncode(items.map((e) => e.toJson()).toList());

List<OfflineNoteMeta> _scanIndex(String path) {
  final file = File(path);
  try {
    final raw = jsonDecode(file.readAsStringSync()) as List<dynamic>;
    return raw.whereType<Map<String, dynamic>>().map(OfflineNoteMeta.fromJson)
      .where((item) => p.isWithin(file.parent.path, item.filePath) &&
        File(item.filePath).existsSync()).toList();
  } on FormatException {
    return [];
  } on TypeError {
    return [];
  }
}
