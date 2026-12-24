import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:math' as math;
import 'package:html/parser.dart' as html;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';

part 'web_resource_live.dart';
part 'web_search_query.dart';

part 'web_resource_model.dart';
part 'web_query_normalization.dart';
part 'web_resource_index.dart';
part 'web_resource_ranking.dart';
part 'web_resource_discovery_store.dart';
part 'web_resource_index_refresh.dart';

/// Public search API; the index, ranker, refresh and persistence each own
/// their state. Existing callers can keep the same import and method names.
class WebResourceService {
  static final instance = WebResourceService();
  static const liveLimit = 10000;
  final _live = _LiveWebLookup();
  final _discoveries = _DiscoveredResourceStore();
  final _catalog = _ResourceIndexRefresh();
  Future<WebResourceIndex?>? _refreshing;

  Future<bool> liveRefreshDue(String query, WebFilter filter) =>
    _discoveries.liveRefreshDue(query, filter);

  Future<void> cacheLiveResources(List<WebResource> batch) =>
    _discoveries.cacheLiveResources(batch);

  Future<List<WebResource>> cachedLiveResources() =>
    _discoveries.cachedLiveResources();

  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    await _discoveries._loadDiscovered();
    var found = false;
    final driveOnly = WebSearchQuery.parse(query).terms.contains('drivesite');
    await for (final batch in _live.searchBatches(query, filter)) {
      if (batch.isEmpty) continue;
      await cacheLiveResources(batch);
      final visible = driveOnly ? batch.where((row) => row.isDrive).toList() : batch;
      if (visible.isEmpty) continue;
      found = true;
      yield visible;
    }
    if (found) await _discoveries._markLiveRefresh(query, filter);
  }

  Future<List<WebResource>> liveSearch(String query, WebFilter filter) async {
    final found = <String, WebResource>{};
    await for (final batch in liveSearchBatches(query, filter)) {
      for (final row in batch) { found[row.url] = row; }
    }
    return found.values.toList();
  }

  Future<WebResourceIndex> load() async =>
    _discoveries._withDiscovered(await _catalog.load());

  Future<WebResourceIndex?> refresh() =>
    _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    final base = await _catalog.refresh();
    return base == null ? null : _discoveries._withDiscovered(base);
  }
}
