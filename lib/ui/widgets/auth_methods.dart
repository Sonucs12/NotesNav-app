import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../screens/email_auth_screen.dart';
import 'google_auth_button.dart';

/// Shared by onboarding and the regular auth screen. Busy state stays in
/// the controls, not the surrounding slogan or orbit animation.
class AuthMethods extends StatefulWidget {
  const AuthMethods({super.key, required this.onSignedIn, this.onBusyChanged,
    this.signUp, this.tinted = false});
  final ValueChanged<AuthResult> onSignedIn;
  final ValueChanged<bool>? onBusyChanged;
  final ValueListenable<bool>? signUp;
  final bool tinted;

  @override
  State<AuthMethods> createState() => _AuthMethodsState();
}

class _AuthMethodsState extends State<AuthMethods> {
  bool _googleBusy = false;
  bool _emailOpen = false;

  Future<void> _openEmail() async {
    if (_googleBusy || _emailOpen) return;
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    setState(() => _emailOpen = true);
    widget.onBusyChanged?.call(true);
    AuthResult? result;
    try {
      result = await navigator.push<AuthResult>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Theme(data: theme, child: EmailAuthScreen(
          initialSignUp: widget.signUp?.value ?? false,
        )),
      ));
    } finally {
      if (mounted) {
        setState(() => _emailOpen = false);
        widget.onBusyChanged?.call(false);
      }
    }
    if (mounted && result?.signedIn == true) widget.onSignedIn(result!);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10,
      children: [
        GoogleAuthButton(tinted: widget.tinted, onSignedIn: widget.onSignedIn,
          onBusyChanged: (busy) {
            if (!mounted) return;
            setState(() => _googleBusy = busy);
            widget.onBusyChanged?.call(busy);
          }),
        OutlinedButton.icon(
          onPressed: _googleBusy || _emailOpen ? null : _openEmail,
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48),
            shape: widget.tinted ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)) : null),
          icon: const Icon(Icons.email_outlined, size: 20),
          label: const Text('Continue with email'),
        ),
      ],
    );
  }
}
