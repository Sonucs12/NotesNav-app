import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

class AuthResult {
  const AuthResult({required this.signedIn, required this.isNewUser});

  final bool signedIn;
  final bool isNewUser;
}

/// Dedicated Login / Sign Up screen matching NotesNav Web (`/login` and `/signup`):
/// Google-only authentication that returns to the previous screen on success.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.initialSignUp = false});

  final bool initialSignUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool _isSignUp = widget.initialSignUp;
  bool _busy = false;

  Future<void> _continueWithGoogle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android &&
          webClientId.trim().isEmpty) {
        if (mounted) _showSignInError(
          'Google sign-in is not configured for this build. Please install a configured update.',
          'Missing GOOGLE_WEB_CLIENT_ID',
        );
        return;
      }
      final googleUser = await GoogleSignIn(
        serverClientId: webClientId.trim().isEmpty ? null : webClientId.trim(),
      ).signIn();
      if (googleUser == null) {
        if (mounted) showMessage(context, 'Google sign-in was canceled.');
        return;
      }
      final googleAuth = await googleUser.authentication;
      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        if (mounted) _showSignInError('Google did not return a sign-in token.', 'Missing credential');
        return;
      }
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final result = await FirebaseAuth.instance.signInWithCredential(credential);
      final isNewUser = result.additionalUserInfo?.isNewUser ?? false;
      if (mounted) {
        showMessage(
          context,
          _isSignUp ? 'Signed up with Google.' : 'Signed in with Google.',
        );
        Navigator.of(context).pop(
          AuthResult(signedIn: true, isNewUser: isNewUser),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) _showSignInError(
        e.code == 'network-request-failed'
            ? 'Check your internet connection and try again.'
            : 'Google sign-in could not be completed. Try again or contact support.',
        e.code,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        final details = e.message ?? '';
        if (e.code == 'sign_in_canceled') return;
        final config = details.contains('10:') || details.contains('DEVELOPER_ERROR') ||
            details.contains('12500') || e.code == 'developer_error';
        _showSignInError(
          config
              ? 'Google sign-in is not configured correctly for this app version.'
              : e.code == 'network_error'
                  ? 'Check your internet connection and try again.'
                  : 'Google sign-in could not be completed. Try again or contact support.',
          config ? 'Android OAuth configuration' : e.code,
        );
      }
    } catch (_) {
      if (mounted) _showSignInError('Could not sign in. Try again.', 'Unexpected error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSignInError(String message, String code) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Row(
          spacing: 10,
          children: [
            Icon(Icons.error_outline, color: Theme.of(context).colorScheme.primary),
            const Expanded(child: Text('Sign-in failed')),
          ],
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(message),
            Text(code, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isSignUp ? 'Create Account' : 'Login'),
      ),
      body: PageBody(
        title: _isSignUp ? 'Create your account' : 'Login to NotesNav',
        subtitle: _isSignUp
            ? 'Takes under a minute. No password to remember.'
            : 'Pick up where you left off, or start exploring your semester notes.',
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: const NotesNavLogo(size: 56),
            ),
          ),
          SectionCard(
            icon: Icons.login,
            title: _isSignUp ? 'Sign up with Google' : 'Sign in with Google',
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _continueWithGoogle,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.g_mobiledata, size: 26),
                label: Text(
                  _busy
                      ? (_isSignUp ? 'Signing up...' : 'Signing in...')
                      : 'Continue with Google',
                ),
              ),
              Text(
                _isSignUp
                    ? 'Your profile is ready the moment you sign in.'
                    : 'One tap, no password to remember.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SectionCard(
            icon: Icons.auto_awesome_outlined,
            title: 'Why sign in?',
            children: const [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.workspace_premium_outlined),
                title: Text('Sync Purchased & Granted PDFs'),
                subtitle: Text('Access your unlocked notes across Web & Mobile.'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.school_outlined),
                title: Text('Personalized Quizzes & Profile'),
                subtitle: Text('Filter quizzes for your branch and semester.'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.article_outlined),
                title: Text('Manage Your Notes & Posts'),
                subtitle: Text('View and manage notes you shared on NotesNav.'),
              ),
            ],
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() => _isSignUp = !_isSignUp),
            child: Text(
              _isSignUp
                  ? 'Already have an account? Login'
                  : "Don't have an account? Sign up",
            ),
          ),
        ],
      ),
    );
  }
}
