part of 'web_resource_search.dart';

/// Bundled catalog, downloaded snapshot and refresh throttling.
class _ResourceIndexRefresh {
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v2';
  static const _stampKey = 'public_education_index_stamp_v2';
  static const _maxBytes = 24 * 1024 * 1024;
  WebResourceIndex? _bookCatalog;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;

  Future<WebResourceIndex> load() async =>
    _memory ?? await (_loading ??= _read().whenComplete(() => _loading = null));

  Future<WebResourceIndex> _loadCuratedCatalog() async {
    final indexes = await Future.wait([
      for (final path in ['assets/education_search/books.json', 'assets/education_search/competitive.json'])
        rootBundle.loadString(path).then((raw) => compute(decodeWebIndex, raw)),
    ]);
    return compute(_mergePublicResources, [
      for (final index in indexes) ...index.resources,
    ]);
  }

  Future<WebResourceIndex> _read() async {
    final seed = await rootBundle.loadString(_asset);
    final base = await compute(decodeWebIndex, seed);
    final WebResourceIndex catalog = _bookCatalog ?? await _loadCuratedCatalog();
    _bookCatalog = catalog;
    final bundled = await compute(_mergePublicResources, [...base.resources, ...catalog.resources]);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        final combined = <String, WebResource>{
          for (final row in bundled.resources) row.url: row,
          for (final row in index.resources) row.url: row,
          for (final row in catalog.resources) row.url: row,
        };
        final merged = await compute(_mergePublicResources, combined.values.toList());
        _memory = merged;
        return merged;
      }
    } catch (_) {
      // Use the bundled index when the downloaded copy is unavailable.
    }
    _memory = bundled;
    return bundled;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(minutes: 5)) return null;
    _attempted = now;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stamp = prefs.getInt(_stampKey) ?? 0;
      if (now.millisecondsSinceEpoch - stamp < const Duration(hours: 24).inMilliseconds) return null;
      final response = await client.send(http.Request('GET', _endpoint)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || (response.contentLength ?? 0) > _maxBytes) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _maxBytes) throw const FormatException('Index too large');
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final index = await compute(decodeWebIndex, text);
      await prefs.setString(_cacheKey, text);
      await prefs.setInt(_stampKey, now.millisecondsSinceEpoch);
      final combined = <String, WebResource>{
        for (final row in index.resources) row.url: row,
        for (final row in _bookCatalog?.resources ?? const <WebResource>[]) row.url: row,
      };
      final merged = await compute(_mergePublicResources, combined.values.toList());
      _memory = merged;
      return merged;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

WebResourceIndex _mergePublicResources(List<WebResource> rows) => WebResourceIndex(rows);
