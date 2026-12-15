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
}
