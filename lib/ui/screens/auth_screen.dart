import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
import '../widgets/google_logo.dart';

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
          'Google sign-in is unavailable in this version. Please update the app once sign-in is configured.',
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
            Expanded(child: Text('Sign-in failed', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface))),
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
    final text = theme.textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isSignUp ? 'Sign up' : 'Login'),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 20,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      const NotesNavLogo(size: 48),
                      Text('NotesNav', style: text.titleLarge),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        _isSignUp ? 'Create your account' : 'Welcome back',
                        style: text.headlineMedium,
                      ),
                      Text(
                        _isSignUp
                            ? 'Create a NotesNav account with Google.'
                            : 'Sign in to access your notes and quizzes.',
                        style: text.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant, height: 1.4,
                        ),
                      ),
                    ],
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          OutlinedButton(
                            onPressed: _busy ? null : _continueWithGoogle,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF1F1F1F),
                              disabledBackgroundColor: colors.surfaceContainerHighest,
                              disabledForegroundColor: colors.onSurfaceVariant,
                              side: const BorderSide(color: Color(0xFF747775)),
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 10,
                              children: [
                                if (_busy)
                                  const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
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
                          ),
                          Text(
                            'Use the same Google account as on the NotesNav website.',
                            style: text.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant, height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            Text(
                              _isSignUp
                                  ? 'Already have an account?'
                                  : "Don't have an account?",
                              style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() => _isSignUp = !_isSignUp),
                              child: Text(_isSignUp ? 'Login' : 'Sign up'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 14,
                        children: [
                          Text('With your NotesNav account', style: text.titleMedium),
                          const _AuthBenefit(
                            icon: Icons.workspace_premium_outlined,
                            title: 'Access unlocked notes',
                            description: 'Sync purchased and granted PDFs across web and app.',
                          ),
                          const _AuthBenefit(
                            icon: Icons.school_outlined,
                            title: 'Personalized quizzes',
                            description: 'Find quizzes for your branch and semester.',
                          ),
                          const _AuthBenefit(
                            icon: Icons.article_outlined,
                            title: 'Manage your notes',
                            description: 'View and manage your shared notes and posts.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthBenefit extends StatelessWidget {
  const _AuthBenefit({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(title, style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w400, height: 1.3,
              )),
              Text(description, style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant, height: 1.4,
              )),
            ],
          ),
        ),
      ],
    );
  }
}
