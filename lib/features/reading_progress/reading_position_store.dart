import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/account_scope.dart';

/// Last visible page, not a count of pages read or a mastery score.
@immutable
class ReadingPosition {
  const ReadingPosition({required this.page, required this.total, required this.updatedAt});
  final int page, total, updatedAt;

  // A changed page count is evidence that this may be a different edition.
  int pageFor(int pageCount) => pageCount == total && pageCount > 0 ? page : 1;

  String encode() => jsonEncode({'page': page, 'total': total, 'updatedAt': updatedAt});

  static ReadingPosition? decode(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final page = data['page'], total = data['total'], at = data['updatedAt'];
      if (page is! int || total is! int || at is! int ||
          page < 1 || total < page || at < 0) return null;
      return ReadingPosition(page: page, total: total, updatedAt: at);
    } catch (_) {
      return null;
    }
  }
}

/// Stores only page metadata, one small value per document/account. Existing
/// library/recents records remain the source of PDF titles and open permissions.
class ReadingPositionStore {
  ReadingPositionStore(String? userId)
      : _prefix = 'notesnav_reading_v1:${accountStorageScope(userId)}:';

  final String _prefix;
  static final _writes = <String, Future<void>>{};
  String _key(String id) => '$_prefix${sha256.convert(utf8.encode(id))}';

  Future<ReadingPosition?> read(String id) async {
    if (id.isEmpty) return null;
    final key = _key(id);
    await _writes[key];
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get(key);
    return ReadingPosition.decode(raw is String ? raw : null);
  }

  Future<void> save(String id, ReadingPosition position, bool Function() active) {
    if (id.isEmpty || !active() || position.page < 1 || position.page > position.total) {
      return Future<void>.value();
    }
    final key = _key(id);
    final previous = _writes[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      if (!active()) return;
      final prefs = await SharedPreferences.getInstance();
      if (!active()) return;
      final raw = prefs.get(key);
      final old = ReadingPosition.decode(raw is String ? raw : null);
      // Older asynchronous readers cannot overwrite a newer saved position.
      if (old != null && old.updatedAt > position.updatedAt) return;
      await prefs.setString(key, position.encode());
    });
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _writes[key] = tail;
    tail.then((_) { if (identical(_writes[key], tail)) _writes.remove(key); });
    return next;
  }
}
