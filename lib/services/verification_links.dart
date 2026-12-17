import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Accept only this project's HTTPS Hosting verification actions. Firebase
/// may generate the link with a different API key from the Android key.
/// Never use the incoming key to configure Auth; check/apply the one-time
/// code with the existing Firebase instance instead.
String? verificationActionCode(String raw, {required String projectId}) {
  if (raw.length > 16384 || projectId.isEmpty) return null;
  final host = '$projectId.firebaseapp.com';
  try {
    Uri? uri = Uri.tryParse(raw);
    for (var depth = 0; depth < 3; depth++) {
      if (uri == null || uri.scheme != 'https' || uri.host != host ||
          uri.userInfo.isNotEmpty || (uri.hasPort && uri.port != 443)) {
        return null;
      }
      if (uri.path != '/__/auth/action' && uri.path != '/__/auth/links') return null;
      final params = uri.queryParametersAll;
      String? single(String key) {
        final values = params[key];
        return values?.length == 1 ? values!.single : null;
      }
      final mode = single('mode');
      if (mode == 'verifyEmail') {
        final code = single('oobCode');
        final key = single('apiKey');
        return code != null && code.isNotEmpty && code.length <= 4096 &&
            key != null && key.isNotEmpty ? code : null;
      }
      if (uri.path != '/__/auth/links' || params.containsKey('mode')) return null;
      // Firebase uses a link containing the escaped action URL. Dart's
      // queryParametersAll decodes its query value once.
      if (params.containsKey('link') && params.containsKey('deep_link_id')) return null;
      final nested = single('link') ?? single('deep_link_id');
      if (nested == null || nested.isEmpty) return null;
      uri = Uri.tryParse(nested);
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// One app-level listener receives cold and warm Android launches. Codes
/// stay in memory only; applying a code never creates an authenticated session.
class VerificationLinks {
  VerificationLinks._();
  static final instance = VerificationLinks._();
  static const _channel = MethodChannel('notesnav/verification_links');
  final verified = ValueNotifier<String?>(null);
  bool _started = false;
  bool _draining = false;
  bool _again = false;
  void Function(String, bool)? _message;

  void _notify(String message, {bool error = true}) => _message?.call(message, error);
  final _handled = <String>{};

  void start(void Function(String, bool) message) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || _started) return;
    _started = true;
    _message = message;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'linkAvailable') unawaited(_drain());
    });
    unawaited(_drain());
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _message = null;
    _channel.setMethodCallHandler(null);
    _handled.clear();
    verified.value = null;
  }

  Future<void> _drain() async {
    if (!_started) return;
    if (_draining) { _again = true; return; }
    _draining = true;
    try {
      do {
        _again = false;
        final links = await _channel.invokeListMethod<String>('takeLinks') ?? [];
        for (final link in links) {
          if (!_started) return;
          await _apply(link);
        }
      } while (_started && _again);
    } on PlatformException {
      _notify('Could not open the verification link. Verify in your browser or try again.');
    } on MissingPluginException {
      // Non-Android and older test hosts have no native link channel.
    } finally {
      _draining = false;
    }
  }

  Future<void> _apply(String link) async {
    try {
      final auth = FirebaseAuth.instance;
      final options = auth.app.options;
      final code = verificationActionCode(link, projectId: options.projectId);
      if (code == null) {
        _notify('Could not read this verification link. Request a new email or open the link in your browser.');
        return;
      }
      if (!_handled.add(code)) return;
      if (_handled.length > 16) _handled.remove(_handled.first);
      try {
        final info = await auth.checkActionCode(code);
        final email = info.data['email'];
        if (info.operation != ActionCodeInfoOperation.verifyEmail || email is! String || email.trim().isEmpty) {
          _notify('This link is not an email verification link.');
          return;
        }
        // Verify ownership of the address in the email. Do not sign in,
        // switch accounts, or trust a UID from the incoming URL.
        await auth.applyActionCode(code);
        if (!_started) return;
        verified.value = null;
        verified.value = email;
        _notify('Email verified. Continue with the verified account.', error: false);
      } on FirebaseAuthException catch (error) {
        _handled.remove(code);
        _notify(error.code == 'expired-action-code' || error.code == 'invalid-action-code'
          ? 'This link has expired or was already used. Check verification or request a new email.'
          : 'Could not verify your email. Check your connection and try again.');
      }
    } catch (_) {
      _notify('Could not verify your email. Try again or open the link in your browser.');
    }
  }
}
