import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_progress.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../services/account_onboarding.dart';
import 'google_logo.dart';
import 'messages.dart';

class AuthResult {
  const AuthResult({required this.signedIn, required this.isNewUser});

  final bool signedIn;
  final bool isNewUser;
}

/// The same real Google login action is used by onboarding and normal login.
class GoogleAuthButton extends StatefulWidget {
  const GoogleAuthButton({super.key, required this.onSignedIn, this.onBusyChanged, this.tinted = false});
  final ValueChanged<AuthResult> onSignedIn;
  final ValueChanged<bool>? onBusyChanged;
  final bool tinted;

  @override
  State<GoogleAuthButton> createState() => _GoogleAuthButtonState();
}

class _GoogleAuthButtonState extends State<GoogleAuthButton> {
  bool _busy = false;

  Future<void> _continueWithGoogle() async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    var stage = 'configuration';
    try {
      const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android &&
          webClientId.trim().isEmpty) {
        if (mounted) _showSignInError(
          'Google sign-in is unavailable in this version.',
          diagnostic: 'configuration/missing-web-client-id',
        );
        return;
      }
      stage = 'account-selection';
      final googleUser = await GoogleSignIn(
        serverClientId: webClientId.trim().isEmpty ? null : webClientId.trim(),
      ).signIn();
      if (googleUser == null) {
        if (mounted) showMessage(context, 'Google sign-in was canceled.');
        return;
      }
      stage = 'google-token';
      final googleAuth = await googleUser.authentication;
      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        if (mounted) _showSignInError('Could not sign in. Try again.',
            diagnostic: 'google-token/missing-token');
        return;
      }
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      stage = 'firebase-auth';
      final result = await FirebaseAuth.instance.signInWithCredential(credential);
      final isNewUser = result.additionalUserInfo?.isNewUser ?? false;
      final uid = result.user?.uid;
      if (isNewUser && uid != null) await AccountOnboarding.markPending(uid);
      if (mounted) {
        widget.onSignedIn(AuthResult(signedIn: true, isNewUser: isNewUser));
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) _showSignInError(
        e.code == 'network-request-failed'
            ? 'Check your internet connection and try again.'
            : 'Google sign-in could not be completed. Try again or contact support.',
        diagnostic: '$stage/firebase/${e.code}',
      );
    } on PlatformException catch (e) {
      if (mounted) {
        final details = e.message ?? '';
        final status = RegExp(r'ApiException:\s*(\d+)').firstMatch(details)?.group(1);
        if (e.code == 'sign_in_canceled') return;
        final config = details.contains('10:') || details.contains('DEVELOPER_ERROR') ||
            details.contains('12500') || e.code == 'developer_error';
        _showSignInError(
          config
              ? 'Google sign-in is not configured correctly for this app version.'
              : e.code == 'network_error'
                  ? 'Check your internet connection and try again.'
                  : 'Google sign-in could not be completed. Try again or contact support.',
          diagnostic: '$stage/google/${e.code}${status == null ? '' : '/$status'}',
        );
      }
    } catch (e) {
      if (mounted) _showSignInError('Could not sign in. Try again.',
          diagnostic: '$stage/${e.runtimeType}');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  void _showSignInError(String message, {required String diagnostic}) {
    // Show only short error codes, never raw provider messages, tokens or email.
    final safeCode = diagnostic.replaceAll(RegExp(r'[^a-zA-Z0-9_./-]'), '_');
    const build = int.fromEnvironment('BUILD');
    showMessage(context, '$message\nCode: $safeCode (build $build)', error: true);
  }


  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton(
                            onPressed: _busy ? null : _continueWithGoogle,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: widget.tinted ? const Color(0xFF72E7D6) : Colors.white,
                              foregroundColor: const Color(0xFF1F1F1F),
                              disabledBackgroundColor: colors.surfaceContainerHighest,
                              disabledForegroundColor: colors.onSurfaceVariant,
                              side: BorderSide(color: widget.tinted ? const Color(0xFF72E7D6) : const Color(0xFF747775)),
                              shape: widget.tinted ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)) : null,
                              minimumSize: Size(0, widget.tinted ? 52 : 48),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 10,
                              children: [
                                if (_busy)
                                  const SizedBox.square(
                                    dimension: 20,
                                    child: AppLoadingIndicator(strokeWidth: 2),
                                  )
                                else
                                  const GoogleLogo(size: 20),
                                Flexible(
                                  child: Text(
                                    _busy ? 'Connecting…' : 'Continue with Google',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          );
  }
}
