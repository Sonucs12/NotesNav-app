import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notesnav_app/services/profile_photo_cache.dart';

void main() {
  test('photo cache reuses disk across instances and isolates account and URL', () async {
    final folder = await Directory.systemTemp.createTemp('profile-photo-');
    addTearDown(() => folder.delete(recursive: true));
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response.bytes([1, 2, 3], 200,
        headers: {'content-type': 'image/png'});
    });
    addTearDown(client.close);
    ProfilePhotoCache cache() => ProfilePhotoCache(directory: () async => folder, client: client);
    const url = 'https://example.com/photo.png';
    final first = cache();
    final files = await Future.wait([first.load('alice', url), first.load('alice', url)]);
    expect(files.first, isNotNull);
    expect(files.last?.path, files.first?.path);
    expect(requests, 1);
    expect((await cache().load('alice', url))?.path, files.first?.path);
    expect(requests, 1);
    expect((await cache().load('bob', url))?.path, isNot(files.first?.path));
    expect((await cache().load('alice', '$url?v=2'))?.path, isNot(files.first?.path));
    expect(requests, 3);
  });

  test('invalid or failed photo does not become a cached entry', () async {
    final folder = await Directory.systemTemp.createTemp('profile-photo-fail-');
    addTearDown(() => folder.delete(recursive: true));
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('not found', 404);
    });
    addTearDown(client.close);
    final cache = ProfilePhotoCache(directory: () async => folder, client: client);
    expect(await cache.load('user', null), isNull);
    expect(await cache.load('user', 'https://example.com/photo'), isNull);
    expect(await cache.load('user', 'https://example.com/photo'), isNull);
    expect(requests, 2);
  });

  test('cache is capped and expired photos are refreshed', () async {
    final folder = await Directory.systemTemp.createTemp('profile-photo-cap-');
    addTearDown(() => folder.delete(recursive: true));
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response.bytes([1, 2, 3], 200,
          headers: {'content-type': 'image/png'});
    });
    addTearDown(client.close);
    final cache = ProfilePhotoCache(directory: () async => folder, client: client);
    for (var i = 0; i < 6; i++) {
      expect(await cache.load('user', 'https://example.com/$i.png'), isNotNull);
    }
    final files = Directory('${folder.path}/profile_photos');
    expect(files.listSync().length, ProfilePhotoCache.maxEntries);
    final last = (await cache.load('user', 'https://example.com/5.png'))!;
    expect(requests, 6);
    last.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 8)));
    expect(await cache.load('user', 'https://example.com/5.png'), isNotNull);
    expect(requests, 7);
    await cache.clear();
    expect(files.existsSync(), isFalse);
  });

  test('logout discards an unfinished download and preserves other files', () async {
    final folder = await Directory.systemTemp.createTemp('profile-photo-logout-');
    addTearDown(() => folder.delete(recursive: true));
    final pdf = File('${folder.path}/saved.pdf')..writeAsStringSync('PDF');
    final started = Completer<void>();
    final response = Completer<http.Response>();
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      if (requests == 1) {
        started.complete();
        return response.future;
      }
      return http.Response.bytes([1, 2, 3], 200,
          headers: {'content-type': 'image/png'});
    });
    addTearDown(client.close);
    final cache = ProfilePhotoCache(directory: () async => folder, client: client);
    const url = 'https://example.com/avatar.png';
    final pending = cache.load('user', url);
    await started.future;
    await cache.clear();
    response.complete(http.Response.bytes([1, 2, 3], 200,
        headers: {'content-type': 'image/png'}));
    expect(await pending, isNull);
    expect(Directory('${folder.path}/profile_photos').existsSync(), isFalse);
    expect(pdf.existsSync(), isTrue);
    expect(await cache.load('user', url), isNotNull);
    expect(requests, 2);
  });
}
