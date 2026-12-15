import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Small, private disk cache. Account and URL form the cache key so signing
/// in as another user or changing the photo never shows the previous image.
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
  static const _maxBytes = 5 * 1024 * 1024;

  Future<File?> load(String userId, String? photoUrl) {
    final url = photoUrl?.trim() ?? '';
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return Future.value(null);
    }
    final key = sha256.convert(utf8.encode('$userId\n$url')).toString();
    return _pending.putIfAbsent(key, () async {
      try {
        return await _load(key, uri);
      } catch (_) {
        return null;
      } finally {
        _pending.remove(key);
      }
    });
  }

  Future<File?> _load(String key, Uri uri) async {
    final root = await _directory();
    final folder = Directory(p.join(root.path, 'profile_photos'));
    await folder.create(recursive: true);
    final file = File(p.join(folder.path, '$key.image'));
    if (await file.exists() && await file.length() > 0) return file;

    final client = _client ?? http.Client();
    final part = File('${file.path}.part');
    try {
      final response = await client.send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200 ||
          (response.contentLength ?? 0) > _maxBytes) return null;
      final type = response.headers['content-type']?.toLowerCase();
      if (type != null && !type.startsWith('image/')) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 15))) {
        if (bytes.length + chunk.length > _maxBytes) return null;
        bytes.addAll(chunk);
      }
      if (bytes.isEmpty) return null;
      await part.writeAsBytes(bytes, flush: true);
      return await part.rename(file.path);
    } finally {
      if (_client == null) client.close();
      if (await part.exists()) await part.delete();
    }
  }
}
