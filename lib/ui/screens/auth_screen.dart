import 'package:flutter/material.dart';

import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
import '../widgets/google_auth_button.dart';

export '../widgets/google_auth_button.dart' show AuthResult;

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
                  Text(
                    _isSignUp ? 'Create your account' : 'Welcome back',
                    style: text.headlineMedium,
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          GoogleAuthButton(
                            onBusyChanged: (busy) {
                              if (mounted) setState(() => _busy = busy);
                            },
                            onSignedIn: (result) {
                              showMessage(context, _isSignUp
                                  ? 'Signed up with Google.' : 'Signed in with Google.');
                              Navigator.of(context).pop(result);
                            },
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
