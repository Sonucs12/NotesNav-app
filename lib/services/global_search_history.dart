import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/account_scope.dart';
import 'global_pdf_search.dart';

enum SearchSuggestionKind { subject, notes, pyq }

class SearchSuggestion {
  const SearchSuggestion(this.title, this.kind, this.lastUsed);
  final String title;
  final SearchSuggestionKind kind;
  final int lastUsed;
  String get key => GlobalPdfSearch.normalize(title);

  Map<String, dynamic> toJson() => {
    'title': title, 'kind': kind.name, 'lastUsed': lastUsed,
  };
}

/// Local-only search queries, with a separate optional public web session.
/// Writes are serialized by account; no premium entitlements are stored.
class GlobalSearchHistory {
  GlobalSearchHistory({String? userId, this.web = false})
      : _key = '${web ? 'web-search-history:v3' : 'global-search-history:v2'}:${accountStorageScope(userId)}';

  final bool web;

  static const limit = 30;
  static final _tails = <String, Future<void>>{};
  final String _key;
  String get _legacyKey => _key.replaceFirst(web ? ':v3:' : ':v2:', ':v1:');
  String get _oldWebHistoryKey => _key.replaceFirst(':v3:', ':v2:');
  // Keep the ranked session independent of the history migration.
  String get _sessionKey => '${web ? _oldWebHistoryKey : _key}:session';
  bool get active => !_retired;
  final _entries = ValueNotifier<List<SearchSuggestion>>(const []);
  ValueListenable<List<SearchSuggestion>> get entries => _entries;
  bool _loaded = false, _retired = false;

  Future<void> _enqueue(Future<void> Function() work) {
    final previous = _tails[_key] ?? Future<void>.value();
    final next = previous.then((_) => work()).catchError((Object _) {
      // History is optional; storage failure must never block search.
    });
    _tails[_key] = next;
    return next.whenComplete(() {
      if (identical(_tails[_key], next)) _tails.remove(_key);
    });
  }

  Future<void> _load() async {
    if (_loaded || _retired) return;
    final prefs = await SharedPreferences.getInstance();
    if (_retired) return;
    // Legacy history mixed opened PDF titles and real queries.
    await prefs.remove(_legacyKey);
    // Old web history includes incomplete, automatically saved input.
    if (web) await prefs.remove(_oldWebHistoryKey);
    if (_retired) return;
    final raw = prefs.getString(_key);
    final next = <SearchSuggestion>[];
    final seen = <String>{};
    if (raw != null) {
      try {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final row in rows) {
            if (row is! Map || row['title'] is! String || row['lastUsed'] is! int) continue;
            final title = (row['title'] as String).trim();
            final kinds = SearchSuggestionKind.values.where((k) => k.name == row['kind']);
            if (title.isEmpty || title.length > 256 || kinds.isEmpty) continue;
            final item = SearchSuggestion(title, kinds.first, row['lastUsed'] as int);
            if (seen.add(item.key)) next.add(item);
            if (next.length == limit) break;
          }
        }
      } catch (_) { /* Ignore corrupt local history. */ }
    }
    _loaded = true;
    if (next.isNotEmpty) _entries.value = List.unmodifiable(next);
  }

  Future<void> load() => _enqueue(_load);

  Future<void> _save(List<SearchSuggestion> next) async {
    if (_retired) return;
    _entries.value = List.unmodifiable(next);
    final prefs = await SharedPreferences.getInstance();
    if (_retired) return;
    if (next.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, jsonEncode(next.map((e) => e.toJson()).toList()));
    }
  }

  Future<void> remember(String title, SearchSuggestionKind kind) {
    title = title.trim();
    final key = GlobalPdfSearch.normalize(title);
    if (_retired || title.length > 256 || !(RegExp(r'[a-z0-9]{2}').hasMatch(key) || (web && const {'c', 'c++', 'c#', 'r'}.contains(key)))) {
      return Future<void>.value();
    }
    return _enqueue(() async {
      await _load();
      if (_retired) return;
      final old = _entries.value;
      if (old.isNotEmpty && old.first.key == key && old.first.title == title) return;
      await _save([
        SearchSuggestion(title, SearchSuggestionKind.subject, DateTime.now().millisecondsSinceEpoch),
        ...old.where((e) => e.key != key).take(limit - 1),
      ]);
    });
  }

  Future<void> rememberQuery(String query) => remember(query, SearchSuggestionKind.subject);

  Future<String?> readSession() async {
    await (_tails[_key] ?? Future<void>.value());
    if (_retired) return null;
    final prefs = await SharedPreferences.getInstance();
    return _retired ? null : prefs.getString(_sessionKey);
  }

  Future<String?> readView() async {
    await (_tails[_key] ?? Future<void>.value());
    final prefs = await SharedPreferences.getInstance();
    return _retired ? null : prefs.getString('$_sessionKey:view');
  }

  Future<void> saveView(String encoded) => _enqueue(() async {
    final prefs = await SharedPreferences.getInstance();
    if (_retired || prefs.getString('$_sessionKey:view') == encoded) return;
    await prefs.setString('$_sessionKey:view', encoded);
  });

  Future<void> saveSession(String? encoded) => saveSessionWith(() async => encoded);

  Future<void> saveSessionWith(Future<String?> Function() encode) => _enqueue(() async {
    if (_retired) return;
    final encoded = await encode();
    if (_retired) return;
    final prefs = await SharedPreferences.getInstance();
    if (_retired) return;
    await prefs.remove('$_sessionKey:view');
    if (_retired) return;
    if (encoded == null) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(_sessionKey, encoded);
    }
  });

  Future<void> remove(SearchSuggestion item) => _enqueue(() async {
    await _load();
    if (_retired || !_entries.value.any((e) => e.key == item.key)) return;
    await _save(_entries.value.where((e) => e.key != item.key).toList());
  });

  Future<void> clear() => _enqueue(() async {
    await _load();
    if (!_retired && _entries.value.isNotEmpty) await _save(const []);
  });

  /// Immediately invalidate the outgoing account and delete its persisted
  /// history after any outstanding write. Old viewer callbacks cannot restore it.
  Future<void> retire() {
    _retired = true;
    if (_entries.value.isNotEmpty) _entries.value = const [];
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      await prefs.remove(_legacyKey);
      if (web) await prefs.remove(_oldWebHistoryKey);
      await prefs.remove(_sessionKey);
      await prefs.remove('$_sessionKey:view');
    });
  }
}
