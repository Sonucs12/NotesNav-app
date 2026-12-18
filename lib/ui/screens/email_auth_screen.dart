import 'package:flutter/material.dart';
import '../widgets/app_progress.dart';
import 'package:flutter/services.dart';

import '../../services/email_auth_service.dart';
import '../widgets/google_auth_button.dart';
import '../widgets/messages.dart';
import '../widgets/auth_text_style.dart';
import '../widgets/app_form_field.dart';
import 'email_verification_screen.dart';

/// Separate keyboard-safe route; the login artwork is never rebuilt by typing.
class EmailAuthScreen extends StatefulWidget {
  const EmailAuthScreen({super.key, this.initialSignUp = false,
    this.service = const EmailAuthService()});
  final bool initialSignUp;
  final EmailAuthService service;

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late bool _register = widget.initialSignUp;
  bool _busy = false;
  final _visible = ValueNotifier(false);
  final _confirmVisible = ValueNotifier(false);
  EmailVerificationSession? _pending;
  bool _newAccount = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _visible.dispose();
    _confirmVisible.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  void _switchMode() {
    if (_busy) return;
    setState(() {
      _register = !_register;
      _confirm.clear();
      _visible.value = false;
      _confirmVisible.value = false;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    var success = false;
    try {
      final isNew = await widget.service.authenticate(
        _email.text.trim(), _password.text, register: _register);
      if (!mounted) return;
      success = true;
      TextInput.finishAutofillContext();
      final pending = widget.service.pendingVerification;
      if (pending != null) {
        _password.clear();
        _confirm.clear();
        setState(() {
          _busy = false;
          _pending = pending;
          _newAccount = isNew;
        });
      } else {
        setState(() => _busy = false);
        Navigator.of(context).pop(AuthResult(signedIn: true, isNewUser: isNew));
      }
    } catch (error) {
      if (mounted) showMessage(context, emailAuthError(error), error: true,
        variant: MessageDuration.important);
    } finally {
      if (mounted && !success) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (_busy) return;
    final validation = _validateEmail(_email.text);
    if (validation != null) {
      showMessage(context, validation, error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.service.resetPassword(_email.text.trim());
      if (mounted) showMessage(context, 'If an account exists, a password reset link will be sent to your email.',
        variant: MessageDuration.important);
    } catch (error) {
      if (mounted) showMessage(context, emailAuthError(error), error: true,
        variant: MessageDuration.important);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    if (pending != null) {
      return EmailVerificationScreen(session: pending, service: widget.service,
        sendInitially: _newAccount,
        onVerified: () => Navigator.of(context).pop(AuthResult(signedIn: true, isNewUser: _newAccount)),
        onCancelled: () => setState(() { _pending = null; _register = false; }),
      );
    }
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(_register ? 'Create account' : 'Sign in with email'),
          leading: BackButton(onPressed: _busy ? () {} : () => Navigator.of(context).pop())),
        body: SafeArea(child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(20),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AutofillGroup(child: Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Icon(_register ? Icons.person_add_alt_1_outlined : Icons.login_rounded,
                        key: const ValueKey('email-auth-heading-icon'),
                        size: 30, color: Theme.of(context).colorScheme.primary),
                      Text(_register ? 'Create your account' : 'Welcome back',
                        style: authHeadingStyle(context)),
                      Text(_register ? 'Get started with NotesNav.' : 'Sign in to your NotesNav account.',
                        style: authDescriptionStyle(context)),
                    ],
                  ),
                  AppFormField(
                    controller: _email, enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                    validator: _validateEmail,
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _visible,
                    builder: (context, visible, _) => AppFormField(
                    controller: _password, enabled: !_busy,
                    obscureText: !visible, autocorrect: false, enableSuggestions: false,
                    textInputAction: _register ? TextInputAction.next : TextInputAction.done,
                    autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                    onFieldSubmitted: _register ? null : (_) => _submit(),
                    decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: visible ? 'Hide password' : 'Show password',
                        onPressed: _busy ? null : () => _visible.value = !visible,
                        icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Enter your password.';
                      if (_register && value.length < 6) return 'Use at least 6 characters.';
                      return null;
                    },
                  )),
                  if (_register)
                    ValueListenableBuilder<bool>(
                      valueListenable: _confirmVisible,
                      builder: (context, visible, _) => AppFormField(
                      controller: _confirm, enabled: !_busy,
                      obscureText: !visible, autocorrect: false, enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(labelText: 'Confirm password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: visible ? 'Hide confirmation' : 'Show confirmation',
                          onPressed: _busy ? null : () => _confirmVisible.value = !visible,
                          icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
                      validator: (value) => value != _password.text ? 'Passwords do not match.' : null,
                    ))
                  else
                    Align(alignment: Alignment.centerRight,
                      child: TextButton(onPressed: _busy ? null : _reset, child: const Text('Forgot password?'))),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                    child: _busy ? const SizedBox.square(dimension: 20,
                      child: AppLoadingIndicator(strokeWidth: 2))
                      : Text(_register ? 'Register' : 'Login'),
                  ),
                  Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(_register ? 'Already have an account?' : "Don't have an account?"),
                      TextButton(onPressed: _busy ? null : _switchMode,
                        child: Text(_register ? 'Sign in' : 'Register')),
                    ],
                  ),
                ],
              ),
            )),
          )),
        )),
      ),
    );
  }
}
