import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One cache for metadata across screens, with RAM and persistent disk tiers.
/// Fresh values avoid network requests. Optional stale-on-error is for public
/// catalog data only; never enable it for authorization or purchase state.
class SwrCache {
  SwrCache({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final SwrCache instance = SwrCache();

  static const _prefix = 'notesnav_swr_v1:';
  final DateTime Function() _now;
  final Map<String, _MemoryEntry<dynamic>> _memory = {};
  final Map<String, Future<dynamic>> _inflight = {};
  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<_MemoryEntry<T>?> _read<T>(String key, T Function(Object?) decode) async {
    final mem = _memory[key];
    if (mem != null) return _MemoryEntry<T>(mem.value as T, mem.cachedAtMs, version: mem.version, sourceAtMs: mem.sourceAtMs);
    try {
      final raw = (await _getPrefs()).getString('$_prefix$key');
      if (raw == null) return null;
      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      final stamp = (envelope['t'] as num?)?.toInt() ?? 0;
      final entry = _MemoryEntry<T>(decode(envelope['v']), stamp,
        version: envelope['version'] as String?, sourceAtMs: (envelope['sourceAt'] as num?)?.toInt());
      // A network result might have landed during the disk read.
      final latest = _memory[key];
      if (latest != null) return _MemoryEntry<T>(latest.value as T, latest.cachedAtMs, version: latest.version, sourceAtMs: latest.sourceAtMs);
      _memory[key] = entry;
      return entry;
    } catch (_) {
      return null;
    }
  }

  bool _within<T>(_MemoryEntry<T>? entry, Duration duration) {
    if (entry == null) return false;
    final age = _now().millisecondsSinceEpoch - entry.cachedAtMs;
    return age >= 0 && age < duration.inMilliseconds;
  }

  /// Read fresh cached metadata without starting a request. Never treat this
  /// as a new authorization result.
  Future<T?> peekFresh<T>(String key, Duration ttl, T Function(Object?) decode) async {
    final entry = await _read<T>(key, decode);
    return _within(entry, ttl) ? entry!.value : null;
  }

  Future<T> fetch<T>({
    required String key,
    required Duration ttl,
    required Future<T> Function() fetcher,
    required Object? Function(T value) encode,
    required T Function(Object? raw) decode,
    bool forceRefresh = false,
    Duration? staleIfError,
    Future<Map<String, String>?> Function()? versions,
    Duration maxVersionAge = const Duration(days: 1),
  }) async {
    final values = await fetchMany<T>(
      keys: [key], ttl: ttl, encode: encode, decode: decode,
      forceRefresh: forceRefresh, staleIfError: staleIfError,
      versions: versions, maxVersionAge: maxVersionAge,
      fetcher: (_) async => {key: await fetcher()},
    );
    return values[key] as T;
  }

  /// Opt-in stale-while-revalidate for display-only catalog metadata.
  /// A fresh entry emits once without I/O; a usable stale entry emits first,
  /// then shares the normal deduplicated refresh. Equal content never emits
  /// again, but its successful refresh still renews the cache timestamp.
  /// Authorization and payment callers must keep using the strict fetch API.
  Stream<T> watch<T>({
    required String key,
    required Duration ttl,
    required Duration maxStale,
    required Future<T> Function() fetcher,
    required Object? Function(T value) encode,
    required T Function(Object? raw) decode,
    void Function()? onMiss,
    bool Function()? isActive,
    Future<Map<String, String>?> Function()? versions,
    Duration maxVersionAge = const Duration(days: 1),
  }) async* {
    bool active() => isActive?.call() ?? true;
    final cached = await _read<T>(key, decode);
    if (!active()) return;
    if (cached != null && _within(cached, maxStale)) {
      // Capture before yielding so comparison reflects the displayed data.
      final previous = jsonEncode(encode(cached.value));
      yield cached.value;
      if (!active() || _within(cached, ttl)) return;
      try {
        final fresh = await fetch<T>(key: key, ttl: ttl,
          fetcher: fetcher, encode: encode, decode: decode,
          versions: versions, maxVersionAge: maxVersionAge);
        if (active() && jsonEncode(encode(fresh)) != previous) yield fresh;
      } catch (_) {
        // A failed revalidation must never replace displayed cached data.
      }
      return;
    }
    onMiss?.call();
    if (!active()) return;
    final fresh = await fetch<T>(key: key, ttl: ttl,
      fetcher: fetcher, encode: encode, decode: decode,
          versions: versions, maxVersionAge: maxVersionAge);
    if (active()) yield fresh;
  }

  /// The batched equivalent of watch. A complete cached set is emitted
  /// immediately. Missing subjects are fetched together, never one by one.
  Stream<Map<String, T>> watchMany<T>({
    required Iterable<String> keys,
    required Duration ttl,
    required Duration maxStale,
    required Future<Map<String, T>> Function(List<String> missing) fetcher,
    required Object? Function(T value) encode,
    required T Function(Object? raw) decode,
    bool Function()? isActive,
    Future<Map<String, String>?> Function()? versions,
    Duration maxVersionAge = const Duration(days: 1),
  }) async* {
    bool active() => isActive?.call() ?? true;
    final unique = keys.toSet().toList();
    final entries = await Future.wait(unique.map((key) => _read<T>(key, decode)));
    if (!active()) return;
    final cached = <String, T>{
      for (var i = 0; i < unique.length; i++)
        if (_within(entries[i], maxStale)) unique[i]: entries[i]!.value,
    };
    String fingerprint(Map<String, T> values) =>
      jsonEncode([for (final key in unique) encode(values[key] as T)]);
    final complete = cached.length == unique.length;
    if (complete) {
      final before = fingerprint(cached);
      yield cached;
      if (!active() || entries.every((e) => _within(e, ttl))) return;
      try {
        final fresh = await fetchMany<T>(keys: unique, ttl: ttl,
          fetcher: fetcher, encode: encode, decode: decode,
          versions: versions, maxVersionAge: maxVersionAge);
        if (active() && fingerprint(fresh) != before) yield fresh;
      } catch (_) {
        // Keep the previous complete display if refresh fails.
      }
      return;
    }
    final fresh = await fetchMany<T>(keys: unique, ttl: ttl,
      fetcher: fetcher, encode: encode, decode: decode, staleIfError: maxStale,
      versions: versions, maxVersionAge: maxVersionAge);
    if (active()) yield fresh;
  }

  /// Claims each missing key before starting the network batch. A subject
  /// request and a semester request can therefore share the same pending result.
  Future<Map<String, T>> fetchMany<T>({
    required Iterable<String> keys,
    required Duration ttl,
    required Future<Map<String, T>> Function(List<String> missing) fetcher,
    required Object? Function(T value) encode,
    required T Function(Object? raw) decode,
    bool forceRefresh = false,
    Duration? staleIfError,
    Future<Map<String, String>?> Function()? versions,
    Duration maxVersionAge = const Duration(days: 1),
  }) async {
    final unique = keys.toSet().toList();
    final entries = await Future.wait(unique.map((key) => _read<T>(key, decode)));
    final pending = <String, Future<T>>{};
    final claims = <String, Completer<T>>{};
    final previous = <String, _MemoryEntry<T>>{};
    for (var i = 0; i < unique.length; i++) {
      final key = unique[i];
      final latest = _memory[key];
      final cached = latest == null ? entries[i] : _MemoryEntry<T>(latest.value as T, latest.cachedAtMs, version: latest.version, sourceAtMs: latest.sourceAtMs);
      if (!forceRefresh && _within(cached, ttl)) {
        pending[key] = Future.value(cached!.value);
        continue;
      }
      final running = _inflight[key];
      if (running != null) {
        pending[key] = running.then((value) => value as T);
      } else {
        if (cached != null) previous[key] = cached;
        final claim = Completer<T>();
        claims[key] = claim;
        _inflight[key] = claim.future;
        pending[key] = claim.future;
      }
      if (staleIfError != null && _within(cached, staleIfError)) {
        pending[key] = pending[key]!.then<T>((value) => value,
          onError: (Object _, StackTrace __) => cached!.value);
      }
    }
    // Attach error handlers before any asynchronous fetch can complete.
    final result = Future.wait(pending.entries.map((e) async => MapEntry(e.key, await e.value)));
    if (claims.isNotEmpty) {
      unawaited(() async {
        try {
          Map<String, String>? tokens;
          if (versions != null) {
            try { tokens = await versions(); } catch (_) {}
          }
          final reused = <String, _MemoryEntry<T>>{};
          if (!forceRefresh && tokens != null) {
            for (final key in claims.keys) {
              final old = previous[key];
              if (old == null || old.version == null || old.version != tokens[key]) continue;
              final age = _now().millisecondsSinceEpoch - old.sourceAtMs;
              if (age >= 0 && age < maxVersionAge.inMilliseconds) reused[key] = old;
            }
          }
          final missing = claims.keys.where((key) => !reused.containsKey(key)).toList();
          final fetched = <String, T>{
            if (missing.isNotEmpty) ...(await fetcher(missing)),
            for (final entry in reused.entries) entry.key: entry.value.value,
          };
          for (final e in claims.entries) {
            final key = e.key;
            if (!fetched.containsKey(key)) {
              e.value.completeError(StateError('Missing cache result for $key'));
              continue;
            }
            final value = fetched[key] as T;
            if (identical(_inflight[key], e.value.future)) {
              await mutate<T>(key: key, value: value, encode: encode,
                version: tokens?[key], sourceAtMs: reused[key]?.sourceAtMs);
            }
            e.value.complete(value);
          }
        } catch (error, stack) {
          for (final claim in claims.values) {
            if (!claim.isCompleted) claim.completeError(error, stack);
          }
        } finally {
          for (final e in claims.entries) {
            if (identical(_inflight[e.key], e.value.future)) _inflight.remove(e.key);
          }
        }
      }());
    }
    return Map.fromEntries(await result);
  }

  Future<void> mutate<T>({
    required String key,
    required T value,
    required Object? Function(T value) encode,
    String? version,
    int? sourceAtMs,
  }) async {
    final now = _now().millisecondsSinceEpoch;
    _memory[key] = _MemoryEntry<T>(value, now, version: version, sourceAtMs: sourceAtMs);
    try {
      final prefs = await _getPrefs();
      // Do not overwrite a more recent mutation or invalidation.
      if (_memory[key]?.cachedAtMs != now || !identical(_memory[key]?.value, value)) return;
      await prefs.setString('$_prefix$key', jsonEncode({'t': now, 'v': encode(value), if (version != null) 'version': version, 'sourceAt': sourceAtMs ?? now}));
    } catch (_) {
      // Non-fatal if disk write fails.
    }
  }

  /// Make entries count as older than [ttl] without dropping their data or
  /// version. The next watch then shows the cached list at once and runs the
  /// usual version check: same version reuses the cache, a new one re-reads.
  Future<void> markStale(Iterable<String> keys, Duration ttl) async {
    final stamp = _now().millisecondsSinceEpoch - ttl.inMilliseconds - 1000;
    final prefs = await _getPrefs();
    for (final key in keys) {
      final entry = _memory[key];
      if (entry != null) {
        _memory[key] = _MemoryEntry<dynamic>(entry.value, stamp,
            version: entry.version, sourceAtMs: entry.sourceAtMs);
      }
      final raw = prefs.getString('$_prefix$key');
      if (raw == null) continue;
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        map['t'] = stamp;
        await prefs.setString('$_prefix$key', jsonEncode(map));
      } catch (_) {}
    }
  }

  /// [markStale] for every cached key (memory or disk) that matches.
  Future<void> markStaleMatching(bool Function(String) matches, Duration ttl) async {
    final prefs = await _getPrefs();
    final keys = <String>{
      ..._memory.keys.where(matches),
      ...prefs.getKeys().where((key) => key.startsWith(_prefix))
        .map((key) => key.substring(_prefix.length)).where(matches),
    };
    await markStale(keys, ttl);
  }

  Future<void> invalidate(String key) async {
    _memory.remove(key);
    _inflight.remove(key);
    final prefs = await _getPrefs();
    await prefs.remove('$_prefix$key');
  }

  Future<void> invalidatePrefix(String prefix) => invalidateMatching((key) => key.startsWith(prefix));

  Future<void> invalidateMatching(bool Function(String) matches) async {
    final prefs = await _getPrefs();
    final keys = <String>{
      ..._memory.keys.where(matches),
      ..._inflight.keys.where(matches),
      ...prefs.getKeys().where((key) => key.startsWith(_prefix))
        .map((key) => key.substring(_prefix.length)).where(matches),
    };
    await Future.wait(keys.map(invalidate));
  }

  /// Bound search-query metadata without evicting course or purchase entries.
  Future<void> trimPrefix(String prefix, int limit) async {
    final prefs = await _getPrefs();
    final keys = <String>{
      ..._memory.keys.where((key) => key.startsWith(prefix)),
      ...prefs.getKeys().where((key) => key.startsWith('$_prefix$prefix'))
        .map((key) => key.substring(_prefix.length)),
    };
    if (keys.length <= limit) return;
    int stamp(String key) {
      final mem = _memory[key];
      if (mem != null) return mem.cachedAtMs;
      try {
        final data = jsonDecode(prefs.getString('$_prefix$key') ?? '{}') as Map;
        return (data['t'] as num?)?.toInt() ?? 0;
      } catch (_) { return 0; }
    }
    final sorted = keys.toList()..sort((a, b) => stamp(b).compareTo(stamp(a)));
    for (final key in sorted.skip(limit)) {
      if (!_inflight.containsKey(key)) await invalidate(key);
    }
  }
}

class _MemoryEntry<T> {
  const _MemoryEntry(this.value, this.cachedAtMs, {this.version, int? sourceAtMs})
      : sourceAtMs = sourceAtMs ?? cachedAtMs;
  final T value;
  final int cachedAtMs, sourceAtMs;
  final String? version;
}
