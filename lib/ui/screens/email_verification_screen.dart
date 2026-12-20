import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../widgets/app_progress.dart';
import '../widgets/startup_splash.dart';

import '../../services/email_auth_service.dart';
import '../../services/verification_links.dart';
import '../widgets/messages.dart';

/// Startup recovery only: do not replace the navigator while a new login
/// is in progress. A persisted unverified session must finish or sign out.
class PendingVerificationGate extends StatefulWidget {
  const PendingVerificationGate({super.key, required this.child});
  final Widget child;

  @override
  State<PendingVerificationGate> createState() => _PendingVerificationGateState();
}

class _PendingVerificationGateState extends State<PendingVerificationGate> {
  final _service = const EmailAuthService();
  bool _ready = false;
  EmailVerificationSession? _pending;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      await FirebaseAuth.instance.authStateChanges().first;
      if (!mounted) return;
      setState(() {
        _pending = _service.pendingVerification;
        _ready = true;
      });
    } catch (_) {
      // Keep the verified-account guard on all subsequent home loads.
      if (mounted) setState(() => _ready = true);
    }
  }

  void _finish() => setState(() => _pending = null);

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const StartupSplash();
    final pending = _pending;
    if (pending == null) return widget.child;
    return EmailVerificationScreen(session: pending, service: _service,
      onVerified: _finish, onCancelled: _finish);
  }
}

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key, required this.session,
    required this.onVerified, required this.onCancelled,
    this.service = const EmailAuthService(), this.sendInitially = false});
  final EmailVerificationSession session;
  final EmailAuthService service;
  final bool sendInitially;
  final VoidCallback onVerified;
  final VoidCallback onCancelled;

  @override
  State<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen>
    with WidgetsBindingObserver {
  final _seconds = ValueNotifier<int>(0);
  Timer? _timer;
  DateTime? _availableAt;
  bool _busy = true;
  bool _finished = false;
  bool _sent = false;
  bool _linkCheckPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VerificationLinks.instance.verified.addListener(_onVerifiedLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initialize());
    });
  }

  Future<void> _initialize() async {
    try {
      await _loadCooldown();
      if (!mounted) return;
      if (widget.sendInitially && _seconds.value == 0) {
        await _sendEmail();
      } else if (!widget.sendInitially) {
        await _checkEmail(manual: false);
      }
    } catch (error) {
      if (mounted) showMessage(context, emailAuthError(error), error: true,
        variant: MessageDuration.important);
    } finally {
      _releaseBusy();
    }
  }

  Future<void> _loadCooldown() async {
    _availableAt = await widget.service.resendAvailableAt(widget.session);
    if (mounted) _startCountdown();
  }

  void _tick() {
    final remaining = _availableAt?.difference(DateTime.now()).inMilliseconds ?? 0;
    final seconds = remaining > 0 ? (remaining / 1000).ceil() : 0;
    _seconds.value = seconds;
    if (seconds == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _startCountdown() {
    if (_finished) return;
    _timer?.cancel();
    _timer = null;
    _tick();
    if (_seconds.value > 0) {
      // Purely local countdown. No Firebase calls are made by this timer.
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_finished) return;
    if (state != AppLifecycleState.resumed) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _startCountdown();
    if (!_busy && !_finished) unawaited(_run(() => _checkEmail(manual: false)));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || _finished) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted && !_finished) showMessage(context, emailAuthError(error), error: true,
        variant: MessageDuration.important);
    } finally {
      _releaseBusy();
    }
  }

  void _onVerifiedLink() {
    if (!mounted || _finished) return;
    final email = VerificationLinks.instance.verified.value;
    if (email?.toLowerCase() != widget.session.email.toLowerCase()) return;
    _linkCheckPending = true;
    if (!_busy) _releaseBusy();
  }

  void _releaseBusy() {
    if (!mounted || _finished) return;
    setState(() => _busy = false);
    if (_linkCheckPending) {
      _linkCheckPending = false;
      unawaited(_run(() => _checkEmail(manual: false)));
    }
  }

  Future<void> _sendEmail() async {
    try {
      await widget.service.sendVerification(widget.session);
      if (mounted) setState(() => _sent = true);
    } finally {
      await _loadCooldown();
    }
  }

  Future<void> _checkEmail({required bool manual}) async {
    final verified = await widget.service.checkVerified(widget.session);
    if (!mounted || _finished) return;
    if (verified) {
      _complete(widget.onVerified);
    } else if (manual) {
      showMessage(context, 'Your email is not verified yet. Open the link in your inbox first.',
        variant: MessageDuration.important);
    }
  }

  Future<void> _cancel() => _run(() async {
    await widget.service.cancelVerification(widget.session);
    if (!mounted) return;
    _complete(widget.onCancelled);
  });

  void _complete(VoidCallback callback) {
    if (!mounted || _finished) return;
    _timer?.cancel();
    _timer = null;
    // Stop the indeterminate progress indicator before notifying the parent.
    // A route may remain mounted during its exit transition.
    setState(() {
      _finished = true;
      _busy = false;
    });
    callback();
  }

  @override
  void dispose() {
    VerificationLinks.instance.verified.removeListener(_onVerifiedLink);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy && !_finished) unawaited(_cancel());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Verify your email'), automaticallyImplyLeading: false),
        body: SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16,
              children: [
                const RepaintBoundary(child: _VerificationArt()),
                Text('Check your inbox', textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(_sent ? 'We sent a verification link to' : 'Open the verification link for',
                  textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                Text(widget.session.email, textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium),
                Text('Tap the email link to verify. If it opens in your browser, return here afterwards.',
                  textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                FilledButton(
                  onPressed: _busy || _finished ? null : () => _run(() => _checkEmail(manual: true)),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  child: _busy ? const SizedBox.square(dimension: 20,
                    child: AppLoadingIndicator(strokeWidth: 2))
                    : const Text("I've verified my email"),
                ),
                ValueListenableBuilder<int>(valueListenable: _seconds,
                  builder: (context, seconds, child) => Column(
                    children: [
                      TextButton(onPressed: _busy || _finished || seconds > 0 ? null : () => _run(_sendEmail),
                        child: const Text('Resend verification email')),
                      if (seconds > 0)
                        Text('Resend available in $seconds seconds',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  )),
                TextButton(onPressed: _busy || _finished ? null : _cancel,
                  child: const Text('Sign out')),
              ],
            ),
          )),
        )),
      ),
    );
  }
}

class _VerificationArt extends StatelessWidget {
  const _VerificationArt();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(height: 168, child: Stack(alignment: Alignment.center, children: [
      Container(width: 160, height: 160, decoration: BoxDecoration(
        shape: BoxShape.circle, color: colors.primary.withValues(alpha: .05))),
      Container(width: 128, height: 128, decoration: BoxDecoration(
        shape: BoxShape.circle, color: colors.primary.withValues(alpha: .09))),
      Container(width: 96, height: 96, decoration: BoxDecoration(
        shape: BoxShape.circle, color: colors.primaryContainer)),
      Icon(Icons.mark_email_unread_outlined, size: 64, color: colors.primary),
      Positioned(bottom: 35, child: Transform.translate(offset: const Offset(40, 0),
        child: CircleAvatar(radius: 19, backgroundColor: colors.primary,
          child: Icon(Icons.check_rounded, color: colors.onPrimary, size: 24)))),
    ]));
  }
}
