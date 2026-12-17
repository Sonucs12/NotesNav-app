import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/release_integrity.dart';

void main() {
  test('non-enforced development builds do not invoke native verification', () async {
    expect(await checkReleaseIntegrity(enforce: false,
      verify: () async => throw StateError('Should not run')), isTrue);
  });
  test('release startup allows only a positive certificate check', () async {
    expect(await checkReleaseIntegrity(enforce: true, verify: () async => true), isTrue);
    expect(await checkReleaseIntegrity(enforce: true, verify: () async => false), isFalse);
    expect(await checkReleaseIntegrity(enforce: true, verify: () async => null), isFalse);
    expect(await checkReleaseIntegrity(enforce: true,
      verify: () async => throw MissingPluginException()), isFalse);
  });
}
