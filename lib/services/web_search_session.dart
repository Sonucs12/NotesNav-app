import 'dart:convert';

import 'web_resource_search.dart';

typedef WebSessionRows = ({List<WebResource> matches, List<WebResource> related});

class WebSearchSession {
  const WebSearchSession({required this.query, required this.preference,
    required this.filter, required this.rankedAt, required this.tabs,
    required this.expanded, required this.offsets});
  final String query, preference;
  final WebFilter filter;
  final int rankedAt;
  final Map<WebFilter, WebSessionRows> tabs;
  final Set<WebFilter> expanded;
  final Map<WebFilter, double> offsets;

  static const maxBytes = 4 * 1024 * 1024;
  bool get fresh => rankedAt > 0 &&
      DateTime.now().millisecondsSinceEpoch - rankedAt < const Duration(hours: 24).inMilliseconds;
  bool get ready => tabs.length == WebFilter.values.length;

  String encodeView() => jsonEncode({
    'query': query, 'preference': preference, 'rankedAt': rankedAt, 'filter': filter.name,
    'expanded': expanded.map((f) => f.name).toList(),
    'offsets': {for (final entry in offsets.entries) entry.key.name: entry.value},
  });

  String encode() {
    final resources = <String, Map<String, dynamic>>{};
    List<String> refs(List<WebResource> rows) {
      for (final row in rows) {
        resources[row.url] = {'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
          'publisher': row.publisher, 'official': row.official, 'type': row.type,
          'format': row.format, 'tags': row.tags, 'checkedAt': row.checkedAt};
      }
      return rows.map((row) => row.url).toList();
    }
    final data = <String, dynamic>{
      'version': 2, 'query': query, 'preference': preference, 'filter': filter.name,
      'rankedAt': rankedAt, 'expanded': expanded.map((f) => f.name).toList(),
      'offsets': {for (final e in offsets.entries) e.key.name: e.value},
      'tabs': {for (final e in tabs.entries) e.key.name:
        {'matches': refs(e.value.matches), 'related': refs(e.value.related)}},
      'resources': resources,
    };
    final encoded = jsonEncode(data);
    if (utf8.encode(encoded).length <= maxBytes) return encoded;
    // A very large result set can be regenerated from the local index.
    return jsonEncode({...data, 'rankedAt': 0, 'tabs': {}, 'resources': {}});
  }

  static WebSearchSession? decode(String? raw, {String? view}) {
    if (raw == null || raw.length > maxBytes) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['version'] != 2 || data['query'] is! String ||
          (data['query'] as String).length > 256 || data['preference'] is! String) return null;
      if (view != null) {
        try {
          final state = jsonDecode(view);
          if (state is Map && state['query'] == data['query'] &&
              state['preference'] == data['preference'] && state['rankedAt'] == data['rankedAt'] &&
              state['expanded'] is List && state['offsets'] is Map) {
            for (final key in ['filter', 'expanded', 'offsets']) { data[key] = state[key]; }
          }
        } catch (_) { /* Keep the original session if the position is unreadable. */ }
      }
      final resources = <String, WebResource>{};
      final rawResources = data['resources'] as Map;
      for (final value in rawResources.values.take(40000)) {
        final row = WebResource.fromJson(value);
        if (row != null) resources[row.url] = row;
      }
      List<WebResource> resolve(Object? refs) => (refs as List).take(40000)
        .map((url) => resources[url]).whereType<WebResource>().toList(growable: false);
      final tabs = <WebFilter, WebSessionRows>{};
      final expanded = <WebFilter>{};
      final offsets = <WebFilter, double>{};
      final rawTabs = data['tabs'] as Map;
      final rawOffsets = data['offsets'] as Map;
      for (final filter in WebFilter.values) {
        final row = rawTabs[filter.name];
        if (row is Map) tabs[filter] = (matches: resolve(row['matches']), related: resolve(row['related']));
        if ((data['expanded'] as List).contains(filter.name)) expanded.add(filter);
        final value = rawOffsets[filter.name];
        if (value is num && value.isFinite && value >= 0) offsets[filter] = value.toDouble();
      }
      return WebSearchSession(query: data['query'] as String,
        preference: data['preference'] as String, filter: WebFilter.values.firstWhere(
          (f) => f.name == data['filter'], orElse: () => WebFilter.all),
        rankedAt: data['rankedAt'] as int? ?? 0, tabs: tabs,
        expanded: expanded, offsets: offsets);
    } catch (_) { return null; }
  }
}
