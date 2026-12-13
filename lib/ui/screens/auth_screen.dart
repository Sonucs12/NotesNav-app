import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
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
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        if (mounted) showMessage(context, 'Google sign-in was canceled.');
        return;
      }
      final googleAuth = await googleUser.authentication;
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
      if (mounted) {
        showMessage(context, e.message ?? 'Google sign-in failed.');
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, 'Google sign-in failed. Check SHA-1 & network.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
