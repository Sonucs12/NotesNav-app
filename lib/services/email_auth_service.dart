import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_errors.dart';
import 'account_onboarding.dart';

/// Google accounts already establish identity with their provider. Password
/// accounts must verify their email before accessing account-scoped data.
bool requiresEmailVerification(User? user) => user != null &&
    !user.emailVerified && user.providerData.any((p) => p.providerId == 'password');

User? verifiedAccount(User? user) => requiresEmailVerification(user) ? null : user;

class EmailVerificationSession {
  const EmailVerificationSession({required this.uid, required this.email});
  final String uid;
  final String email;
}

/// Uses the same Firebase project and UID-based account session as Google.
class EmailAuthService {
  const EmailAuthService();

  Future<bool> authenticate(String email, String password, {required bool register}) async {
    final auth = FirebaseAuth.instance;
    final result = register
        ? await auth.createUserWithEmailAndPassword(email: email, password: password)
        : await auth.signInWithEmailAndPassword(email: email, password: password);
    final isNew = result.additionalUserInfo?.isNewUser ?? register;
    final uid = result.user?.uid;
    if (isNew && uid != null) await AccountOnboarding.markPending(uid);
    return isNew;
  }

  EmailVerificationSession? get pendingVerification {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !requiresEmailVerification(user)) return null;
    return EmailVerificationSession(uid: user.uid, email: user.email ?? '');
  }

  User _sameUser(EmailVerificationSession session) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != session.uid) {
      throw const AppFailure('Your session changed. Please sign in again.');
    }
    return user;
  }

  Future<bool> checkVerified(EmailVerificationSession session) async {
    await _sameUser(session).reload();
    final user = _sameUser(session);
    if (!user.emailVerified) return false;
    // Refresh the email_verified token claim before any protected reads.
    await user.getIdToken(true);
    return true;
  }

  String _cooldownKey(EmailVerificationSession session) =>
      'notesnav_verify_sent_at:${session.uid}';

  Future<DateTime?> resendAvailableAt(EmailVerificationSession session) async {
    final prefs = await SharedPreferences.getInstance();
    final sent = prefs.getInt(_cooldownKey(session));
    return sent == null ? null : DateTime.fromMillisecondsSinceEpoch(sent)
        .add(const Duration(seconds: 60));
  }

  Future<void> sendVerification(EmailVerificationSession session) async {
    _sameUser(session);
    final available = await resendAvailableAt(session);
    if (available != null && available.isAfter(DateTime.now())) {
      throw const AppFailure('Please wait before requesting another verification email.');
    }
    final prefs = await SharedPreferences.getInstance();
    // Record the attempt, even if the network response is lost.
    await prefs.setInt(_cooldownKey(session), DateTime.now().millisecondsSinceEpoch);
    final user = _sameUser(session);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final project = FirebaseAuth.instance.app.options.projectId;
      try {
        await user.sendEmailVerification(ActionCodeSettings(
          url: 'https://$project.firebaseapp.com/',
          handleCodeInApp: true,
          androidPackageName: 'com.example.notesnav_app',
          androidInstallApp: false,
        ));
        return;
      } on FirebaseAuthException catch (error) {
        // If mobile linking is not configured, keep the existing working
        // browser verification. Do not retry ambiguous network/rate errors.
        if (!const {'invalid-continue-uri', 'unauthorized-continue-uri',
          'missing-android-pkg-name', 'invalid-dynamic-link-domain',
          'invalid-hosting-link-domain', 'invalid-link-domain'}.contains(error.code)) {
          rethrow;
        }
      }
    }
    await _sameUser(session).sendEmailVerification();
  }

  Future<void> cancelVerification(EmailVerificationSession session) async {
    if (FirebaseAuth.instance.currentUser?.uid == session.uid) {
      await FirebaseAuth.instance.signOut();
    }
  }

  Future<void> resetPassword(String email) =>
      FirebaseAuth.instance.sendPasswordResetEmail(email: email);
}

String emailAuthError(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email': return 'Enter a valid email address.';
      case 'invalid-credential':
      case 'invalid-login-credentials':
      case 'wrong-password':
      case 'user-not-found': return 'Email or password is incorrect.';
      case 'email-already-in-use':
        return 'This email already has an account. Sign in with your existing method or reset your password.';
      case 'account-exists-with-different-credential':
        return 'Use the sign-in method you originally used for this email.';
      case 'weak-password': return 'Choose a stronger password.';
      case 'operation-not-allowed': return 'Email sign-in is not enabled yet. Continue with Google.';
      case 'user-disabled': return 'This account is disabled. Contact support.';
    }
  }
  return friendlyError(error, fallback: 'Could not complete the request. Try again.');
}
