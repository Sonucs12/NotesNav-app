import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Bounded private cache for the account avatar, independent of offline PDFs.
class ProfilePhotoCache {
  ProfilePhotoCache({
    Future<Directory> Function()? directory,
    http.Client? client,
  }) : _directory = directory ?? getTemporaryDirectory,
       _client = client;

  static final instance = ProfilePhotoCache();
  final Future<Directory> Function() _directory;
  final http.Client? _client;
  final _pending = <String, Future<File?>>{};
  final _providers = <String, Set<ImageProvider<Object>>>{};
  static const _maxBytes = 5 * 1024 * 1024;
  static const maxEntries = 3;
  static const lifetime = Duration(days: 7);
  int _generation = 0;
  Future<void> _clearing = Future<void>.value();

  Future<Directory> _folder() async =>
      Directory(p.join((await _directory()).path, 'profile_photos'));

  /// Track only the decoded avatar images, not Flutter's entire image cache.
  void trackImage(File file, ImageProvider<Object> provider) {
    if (file.existsSync()) {
      (_providers[file.path] ??= {}).add(provider);
    }
  }

  void _evict(String path) {
    for (final provider in _providers.remove(path) ?? <ImageProvider<Object>>{}) {
      unawaited(provider.evict());
    }
  }

  void _delete(File file) {
    _evict(file.path);
    try {
      file.deleteSync();
    } on FileSystemException {
      // The OS may have already removed a temporary file.
    }
  }

  void _prune(Directory folder, {String? keep}) {
    final now = DateTime.now();
    final entries = <({File file, DateTime modified})>[];
    for (final entity in folder.listSync(followLinks: false)) {
      if (entity is! File) continue;
      if (p.extension(entity.path) != '.image') {
        if (entity.path.endsWith('.part')) _delete(entity);
        continue;
      }
      final stat = entity.statSync();
      if (stat.size <= 0 || stat.size > _maxBytes ||
          now.difference(stat.modified) >= lifetime) {
        _delete(entity);
      } else {
        entries.add((file: entity, modified: stat.modified));
      }
    }
    entries.sort((a, b) {
      if (a.file.path == keep) return b.file.path == keep ? 0 : -1;
      if (b.file.path == keep) return 1;
      return b.modified.compareTo(a.modified);
    });
    for (final entry in entries.skip(maxEntries)) {
      _delete(entry.file);
    }
  }

  /// Invalidate pending downloads immediately and serialize disk cleanup.
  /// A request started before logout cannot write its result afterwards.
  Future<void> clear() {
    _generation++;
    _pending.clear();
    for (final path in _providers.keys.toList()) {
      _evict(path);
    }
    return _clearing = _clearing.then((_) async {
      try {
        final folder = await _folder();
        if (await folder.exists()) await folder.delete(recursive: true);
      } catch (_) {
        // Cache cleanup must not prevent signing out.
      }
    });
  }

  Future<File?> load(String userId, String? photoUrl) {
    final url = photoUrl?.trim() ?? '';
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return Future.value(null);
    }
    final key = sha256.convert(utf8.encode('$userId\n$url')).toString();
    final generation = _generation;
    return _pending.putIfAbsent(key, () async {
      try {
        await _clearing;
        if (generation != _generation) return null;
        return await _load(key, uri, generation);
      } catch (_) {
        return null;
      } finally {
        if (generation == _generation) _pending.remove(key);
      }
    });
  }

  Future<File?> _load(String key, Uri uri, int generation) async {
    final folder = await _folder();
    if (generation != _generation) return null;
    folder.createSync(recursive: true);
    final file = File(p.join(folder.path, '$key.image'));
    _prune(folder, keep: file.path);
    if (file.existsSync()) return file;

    final client = _client ?? http.Client();
    try {
      final response = await client.send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 15));
      if (generation != _generation || response.statusCode != 200 ||
          (response.contentLength ?? 0) > _maxBytes) return null;
      final type = response.headers['content-type']?.toLowerCase();
      if (type != null && !type.startsWith('image/')) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 15))) {
        if (generation != _generation || bytes.length + chunk.length > _maxBytes) return null;
        bytes.addAll(chunk);
      }
      if (generation != _generation || bytes.isEmpty) return null;

      // No asynchronous gap between the generation check and disk write.
      final part = File('${file.path}.part');
      try {
        part.writeAsBytesSync(bytes, flush: true);
        part.renameSync(file.path);
        _prune(folder, keep: file.path);
        return file;
      } finally {
        if (part.existsSync()) part.deleteSync();
      }
    } finally {
      if (_client == null) client.close();
    }
  }
}
