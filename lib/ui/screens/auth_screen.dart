import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
import '../widgets/google_auth_button.dart';
import '../widgets/auth_methods.dart';
import 'onboarding/onboarding_graphics.dart';

export '../widgets/google_auth_button.dart' show AuthResult;

const _ink = Color(0xFF0C1E20);
const _mint = Color(0xFF72E7D6);
const _muted = Color(0xFFB7CCCD);
const _white = Color(0xFFF2F9F9);

/// Login and signup share authentication options and the same graphic.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.initialSignUp = false});
  final bool initialSignUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final _signUp = ValueNotifier(widget.initialSignUp);
  final _busy = ValueNotifier(false);

  @override
  void dispose() {
    _signUp.dispose();
    _busy.dispose();
    super.dispose();
  }

  void _signedIn(AuthResult result) {
    showMessage(context, result.isNewUser ? 'Account created.' : 'Signed in successfully.');
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    // This is a branded auth surface, independent of the main app theme.
    final theme = appTheme(Brightness.dark);
    final colors = theme.colorScheme.copyWith(
      primary: _mint, onPrimary: _ink, onSurface: _white,
      onSurfaceVariant: _muted, surface: _ink,
      primaryContainer: const Color(0xFF214644),
      surfaceContainerHigh: const Color(0xFF173538),
      surfaceContainerHighest: const Color(0xFF214044),
    );
    return Theme(
      data: theme.copyWith(colorScheme: colors),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent, systemNavigationBarColor: _ink),
        child: Scaffold(
          backgroundColor: _ink,
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: RadialGradient(
              center: Alignment(.65, -.12), radius: 1.25,
              colors: [Color(0xFF123B3B), _ink], stops: [0, .85],
            )),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 24,
                    children: [
                      Row(spacing: 8, children: [
                        const BackButton(color: _white),
                        const NotesNavLogo(size: 38),
                        Text('NotesNav', style: theme.textTheme.titleLarge?.copyWith(color: _white)),
                      ]),
                      LayoutBuilder(builder: (context, constraints) {
                        final auth = _AuthPanel(onSignedIn: _signedIn,
                          onBusyChanged: (busy) => _busy.value = busy, signUp: _signUp);
                        final benefits = ValueListenableBuilder<bool>(
                          valueListenable: _signUp,
                          builder: (context, signUp, child) => _AuthBenefits(signUp: signUp),
                        );
                        if (constraints.maxWidth >= 760) {
                          return Row(crossAxisAlignment: CrossAxisAlignment.center,
                            spacing: 40, children: [
                              Expanded(child: benefits),
                              Expanded(child: auth),
                            ]);
                        }
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 28, children: [auth, benefits]);
                      }),
                      ListenableBuilder(
                        listenable: Listenable.merge([_signUp, _busy]),
                        builder: (context, _) => Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            Text(_signUp.value ? 'Already have an account?' : "Don't have an account?",
                              style: const TextStyle(color: _muted)),
                            TextButton(
                              onPressed: _busy.value ? null : () => _signUp.value = !_signUp.value,
                              child: Text(_signUp.value ? 'Login' : 'Sign up',
                                style: const TextStyle(color: _mint)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthPanel extends StatelessWidget {
  const _AuthPanel({required this.onSignedIn, required this.onBusyChanged, required this.signUp});
  final ValueChanged<AuthResult> onSignedIn;
  final ValueChanged<bool> onBusyChanged;
  final ValueListenable<bool> signUp;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final heading = text.headlineLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.13, color: _white);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14, children: [
        Text.rich(TextSpan(style: heading, children: [
          const TextSpan(text: 'Sign in to\n'),
          TextSpan(text: 'Continue', style: heading?.copyWith(color: _mint)),
        ]), key: const ValueKey('auth-heading')),
        Text('Sign in with Google or email to access unlocked notes and your profile.',
          style: text.bodyLarge?.copyWith(color: _muted, height: 1.5)),
        const OnboardingGraphics(compact: true, features: [
          TourFeature(Icons.person_outline_rounded, 'Profile', Color(0xFF7DA9FF)),
          TourFeature(Icons.lock_outline_rounded, 'Purchases', Color(0xFFFFCF70)),
          TourFeature(Icons.folder_open_rounded, 'Your notes', _mint),
        ]),
        AuthMethods(tinted: true, signUp: signUp, onBusyChanged: onBusyChanged, onSignedIn: onSignedIn),
        ValueListenableBuilder<bool>(valueListenable: signUp,
          builder: (context, value, child) => Text(
            value ? 'Your profile is ready the moment you sign in.' : 'Choose how you want to sign in.',
            textAlign: TextAlign.center, style: text.bodySmall?.copyWith(color: _muted))),
      ]);
  }
}

class _AuthBenefits extends StatelessWidget {
  const _AuthBenefits({required this.signUp});
  final bool signUp;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final heading = text.headlineSmall?.copyWith(color: _white, height: 1.25);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
      Text.rich(TextSpan(style: heading, children: [
        TextSpan(text: signUp ? 'Your notes deserve more than ' : 'Your semester notes, already uploaded '),
        TextSpan(text: signUp ? 'a forgotten folder.' : 'by someone like you.',
          style: heading?.copyWith(color: _mint)),
      ]), key: const ValueKey('auth-slogan')),
      if (signUp)
        Text('Share your PDFs where they will actually help someone else — it takes less than a minute.',
          style: text.bodyMedium?.copyWith(color: _muted, height: 1.5)),
      if (signUp) ...const [
        _AuthBenefit(Icons.menu_book_outlined, 'Access notes for your semester', 'Find study materials tailored to your university and syllabus.'),
        _AuthBenefit(Icons.groups_outlined, 'Get notes from seniors', 'Access handwritten notes and PYQs uploaded by other students.'),
        _AuthBenefit(Icons.cloud_upload_outlined, 'Upload your own notes', 'Share your study materials and help your juniors.'),
        _AuthBenefit(Icons.volunteer_activism_outlined, 'Get supported by students', 'Earn recognition, likes and direct support.'),
      ] else ...const [
        _AuthBenefit(Icons.menu_book_outlined, "Find your semester's notes", 'Search by university, branch, semester and subject — handwritten notes and PYQs, ready to open.'),
        _AuthBenefit(Icons.cloud_upload_outlined, 'Upload what you have', 'Share your own notes with students on the same syllabus.'),
        _AuthBenefit(Icons.volunteer_activism_outlined, 'Get thanked for it', 'Readers can support a creator directly when the notes get them through an exam.'),
      ],
    ]);
  }
}

class _AuthBenefit extends StatelessWidget {
  const _AuthBenefit(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      Container(width: 36, height: 36,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF204044)),
        child: Icon(icon, color: _mint, size: 20)),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Text(title, style: text.titleSmall?.copyWith(color: _white)),
        Text(description, style: text.bodyMedium?.copyWith(color: _muted, height: 1.4)),
      ])),
    ]);
  }
}
