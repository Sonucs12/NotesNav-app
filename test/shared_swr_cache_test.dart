import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/services/swr_cache.dart';
import 'package:notesnav_app/services/global_pdf_search.dart';
import 'package:http/http.dart' as http;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('unchanged catalog version renews cache without reading documents', () async {
    var now = DateTime(2026, 12, 20);
    var version = 'v1';
    var reads = 0;
    var checks = 0;
    Future<String> fetch(SwrCache cache, {bool force = false}) => cache.fetch<String>(
      key: 'catalog-a', ttl: const Duration(minutes: 30), forceRefresh: force,
      versions: () async { checks++; return {'catalog-a': version}; },
      fetcher: () async { reads++; return version; },
      encode: (v) => v, decode: (v) => v as String);
    final first = SwrCache(now: () => now);
    expect(await fetch(first), 'v1');
    expect(await fetch(first), 'v1');
    expect(checks, 1);
    now = now.add(const Duration(minutes: 31));
    final reopened = SwrCache(now: () => now);
    expect(await fetch(reopened), 'v1');
    expect(reads, 1);
    version = 'v2';
    now = now.add(const Duration(minutes: 31));
    expect(await fetch(reopened), 'v2');
    expect(reads, 2);
    expect(await fetch(reopened, force: true), 'v2');
    expect(reads, 3);
    now = now.add(const Duration(days: 1));
    expect(await fetch(reopened), 'v2');
    expect(reads, 4);
  });

  test('only changed subject versions fetch documents again', () async {
    var now = DateTime(2026, 12, 20);
    final cache = SwrCache(now: () => now);
    final versions = {'a': '1', 'b': '1'};
    final calls = <List<String>>[];
    Future<Map<String, String>> fetch() => cache.fetchMany<String>(
      keys: ['a', 'b'], ttl: const Duration(minutes: 30),
      versions: () async => Map.of(versions),
      fetcher: (keys) async {
        calls.add(keys);
        return {for (final key in keys) key: versions[key]!};
      },
      encode: (v) => v, decode: (v) => v as String);
    expect(await fetch(), {'a': '1', 'b': '1'});
    now = now.add(const Duration(minutes: 31));
    versions['b'] = '2';
    expect(await fetch(), {'a': '1', 'b': '2'});
    expect(calls, [['a', 'b'], ['b']]);
  });

  test('version endpoint failure keeps ordinary TTL refresh behavior', () async {
    var now = DateTime(2026, 12, 20);
    var reads = 0;
    final cache = SwrCache(now: () => now);
    Future<int> fetch() => cache.fetch<int>(key: 'catalog-b',
      ttl: const Duration(minutes: 30),
      versions: () async => null,
      fetcher: () async => ++reads, encode: (v) => v, decode: (v) => v as int);
    expect(await fetch(), 1);
    now = now.add(const Duration(minutes: 31));
    expect(await fetch(), 2);
  });

  test('semester batch reuses subject entries and persists across cache instances', () async {
    final first = SwrCache();
    final calls = <List<String>>[];
    Future<Map<String, List<String>>> load(List<String> keys) async {
      calls.add(keys);
      return {for (final key in keys) key: [key]};
    }
    Future<Map<String, List<String>>> fetch(SwrCache cache, List<String> keys) =>
      cache.fetchMany<List<String>>(keys: keys, ttl: const Duration(minutes: 5),
        fetcher: load, encode: (v) => v, decode: (raw) => List<String>.from(raw as List));
    await fetch(first, ['subject-a']);
    final semester = await fetch(first, ['subject-a', 'subject-b']);
    expect(semester.keys.toSet(), {'subject-a', 'subject-b'});
    expect(calls, [['subject-a'], ['subject-b']]);
    expect(await fetch(SwrCache(), ['subject-b']), {'subject-b': ['subject-b']});
    expect(calls.length, 2);
  });

  test('overlapping batches share in-flight subject requests', () async {
    final cache = SwrCache();
    final started = Completer<void>();
    final gate = Completer<void>();
    final calls = <List<String>>[];
    Future<Map<String, String>> fetch(List<String> keys) => cache.fetchMany<String>(
      keys: keys, ttl: const Duration(minutes: 5), encode: (v) => v, decode: (v) => v as String,
      fetcher: (missing) async {
        calls.add(missing);
        if (missing.contains('a')) { started.complete(); await gate.future; }
        return {for (final key in missing) key: key};
      });
    final single = fetch(['a']);
    await started.future;
    final batch = fetch(['a', 'b']);
    gate.complete();
    expect(await single, {'a':'a'});
    expect(await batch, {'a':'a','b':'b'});
    expect(calls, [['a'], ['b']]);
  });

  test('subject SWR emits complete cached semester and refreshes only expired keys', () async {
    var now = DateTime(2026, 1, 1);
    final cache = SwrCache(now: () => now);
    final calls = <List<String>>[];
    final gate = Completer<void>();
    var updated = false;
    Future<Map<String, String>> load(List<String> keys) async {
      calls.add(keys);
      if (updated) await gate.future;
      return {for (final key in keys) key: updated ? '$key-new' : key};
    }
    Stream<Map<String, String>> watch(List<String> keys) => cache.watchMany<String>(
      keys: keys, ttl: const Duration(minutes: 30), maxStale: const Duration(days: 7),
      fetcher: load, encode: (v) => v, decode: (v) => v as String);
    expect(await watch(['a']).toList(), [{'a': 'a'}]);
    now = now.add(const Duration(minutes: 20));
    expect(await watch(['a','b']).toList(), [{'a':'a','b':'b'}]);
    now = now.add(const Duration(minutes: 11));
    updated = true;
    final stream = StreamIterator(watch(['a','b']));
    expect(await stream.moveNext(), isTrue);
    expect(stream.current, {'a':'a','b':'b'});
    final refresh = stream.moveNext();
    gate.complete();
    expect(await refresh, isTrue);
    expect(stream.current, {'a':'a-new','b':'b'});
    expect(await stream.moveNext(), isFalse);
    expect(calls, [['a'], ['b'], ['a']]);
    expect(await watch(['a']).toList(), [{'a':'a-new'}]);
  });

  test('global search persists after process recreation and isolates accounts', () async {
    var now = DateTime(2026, 12, 18);
    var calls = 0;
    GlobalPdfSearch search(String uid, {bool offline = false}) => GlobalPdfSearch(
      userId: uid, cache: SwrCache(now: () => now),
      get: (_) async {
        calls++;
        if (offline) throw StateError('offline');
        return http.Response('{"pdfs":[{"id":"a","title":"OS Notes","isPremium":true,"driveUrl":"secret"}]}', 200);
      },
    );
    await search('a').search('OS');
    final reopened = await search('a', offline: true).search('os');
    expect(calls, 1);
    expect(reopened.single.note.resolvedPdfUrl, isNull);
    now = now.add(const Duration(minutes: 31));
    expect((await search('a', offline: true).search('OS')).single.note.id, 'a');
    expect(calls, 2);
    await expectLater(search('b', offline: true).search('OS'), throwsStateError);
    expect(calls, 3);
  });
}
