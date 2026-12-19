import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'web_resource_search.dart';

typedef WebRankedTab = ({List<WebResource> matches, List<WebResource> related});
typedef WebRankResult = ({
  Map<WebFilter, WebRankedTab> tabs, List<String> suggestions, bool insufficient,
});
typedef _RankRequest = ({
  List<WebResource>? base, List<WebResource> changed, List<String> removed,
  String query, String preference,
});

class _RankEngine {
  final _base = <String, WebResource>{};
  WebResourceIndex? _index;

  WebRankResult rank(_RankRequest request) {
    if (request.base != null) {
      _base..clear()..addEntries(request.base!.map((r) => MapEntry(r.url, r)));
      _index = WebResourceIndex(_base.values.toList());
    }
    final upserts = <WebResource>[];
    final removals = <String>[];
    for (final url in request.removed) {
      final original = _base[url];
      if (original == null) { removals.add(url); } else { upserts.add(original); }
    }
    for (final row in request.changed) {
      final original = _base[row.url];
      upserts.add(original == null ? row : WebResource.newer(original, row));
    }
    final index = _index!;
    index.applyChanges(upserts: upserts, removals: removals);
    final tabs = <WebFilter, WebRankedTab>{};
    for (final filter in WebFilter.values) {
      final matches = index.search(request.query, filter, preference: request.preference);
      tabs[filter] = (matches: matches, related: index.relatedPdfs(request.query, filter,
        preference: request.preference, matches: matches));
    }
    return (tabs: tabs, suggestions: index.completeQuery(request.query),
      insufficient: index.needsLive(request.query, WebFilter.all,
        ranked: tabs[WebFilter.all]!.matches, preference: request.preference));
  }
}

void _workerMain(SendPort output) {
  final input = ReceivePort();
  final engine = _RankEngine();
  output.send(input.sendPort);
  input.listen((message) {
    final (id, request) = message as (int, _RankRequest);
    try { output.send((id, engine.rank(request), null)); }
    catch (error) { output.send((id, null, error.toString())); }
  });
}

WebRankResult _rankOnce(_RankRequest request) => _RankEngine().rank(request);

/// Keep the worker's index alive for the lifetime of the search screen.
class WebSearchWorker {
  final _local = _RankEngine();
  WebResourceIndex? _base;
  Map<String, WebResource> _overlay = {};
  bool _remote = false, _closed = false;
  Future<SendPort>? _starting;
  Isolate? _isolate;
  ReceivePort? _output, _errors, _exit;
  Completer<SendPort>? _ready;
  final _pending = <int, Completer<WebRankResult>>{};
  int _sequence = 0;

  Future<SendPort> _start() async {
    final ready = _ready = Completer<SendPort>();
    final output = _output = ReceivePort();
    final errors = _errors = ReceivePort();
    final exit = _exit = ReceivePort();
    output.listen((message) {
      if (message is SendPort) {
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      final (id, result, error) = message as (int, WebRankResult?, String?);
      final pending = _pending.remove(id);
      if (pending == null || pending.isCompleted) return;
      if (result != null) { pending.complete(result); }
      else { pending.completeError(StateError(error ?? 'Search failed')); }
    });
    errors.listen((error) => _fail(StateError('Search worker: $error')));
    exit.listen((_) => _fail(StateError('Search worker stopped')));
    // Listen for a startup error even if spawn has not returned yet.
    final handshake = ready.future.timeout(const Duration(seconds: 10));
    unawaited(handshake.then<void>((_) {}, onError: (Object _) {}));
    try {
      final isolate = await Isolate.spawn(_workerMain, output.sendPort,
        onError: errors.sendPort, onExit: exit.sendPort);
      if (_closed || !identical(_ready, ready)) {
        isolate.kill(priority: Isolate.immediate);
        throw StateError('Search worker closed');
      }
      _isolate = isolate;
      return await handshake;
    } catch (_) {
      if (identical(_ready, ready)) _fail(StateError('Search worker could not start'));
      rethrow;
    }
  }

  void _fail(Object error) {
    final ready = _ready;
    if (ready != null && !ready.isCompleted) ready.completeError(error);
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.completeError(error);
    }
    _pending.clear();
    _output?.close();
    _errors?.close();
    _exit?.close();
    _isolate?.kill(priority: Isolate.immediate);
    _output = _errors = _exit = null;
    _isolate = null;
    _ready = null;
    _starting = null;
    _base = null;
  }

  Future<WebRankResult> rank(WebResourceIndex base, Map<String, WebResource> overlay,
      String query, String preference) async {
    if (_closed) throw StateError('Search worker closed');
    final remote = base.resources.length + overlay.length > 250;
    final reset = !identical(base, _base) || remote != _remote;
    final request = (
      base: reset ? base.resources : null,
      changed: [for (final row in overlay.values)
        if (reset || _overlay[row.url]?.sameMetadata(row) != true) row],
      removed: reset ? <String>[] : _overlay.keys.where((url) => !overlay.containsKey(url)).toList(),
      query: query, preference: preference,
    );
    _base = base;
    _overlay = Map.of(overlay);
    _remote = remote;
    if (!remote) return _local.rank(request);
    final id = ++_sequence;
    try {
      final send = await (_starting ??= _start());
      if (_closed) throw StateError('Search worker closed');
      final result = Completer<WebRankResult>();
      _pending[id] = result;
      send.send((id, request));
      return await result.future.timeout(const Duration(seconds: 20));
    } catch (_) {
      if (_closed) rethrow;
      _fail(StateError('Search worker reset'));
      return compute(_rankOnce, (base: base.resources, changed: overlay.values.toList(),
        removed: <String>[], query: query, preference: preference));
    } finally {
      _pending.remove(id);
    }
  }

  void dispose() {
    _closed = true;
    _fail(StateError('Search worker closed'));
  }
}
