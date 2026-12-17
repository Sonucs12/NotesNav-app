import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Stable local account namespace. A signed-out installation has its own
/// guest namespace; authenticated accounts use a hash of their Firebase UID.
/// The prefix option preserves existing on-disk paths for older services.
String accountStorageScope(String? userId, {String uidPrefix = 'uid-'}) =>
    userId == null ? 'guest' : '$uidPrefix${sha256.convert(utf8.encode(userId))}';
