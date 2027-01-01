import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/note_models.dart';
import '../core/utils/account_scope.dart';
import 'swr_cache.dart';

/// Public search metadata only. Never cache purchase entitlements or premium URLs.
class SearchPdfResult {
  const SearchPdfResult(this.note, this.subtitle, {
    this.university = '', this.subject = '', this.semester = '', this.branches = const [],
  });
  final PdfNote note;
  // Full legacy subtitle remains available for old cached search entries.
  final String subtitle;
  final String university, subject, semester;
  final List<String> branches;

  bool get hasStructuredMetadata => university.isNotEmpty || subject.isNotEmpty ||
    semester.isNotEmpty || branches.isNotEmpty;

  String get branchSummary {
    if (branches.isEmpty) return '';
    if (branches.any((b) => RegExp(r'\ball\s+branches?\b|\ball\s+branch\b', caseSensitive: false).hasMatch(b))) {
      return 'All branches';
    }
    return branches.length == 1 ? branches.single : '${branches.length} branches';
  }

  String get compactMetadata => [
    university, semester.replaceAll(RegExp(r'\bsemester\b', caseSensitive: false), 'Sem'),
    branchSummary,
  ].where((e) => e.isNotEmpty).join(' · ');

  List<({String label, String value})> get details => [
    if (university.isNotEmpty) (label: 'University', value: university),
    if (subject.isNotEmpty) (label: 'Subject', value: subject),
    if (semester.isNotEmpty) (label: 'Semester', value: semester),
    if (branches.isNotEmpty) (label: 'Branches', value: branches.join(', ')),
    if (!hasStructuredMetadata && subtitle.isNotEmpty) (label: 'Course details', value: subtitle),
  ];

  Map<String, dynamic> toCacheJson() => {
    'note': note.toJson(), 'subtitle': subtitle,
    'metadata': {'universityAcronym': university, 'subjectName': subject,
      'semesterName': semester, 'branches': branches},
  };

  static String _text(Object? value) => value is String ? value.trim() : '';
  static List<String> _branches(Object? values, Object? fallback) {
    final names = values is List ? values.whereType<String>().map((e) => e.trim())
      .where((e) => e.isNotEmpty).toSet().toList() : <String>[];
    if (names.isEmpty && _text(fallback).isNotEmpty) names.add(_text(fallback));
    return List.unmodifiable(names);
  }

  factory SearchPdfResult.fromCacheJson(Map<String, dynamic> data) {
    final raw = Map<String, dynamic>.from(data['note'] as Map);
    final metadata = data['metadata'];
    if (metadata is Map) {
      final safe = SearchPdfResult.fromJson({...raw, ...Map<String, dynamic>.from(metadata)});
      return SearchPdfResult(safe.note, _text(data['subtitle']),
        university: safe.university, subject: safe.subject, semester: safe.semester, branches: safe.branches);
    }
    final safe = SearchPdfResult.fromJson(raw);
    final legacy = _text(data['subtitle']);
    // Migrate ordered legacy metadata only when known fields identify boundaries.
    final parts = legacy.split(' · ').where((e) => e.isNotEmpty).toList();
    final subject = _text(safe.note.subjectName);
    final semester = _text(safe.note.semesterName);
    final subjectIndex = subject.isEmpty ? -1 : parts.indexOf(subject);
    final semesterIndex = semester.isEmpty ? -1 : parts.indexOf(semester);
    final first = subjectIndex >= 0 ? subjectIndex : semesterIndex;
    final last = semesterIndex >= 0 ? semesterIndex : subjectIndex;
    if (first >= 0 && first <= 1 && last >= first &&
        (subject.isEmpty || subjectIndex >= 0) && (semester.isEmpty || semesterIndex >= 0)) {
      return SearchPdfResult(safe.note, legacy, university: first == 1 ? parts.first : '',
        subject: subject, semester: semester, branches: _branches(parts.skip(last + 1).toList(), safe.note.branchName));
    }
    return SearchPdfResult(safe.note, legacy);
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
    final university = _text(safe['universityAcronym']);
    final subject = _text(safe['subjectName']);
    final semester = _text(safe['semesterName']);
    final branches = _branches(safe['branches'], safe['branchName']);
    final subtitle = [university, subject, semester, ...branches].where((e) => e.isNotEmpty).join(' · ');
    return SearchPdfResult(PdfNote.fromJson(safe), subtitle,
      university: university, subject: subject, semester: semester, branches: branches);
  }
}

/// Same server-side KV / SearchTrie ranking as NotesHunt. No Firestore scan
/// or KV credentials in the app. A bounded, thirty-minute query cache serves fresh data locally;
/// concurrent identical requests share a future.
class GlobalPdfSearch {
  GlobalPdfSearch({Future<http.Response> Function(Uri)? get, SwrCache? cache,
    String? userId,
    this.onRefreshed,
    String baseUrl = const String.fromEnvironment('NOTESNAV_WEB_URL', defaultValue: 'https://notesnav.vercel.app')})
    : _get = get ?? ((uri) => http.get(uri)),
      _cache = cache ?? SwrCache.instance,
      _prefix = 'global-pdf-search:v1:${accountStorageScope(userId)}:',
      _baseUrl = baseUrl;

  final Future<http.Response> Function(Uri) _get;
  final SwrCache _cache;
  final void Function(List<PdfNote>)? onRefreshed;
  final String _prefix, _baseUrl;
  static const ttl = Duration(minutes: 30);
  static const maxStale = Duration(days: 7);
  int _generation = 0;
  static const cacheLimit = 80;
  static String normalize(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<List<SearchPdfResult>> search(String raw) async {
    final query = normalize(raw);
    if (!RegExp(r'[a-z0-9]{2}', caseSensitive: false).hasMatch(query)) return const [];
    final key = query.length > 256 ? query.substring(0, 256) : query;
    final results = await _cache.fetch<List<SearchPdfResult>>(
      key: '$_prefix$key',
      ttl: ttl,
      staleIfError: maxStale,
      fetcher: () => _fetch(key),
      encode: (items) => items.map((r) => r.toCacheJson()).toList(),
      decode: (raw) => List.unmodifiable((raw as List).map((e) =>
        SearchPdfResult.fromCacheJson(Map<String, dynamic>.from(e as Map)))),
    );
    try { await _cache.trimPrefix(_prefix, cacheLimit); } catch (_) {}
    return results;
  }

  /// Emit local results immediately and revalidate only if expired.
  Stream<List<SearchPdfResult>> watch(String raw, {void Function()? onMiss}) async* {
    final query = normalize(raw);
    if (!RegExp(r'[a-z0-9]{2}', caseSensitive: false).hasMatch(query)) {
      yield const [];
      return;
    }
    final generation = _generation;
    final key = query.length > 256 ? query.substring(0, 256) : query;
    bool active() => generation == _generation;
    yield* _cache.watch<List<SearchPdfResult>>(
      key: '$_prefix$key', ttl: ttl, maxStale: maxStale,
      fetcher: () => _fetch(key),
      encode: (items) => items.map((r) => r.toCacheJson()).toList(),
      decode: (raw) => List.unmodifiable((raw as List).map((e) =>
        SearchPdfResult.fromCacheJson(Map<String, dynamic>.from(e as Map)))),
      onMiss: onMiss, isActive: active,
    );
    if (active()) {
      try { await _cache.trimPrefix(_prefix, cacheLimit); } catch (_) {}
    }
  }

  Future<List<SearchPdfResult>> _fetch(String query) async {
    final generation = _generation;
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
    if (generation == _generation && results.isNotEmpty) {
      onRefreshed?.call(results.map((r) => r.note).toList());
    }
    return List.unmodifiable(results);
  }

  Future<void> clear() {
    _generation++;
    return _cache.invalidatePrefix(_prefix);
  }
}
