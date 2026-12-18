import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../../services/email_auth_service.dart';
import '../../../services/account_onboarding.dart';
import '../../widgets/education_fields.dart';
import '../../widgets/auth_methods.dart';
import '../../widgets/messages.dart';
import 'onboarding_graphics.dart';

import 'intro_features.dart';

/// Full-width onboarding with a single coordinated page transition.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onFinished,
    this.allowSkip = false,
    this.afterSignIn = false,
    this.currentUser,
    this.repository,
  });
  final VoidCallback onFinished;
  /// Returning users may explicitly skip, but Next always visits all six pages.
  final bool allowSkip;
  /// Reuse the feature tour after registration; authentication is already done
  /// and the shared mandatory course sheet is presented by HomeScreen.
  final bool afterSignIn;
  final User? Function()? currentUser;
  final NotesRepository? repository;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _login = 4;
  static const _course = 5;
  int get _total => widget.afterSignIn ? _login : 6;
  bool get _lastPage => _page == _total - 1;
  int _page = 0;
  bool _forward = true;
  bool _authBusy = false;
  final _footerRevision = ValueNotifier(0);

  @override
  void dispose() {
    _footerRevision.dispose();
    super.dispose();
  }
  bool _loading = false;
  bool _saving = false;
  bool _profileFailed = false;
  User? _user;
  NotesRepository? _repository;
  NotesRepository get _repo => _repository ??= widget.repository ?? NotesRepository();
  User? get _currentUser => widget.currentUser != null
      ? widget.currentUser!() : verifiedAccount(FirebaseAuth.instance.currentUser);
  String? _profileUid;
  UserProfileData? _initial;
  UserProfileData? _draft;

  void _go(int page) {
    setState(() {
      _forward = page > _page;
      _page = page;
    });
  }

  void _next() {
    if (widget.afterSignIn && _lastPage) {
      widget.onFinished();
      return;
    }
    if (_page < _login) {
      if (_page == _login - 1) _user = _currentUser;
      _go(_page + 1);
    } else if (_page == _login && _user != null) {
      _go(_course);
      _loadCourse();
    } else if (_page == _course) {
      _finishCourse();
    }
  }

  Future<void> _loadCourse() async {
    final uid = _currentUser?.uid;
    if (uid == null) {
      _user = null;
      _go(_login);
      return;
    }
    if (_profileUid == uid && _initial != null) return;
    setState(() {
      _loading = true; _profileFailed = false;
      _profileUid = uid; _initial = null; _draft = null;
    });
    try {
      final profile = await _repo.getUserProfile(uid);
      if (!mounted || _profileUid != uid) return;
      if (_currentUser?.uid != uid) {
        _user = _currentUser;
        _go(_login);
        return;
      }
      setState(() { _initial = profile; _draft = profile; });
    } catch (_) {
      if (mounted && _profileUid == uid) setState(() => _profileFailed = true);
    } finally {
      if (mounted && _profileUid == uid) setState(() => _loading = false);
    }
  }

  bool get _courseComplete => _draft != null &&
      _draft!.university.trim().isNotEmpty &&
      _draft!.branch.trim().isNotEmpty &&
      _draft!.semester.trim().isNotEmpty;

  Future<void> _finishCourse() async {
    if (!_courseComplete || _initial == null || _saving) return;
    final uid = _currentUser?.uid;
    if (uid == null || uid != _profileUid) {
      _user = _currentUser;
      _go(_login);
      return;
    }
    final draft = _draft!;
    final original = _initial!;
    final changed = draft.university != original.university ||
        draft.branch != original.branch || draft.semester != original.semester;
    setState(() => _saving = true);
    try {
      if (changed) await _repo.updateUserEducation(uid, draft);
      await AccountOnboarding.complete(uid);
      if (mounted) widget.onFinished();
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not save your course. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reducedMotion ? Duration.zero : const Duration(milliseconds: 300);

    return Scaffold(
      // No app bar, navigation bar, or bitmap UI.
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: RadialGradient(
          center: const Alignment(.7, -.9), radius: 1.5,
          colors: [
            Color.alphaBlend(colors.primary.withValues(alpha: .14), colors.surface),
            colors.surface,
          ],
        )),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: duration,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (current, previous) => Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.hardEdge,
                        children: [
                          for (final old in previous) IgnorePointer(
                            child: ExcludeSemantics(child: old),
                          ),
                          if (current != null) current,
                        ],
                      ),
                      transitionBuilder: (child, animation) => AnimatedBuilder(
                        animation: animation,
                        child: RepaintBoundary(child: child),
                        builder: (context, content) {
                          final exiting = animation.status == AnimationStatus.reverse;
                          final direction = (_forward ? 1.0 : -1.0) * (exiting ? -1 : 1);
                          return FractionalTranslation(
                            translation: Offset(direction * .16 * (1 - animation.value), 0),
                            child: Opacity(opacity: animation.value, child: content),
                          );
                        },
                      ),
                      child: SingleChildScrollView(
                        key: ValueKey(_page),
                        // Text and form controls own their margins; graphics
                        // enter from the actual page edge, not a padded box.
                        padding: const EdgeInsets.only(top: 28, bottom: 16),
                        child: _content(context),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<int>(
                    valueListenable: _footerRevision,
                    builder: (context, _, child) {
                      final locked = _authBusy || _saving;
                      final canNext = !locked && (_page < _login ||
                        (_page == _login && _user != null) ||
                        (_page == _course && _courseComplete && !_loading));
                      return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        // Reserve the action row so the content viewport does
                        // not jump when the login or course page appears.
                        SizedBox(height: 48, child:
                          widget.allowSkip && _page < _login
                            ? TextButton(onPressed: widget.onFinished, child: const Text('Skip'))
                            : _page == _login && _user == null
                              ? TextButton(onPressed: locked ? null : widget.onFinished,
                                  child: const Text('Continue as guest'))
                              : _page == _course
                                ? TextButton(onPressed: locked ? null : widget.onFinished,
                                    child: const Text('Finish later'))
                                : null,
                        ),
                        Row(
                          spacing: 8,
                          children: [
                            SizedBox(width: 48, child: _page > 0
                              ? IconButton(
                                tooltip: 'Previous',
                                onPressed: locked ? null : () => _go(_page - 1),
                                icon: const Icon(Icons.arrow_back_rounded),
                              )
                              : null,
                            ),
                            Expanded(
                              child: Semantics(
                                label: 'Step ${_page + 1} of $_total',
                                child: Wrap(
                                  spacing: 5,
                                  runSpacing: 4,
                                  children: [
                                    for (var i = 0; i < _total; i++)
                                      AnimatedContainer(
                                        duration: duration,
                                        width: i == _page ? 20 : 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(8),
                                          color: i == _page ? colors.primary : colors.outlineVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: canNext ? _next : null,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(112, 52),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 9,
                                children: [
                                  Text(_saving ? 'Saving…' : _lastPage ? 'Finish' : 'Next'),
                                  if (_saving)
                                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  else
                                    AnimatedSwitcher(
                                      duration: duration,
                                      child: Icon(_lastPage ? Icons.check_rounded : Icons.arrow_forward_rounded,
                                        key: ValueKey(_lastPage), size: 22),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String title, String accent, String description) {
    final theme = Theme.of(context);
    final style = theme.textTheme.headlineLarge?.copyWith(height: 1.08, fontWeight: FontWeight.w800);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text.rich(TextSpan(style: style, children: [
            TextSpan(text: '$title\n', style: TextStyle(color: theme.colorScheme.onSurface)),
            TextSpan(text: accent, style: TextStyle(color: theme.colorScheme.primary)),
          ])),
          Text(description, style: theme.textTheme.bodyLarge?.copyWith(height: 1.4)),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    if (_page < _login) {
      final slide = introFeatures[_page];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          _heading(context, slide.title, slide.accent, slide.description),
          OnboardingGraphics(features: slide.features, centerIcon: slide.center),
        ],
      );
    }
    if (_page == _login) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          _heading(context, introFeatures[_login].title, introFeatures[_login].accent,
            introFeatures[_login].description),
          OnboardingGraphics(compact: true, features: introFeatures[_login].features),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _user == null
            ? AuthMethods(
              onBusyChanged: (busy) {
                if (mounted && _authBusy != busy) {
                  _authBusy = busy;
                  _footerRevision.value++;
                }
              },
              onSignedIn: (_) {
                if (!mounted) return;
                setState(() => _user = _currentUser);
                final uid = _user?.uid;
                // They have already seen the feature pages in this tour.
                if (uid != null) AccountOnboarding.complete(uid);
              },
            )
            : Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(spacing: 10, children: [
                Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary),
                Expanded(child: Text('Signed in as ${_user!.displayName ?? _user!.email ?? 'your account'}')),
              ]),
            )),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _heading(context, introFeatures[_course].title, introFeatures[_course].accent,
          introFeatures[_course].description),
        OnboardingGraphics(compact: true, centerIcon: introFeatures[_course].center,
          features: introFeatures[_course].features),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_profileFailed)
          TextButton.icon(onPressed: _loadCourse, icon: const Icon(Icons.refresh),
            label: const Text('Could not load your profile. Retry'))
        else if (_draft != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: IgnorePointer(
            ignoring: _saving,
            child: EducationFields(
              key: ValueKey(_profileUid),
              initial: _draft!,
              repo: _repo,
              onChanged: (value) {
                if (!mounted) return;
                _draft = value;
                _footerRevision.value++;
              },
            ),
            ),
          ),
      ],
    );
  }
}
