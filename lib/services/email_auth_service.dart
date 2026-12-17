import 'package:firebase_auth/firebase_auth.dart';

import 'app_errors.dart';

/// Uses the same Firebase project and UID-based account session as Google.
class EmailAuthService {
  const EmailAuthService();

  Future<bool> authenticate(String email, String password, {required bool register}) async {
    final auth = FirebaseAuth.instance;
    final result = register
        ? await auth.createUserWithEmailAndPassword(email: email, password: password)
        : await auth.signInWithEmailAndPassword(email: email, password: password);
    return result.additionalUserInfo?.isNewUser ?? register;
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
