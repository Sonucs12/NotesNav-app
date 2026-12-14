import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/update_service.dart';

Map<String, dynamic> asset(String name, int size) => {
  'name': name,
  'size': size,
  'browser_download_url': 'https://github.com/example/app/releases/download/build-21/$name',
  'digest': 'sha256:test',
};

void main() {
  final assets = [
    asset('NotesNav.apk', 75),
    asset('NotesNav-arm64.apk', 27),
    asset('NotesNav-armv7.apk', 25),
    asset('NotesNav-x64.apk', 29),
  ];

  test('each ABI prefers its own smaller APK over the universal file', () {
    expect(selectUpdateAsset(21, assets, Abi.androidArm64)?.size, 27);
    expect(selectUpdateAsset(21, assets, Abi.androidArm)?.size, 25);
    expect(selectUpdateAsset(21, assets, Abi.androidX64)?.size, 29);
  });

  test('legacy releases still resolve to the universal APK', () {
    expect(selectUpdateAsset(20, [assets.first], Abi.androidArm)?.size, 75);
  });

  test('another ABI is never selected as a fallback', () {
    expect(selectUpdateAsset(21, [assets[1]], Abi.androidArm), isNull);
  });
}
