part of 'web_resource_search.dart';

/// Local, bounded discoveries and per-query refresh timestamps.
/// Owns the write queue and the merged-index revision cache.
class _DiscoveredResourceStore {
  static const _maxBytes = 24 * 1024 * 1024;
  static const _liveKey = 'public_education_discovered_v1';
  static const _liveLimit = WebResourceService.liveLimit;
  final _discovered = <String, WebResource>{};
  Future<void>? _discoveryLoad;
  bool _discoveryDirty = false;
  Future<void> _writeTail = Future<void>.value();
  WebResourceIndex? _merged, _mergedBase;
  int _discoveryRevision = 0, _mergedRevision = -1;
  static const _liveStampKey = 'public_education_live_refresh_v2';
  static const _liveRefreshInterval = Duration(hours: 24);

  String _refreshKey(String query, WebFilter filter) =>
    sha256.convert(utf8.encode('${filter.name}|${normalizeWebQuery(query)}')).toString();

  Future<bool> liveRefreshDue(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map;
      final stamp = stamps[_refreshKey(query, filter)];
      if (stamp is! int) return true;
      final age = DateTime.now().millisecondsSinceEpoch - stamp;
      return age < 0 || age >= _liveRefreshInterval.inMilliseconds;
    } catch (_) { return true; }
  }

  Future<void> _markLiveRefresh(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} :
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now().millisecondsSinceEpoch;
      stamps.removeWhere((_, value) => value is! int || now - value >= _liveRefreshInterval.inMilliseconds);
      final key = _refreshKey(query, filter);
      stamps.remove(key);
      stamps[key] = now;
      while (stamps.length > 256) { stamps.remove(stamps.keys.first); }
      await prefs.setString(_liveStampKey, jsonEncode(stamps));
    } catch (_) {}
  }

  /// Persist changed public resource metadata before publishing each batch.
  Future<void> cacheLiveResources(List<WebResource> batch) async {
    await _loadDiscovered();
    var changed = false;
    for (final row in batch) {
      if (!row.indexable || !WebResource.validUrl(row.url) || !WebResource.validUrl(row.sourceUrl)) continue;
      final old = _discovered[row.url];
      final next = old == null ? row : WebResource.newer(old, row);
      if (old != null && old.sameMetadata(next)) continue;
      _discovered.remove(row.url);
      _discovered[row.url] = next;
      changed = true;
    }
    while (_discovered.length > _liveLimit) {
      _discovered.remove(_discovered.keys.first);
      changed = true;
    }
    if (changed) {
      _discoveryRevision++;
      _discoveryDirty = true;
    }
    if (!_discoveryDirty) return;
    final write = _writeTail.then((_) => _writeDiscovered());
    _writeTail = write;
    await write;
  }

  /// Device-only cached discoveries, separate from the scheduled public index.
  Future<List<WebResource>> cachedLiveResources() async {
    await _loadDiscovered();
    return List<WebResource>.unmodifiable(_discovered.values.toList().reversed);
  }

  Future<void> _loadDiscovered() => _discoveryLoad ??= _readDiscovered();

  Future<void> _readDiscovered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveKey);
      if (raw != null && raw.length <= _maxBytes) {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final value in rows.take(_liveLimit)) {
            final row = WebResource.fromJson(value);
            if (row != null) _discovered[row.url] = row;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _writeDiscovered() async {
    if (!_discoveryDirty) return;
    final revision = _discoveryRevision;
    final rows = _discovered.values.toList();
    try {
      final text = await compute(_encodeDiscovered, rows);
      final prefs = await SharedPreferences.getInstance();
      if (text.length <= _maxBytes && await prefs.setString(_liveKey, text)) {
        if (revision == _discoveryRevision) _discoveryDirty = false;
      }
    } catch (_) {
      // Keep the in-memory discoveries and retry on a subsequent batch.
    }
  }

  Future<WebResourceIndex> _withDiscovered(WebResourceIndex base) async {
    await _loadDiscovered();
    if (_discovered.isEmpty) return base;
    if (identical(_mergedBase, base) && _mergedRevision == _discoveryRevision && _merged != null) {
      return _merged!;
    }
    final revision = _discoveryRevision;
    final combined = <String, WebResource>{for (final row in base.resources) row.url: row};
    for (final row in _discovered.values) {
      final old = combined[row.url];
      combined[row.url] = old == null ? row : WebResource.newer(old, row);
    }
    final merged = await compute(_mergePublicResources, combined.values.toList());
    if (revision == _discoveryRevision) {
      _mergedBase = base;
      _mergedRevision = revision;
      _merged = merged;
    }
    return merged;
  }

}

String _encodeDiscovered(List<WebResource> rows) => jsonEncode([
  for (final row in rows) {
    'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
    'publisher': row.publisher, 'official': row.official, 'type': row.type,
    'format': row.format, 'tags': row.tags, if (row.checkedAt != null) 'checkedAt': row.checkedAt,
  }
]);
