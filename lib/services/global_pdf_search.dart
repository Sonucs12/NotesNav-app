import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/note_models.dart';
import '../core/utils/account_scope.dart';
import 'swr_cache.dart';

/// Public search metadata only. Never cache purchase entitlements or premium URLs.
class SearchPdfResult {
  const SearchPdfResult(this.note, this.subtitle);
  final PdfNote note;
  final String subtitle;

  Map<String, dynamic> toCacheJson() => {'note': note.toJson(), 'subtitle': subtitle};

  factory SearchPdfResult.fromCacheJson(Map<String, dynamic> data) {
    final raw = Map<String, dynamic>.from(data['note'] as Map);
    final safe = SearchPdfResult.fromJson(raw);
    return SearchPdfResult(safe.note, data['subtitle'] as String? ?? '');
  }

  factory SearchPdfResult.fromJson(Map<String, dynamic> data) {
    final safe = Map<String, dynamic>.of(data);
    final title = (safe['title'] as String? ?? '').toLowerCase();
    safe['isPyq'] = safe['isPyq'] == true || title.contains('pyq') || title.contains('previous year');
    if (safe['isPremium'] == true) {
      for (final key in ['driveUrl', 'cloudinaryUrl', 'filePath', 'isDriveLink']) {
        safe.remove(key);
      }
    }
    final branches = safe['branches'];
    final branch = branches is List
        ? branches.whereType<String>().where((e) => e.trim().isNotEmpty).toSet().join(' · ')
        : safe['branchName'] as String? ?? '';
    final subtitle = <String>[
      safe['universityAcronym'] as String? ?? '',
      safe['subjectName'] as String? ?? '',
      safe['semesterName'] as String? ?? '',
      branch,
    ].where((e) => e.trim().isNotEmpty).join(' · ');
    return SearchPdfResult(PdfNote.fromJson(safe), subtitle);
  }
}

/// Same server-side KV / SearchTrie ranking as NotesHunt. No Firestore scan
/// or KV credentials in the app. A bounded, five-minute query cache mirrors
/// the website's dedupe window; concurrent identical requests share a future.
class GlobalPdfSearch {
  GlobalPdfSearch({Future<http.Response> Function(Uri)? get, SwrCache? cache,
    String? userId,
    String baseUrl = const String.fromEnvironment('NOTESNAV_WEB_URL', defaultValue: 'https://notesnav.vercel.app')})
    : _get = get ?? ((uri) => http.get(uri)),
      _cache = cache ?? SwrCache.instance,
      _prefix = 'global-pdf-search:v1:${accountStorageScope(userId)}:',
      _baseUrl = baseUrl;

  final Future<http.Response> Function(Uri) _get;
  final SwrCache _cache;
  final String _prefix, _baseUrl;
  static const ttl = Duration(minutes: 5);
  static const cacheLimit = 80;
  static String normalize(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<List<SearchPdfResult>> search(String raw) async {
    final query = normalize(raw);
    if (!RegExp(r'[a-z0-9]{2}', caseSensitive: false).hasMatch(query)) return const [];
    final key = query.length > 256 ? query.substring(0, 256) : query;
    final results = await _cache.fetch<List<SearchPdfResult>>(
      key: '$_prefix$key',
      ttl: ttl,
      staleIfError: const Duration(days: 7),
      fetcher: () => _fetch(key),
      encode: (items) => items.map((r) => r.toCacheJson()).toList(),
      decode: (raw) => List.unmodifiable((raw as List).map((e) =>
        SearchPdfResult.fromCacheJson(Map<String, dynamic>.from(e as Map)))),
    );
    try { await _cache.trimPrefix(_prefix, cacheLimit); } catch (_) {}
    return results;
  }

  Future<List<SearchPdfResult>> _fetch(String query) async {
    final url = Uri.parse(_baseUrl).resolve('/api/search').replace(queryParameters: {
      'q': query, 'scope': 'pdfs',
    });
    final response = await _get(url).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw StateError('Search unavailable.');
    final root = jsonDecode(utf8.decode(response.bodyBytes));
    if (root is! Map || root['pdfs'] is! List) throw const FormatException('Invalid search response.');
    final seen = <String>{};
    final results = <SearchPdfResult>[];
    for (final row in root['pdfs'] as List) {
      if (row is! Map<String, dynamic>) continue;
      final id = row['id'];
      if (id is! String || id.isEmpty || !seen.add(id)) continue;
      results.add(SearchPdfResult.fromJson(row));
    }
    return List.unmodifiable(results);
  }

  Future<void> clear() => _cache.invalidatePrefix(_prefix);
}
