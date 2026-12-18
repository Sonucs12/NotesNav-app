import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-local convenience list, intentionally retained on logout.
/// Only Google profile display name and email are stored, never credentials,
/// access tokens, Firebase sessions or purchase data.
class RememberedGoogleAccount {
  const RememberedGoogleAccount({required this.email, required this.name});
  final String email, name;
  String get key => email.trim().toLowerCase();

  Map<String, String> toJson() => {'email': email, 'name': name};
}

class GoogleAccountHistory {
  GoogleAccountHistory({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static final instance = GoogleAccountHistory();
  static const _key = 'notesnav.remembered.google.accounts.v1';
  static const limit = 10;
  final FlutterSecureStorage _storage;
  Future<void> _tail = Future<void>.value();

  Future<List<RememberedGoogleAccount>> _read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return const [];
      final rows = jsonDecode(raw);
      if (rows is! List) return const [];
      final seen = <String>{};
      final accounts = <RememberedGoogleAccount>[];
      for (final row in rows) {
        if (row is! Map || row['email'] is! String || row['name'] is! String) continue;
        final account = RememberedGoogleAccount(
          email: (row['email'] as String).trim(), name: (row['name'] as String).trim());
        if (account.email.isEmpty || account.email.length > 320 ||
            !seen.add(account.key)) continue;
        accounts.add(account);
        if (accounts.length == limit) break;
      }
      return List.unmodifiable(accounts);
    } catch (_) { return const []; }
  }

  Future<List<RememberedGoogleAccount>> load() async {
    await _tail;
    return _read();
  }

  Future<void> _mutate(List<RememberedGoogleAccount> Function(List<RememberedGoogleAccount>) update) {
    final work = _tail.then((_) async {
      final old = await _read();
      final next = update(old);
      if (jsonEncode(old.map((e) => e.toJson()).toList()) ==
          jsonEncode(next.map((e) => e.toJson()).toList())) return;
      if (next.isEmpty) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: jsonEncode(next.map((e) => e.toJson()).toList()));
      }
    }).catchError((Object _) { /* Sign-in must work even if history is unavailable. */ });
    _tail = work;
    return work;
  }

  Future<void> remember(RememberedGoogleAccount account) {
    if (account.key.isEmpty || account.email.length > 320) return Future<void>.value();
    return _mutate((old) => [account, ...old.where((e) => e.key != account.key).take(limit - 1)]);
  }

  Future<void> rememberUser(User? user) {
    if (user == null) return Future<void>.value();
    final provider = user.providerData.where((p) => p.providerId == 'google.com').firstOrNull;
    final email = provider?.email?.trim();
    if (email == null || email.isEmpty) return Future<void>.value();
    return remember(RememberedGoogleAccount(email: email,
      name: provider?.displayName?.trim() ?? user.displayName?.trim() ?? ''));
  }

  Future<void> remove(RememberedGoogleAccount account) =>
      _mutate((old) => old.where((e) => e.key != account.key).toList());
}
