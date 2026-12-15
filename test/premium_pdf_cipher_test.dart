import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/premium_pdf_cipher.dart';

void main() {
  test('premium PDF is encrypted, scoped, authenticated and survives reopening', () async {
    final keys = <String, String>{};
    PremiumPdfCipher cipher() => PremiumPdfCipher(
      readKey: (name) async => keys[name],
      writeKey: (name, value) async { keys[name] = value; },
    );
    final bytes = Uint8List.fromList('%PDF-1.7\nPrivate note'.codeUnits);
    final first = await cipher().encrypt(bytes, 'alice', 'note');
    final second = await cipher().encrypt(bytes, 'alice', 'note');
    expect(PremiumPdfCipher.isEncrypted(first), isTrue);
    expect(PremiumPdfCipher.isPdf(first), isFalse);
    expect(first, isNot(equals(second)));
    expect(await cipher().decrypt(first, 'alice', 'note'), bytes);
    await expectLater(cipher().decrypt(first, 'alice', 'other'), throwsA(anything));
    await expectLater(cipher().decrypt(first, 'bob', 'note'), throwsA(anything));
    final damaged = Uint8List.fromList(first)..[first.length - 1] ^= 1;
    await expectLater(cipher().decrypt(damaged, 'alice', 'note'), throwsA(anything));
    expect(keys.length, 1);
  });
}
