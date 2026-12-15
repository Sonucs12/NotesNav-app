import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Authenticated envelope: versioned magic, nonce, tag, ciphertext.
/// The account and note ID are authenticated along with the PDF bytes.
class PremiumPdfCipher {
  PremiumPdfCipher({Future<String?> Function(String)? readKey,
    Future<void> Function(String, String)? writeKey})
      : _readKey = readKey ?? _readSecure,
        _writeKey = writeKey ?? _writeSecure;

  static final instance = PremiumPdfCipher();
  static const maxPdfBytes = 32 * 1024 * 1024;
  static const _magic = [78, 78, 80, 68, 70, 1];
  static const _nonceSize = 12;
  static const overhead = 6 + _nonceSize + 16;
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device),
  );
  final Future<String?> Function(String) _readKey;
  final Future<void> Function(String, String) _writeKey;
  final _algorithm = AesGcm.with256bits();
  final _pendingKeys = <String, Future<SecretKey>>{};

  static Future<String?> _readSecure(String key) => _storage.read(key: key);
  static Future<void> _writeSecure(String key, String value) =>
      _storage.write(key: key, value: value);

  Future<SecretKey> _key(String scope, {required bool create}) async {
    final name = 'notesnav.premium.v1.$scope';
    final pending = _pendingKeys[name];
    if (pending != null) return pending;
    final future = () async {
      final stored = await _readKey(name);
      if (stored != null) {
        final bytes = base64Decode(stored);
        if (bytes.length != 32) throw const FormatException('Invalid PDF key');
        return SecretKey(bytes);
      }
      if (!create) throw const FormatException('Offline PDF key is unavailable');
      final key = await _algorithm.newSecretKey();
      await _writeKey(name, base64Encode(await key.extractBytes()));
      return key;
    }();
    _pendingKeys[name] = future;
    try {
      return await future;
    } finally {
      if (identical(_pendingKeys[name], future)) _pendingKeys.remove(name);
    }
  }

  static bool isEncrypted(List<int> bytes) => bytes.length >= _magic.length &&
      List.generate(_magic.length, (i) => bytes[i] == _magic[i]).every((v) => v);
  static bool isPdf(List<int> bytes) => bytes.length >= 4 &&
      bytes[0] == 37 && bytes[1] == 80 && bytes[2] == 68 && bytes[3] == 70;

  List<int> _aad(String scope, String noteId) =>
      utf8.encode(jsonEncode(['notesnav-premium-v1', scope, noteId]));

  Future<Uint8List> encrypt(Uint8List bytes, String scope, String noteId) async {
    if (bytes.length > maxPdfBytes || !isPdf(bytes)) {
      throw const FormatException('Unsupported premium PDF');
    }
    final key = await _key(scope, create: true);
    return compute(_encryptPdf, (bytes: bytes, key: await key.extractBytes(),
      aad: _aad(scope, noteId)));
  }

  Future<Uint8List> decrypt(Uint8List bytes, String scope, String noteId) async {
    if (bytes.length < overhead || bytes.length > maxPdfBytes + overhead ||
        !isEncrypted(bytes)) throw const FormatException('Invalid encrypted PDF');
    final key = await _key(scope, create: false);
    return compute(_decryptPdf, (bytes: bytes, key: await key.extractBytes(),
      aad: _aad(scope, noteId)));
  }
}

// Crypto runs in a worker isolate; secure key storage stays on the main isolate.
typedef _PdfCryptoInput = ({Uint8List bytes, List<int> key, List<int> aad});

Future<Uint8List> _encryptPdf(_PdfCryptoInput input) async {
  final box = await AesGcm.with256bits().encrypt(input.bytes,
    secretKey: SecretKey(input.key), aad: input.aad);
  return (BytesBuilder(copy: false)
    ..add(PremiumPdfCipher._magic)..add(box.nonce)..add(box.mac.bytes)
    ..add(box.cipherText)).takeBytes();
}

Future<Uint8List> _decryptPdf(_PdfCryptoInput input) async {
  final start = PremiumPdfCipher._magic.length;
  const overhead = PremiumPdfCipher.overhead;
  final box = SecretBox(
    Uint8List.sublistView(input.bytes, overhead),
    nonce: Uint8List.sublistView(input.bytes, start, start + PremiumPdfCipher._nonceSize),
    mac: Mac(Uint8List.sublistView(input.bytes, start + PremiumPdfCipher._nonceSize, overhead)),
  );
  final plain = Uint8List.fromList(await AesGcm.with256bits().decrypt(box,
    secretKey: SecretKey(input.key), aad: input.aad));
  if (!PremiumPdfCipher.isPdf(plain)) throw const FormatException('Invalid PDF data');
  return plain;
}
