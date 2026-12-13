import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight SWR (Stale-While-Revalidate) cache for NotesNav mobile:
/// 1. In-memory cache with TTL.
/// 2. In-flight request deduplication (concurrent callers share one Firestore read).
/// 3. Persistent SharedPreferences cache so app restarts don't re-read Firestore
///    within the TTL window (protects Firebase free-tier quota).
class SwrCache {
  SwrCache._();
  static final SwrCache instance = SwrCache._();

  static const _prefix = 'notesnav_swr_v1:';

  final Map<String, _MemoryEntry<dynamic>> _memory = {};
  final Map<String, Future<dynamic>> _inflight = {};
  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// Fetches [key] from memory or disk if fresh within [ttl], otherwise runs
  /// [fetcher] (deduplicating concurrent calls) and caches the result.
  Future<T> fetch<T>({
    required String key,
    required Duration ttl,
    required Future<T> Function() fetcher,
    required Object? Function(T value) encode,
    required T Function(Object? raw) decode,
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    if (!forceRefresh) {
      final mem = _memory[key];
      if (mem != null && (now - mem.cachedAtMs) < ttl.inMilliseconds) {
        return mem.value as T;
      }

      final prefs = await _getPrefs();
      final rawStr = prefs.getString('$_prefix$key');
      if (rawStr != null && rawStr.isNotEmpty) {
        try {
          final envelope = jsonDecode(rawStr) as Map<String, dynamic>;
          final cachedAtMs = (envelope['t'] as num?)?.toInt() ?? 0;
          if ((now - cachedAtMs) < ttl.inMilliseconds) {
            final value = decode(envelope['v']);
            _memory[key] = _MemoryEntry<T>(value, cachedAtMs);
            return value;
          }
        } catch (_) {
          // Ignore corrupt disk entry and re-fetch.
        }
      }
    }

    final existing = _inflight[key];
    if (existing != null) {
      return await existing as T;
    }

    final future = () async {
      final value = await fetcher();
      await mutate<T>(key: key, value: value, encode: encode);
      return value;
    }();

    _inflight[key] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(key);
    }
  }

  /// Optimistically updates both memory and disk cache (like SWR `mutate(data, false)`).
  Future<void> mutate<T>({
    required String key,
    required T value,
    required Object? Function(T value) encode,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _memory[key] = _MemoryEntry<T>(value, now);
    try {
      final prefs = await _getPrefs();
      await prefs.setString(
        '$_prefix$key',
        jsonEncode({'t': now, 'v': encode(value)}),
      );
    } catch (_) {
      // Non-fatal if disk write fails.
    }
  }

  Future<void> invalidate(String key) async {
    _memory.remove(key);
    final prefs = await _getPrefs();
    await prefs.remove('$_prefix$key');
  }
}

class _MemoryEntry<T> {
  const _MemoryEntry(this.value, this.cachedAtMs);

  final T value;
  final int cachedAtMs;
}
