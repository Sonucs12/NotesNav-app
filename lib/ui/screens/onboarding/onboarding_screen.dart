import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../widgets/education_fields.dart';
import '../../widgets/google_auth_button.dart';
import '../../widgets/messages.dart';
import 'onboarding_graphics.dart';

typedef _Intro = ({String title, String accent, String description,
  IconData? center, List<TourFeature> features});

const _blue = Color(0xFF6398F5);
const _teal = Color(0xFF26BFAF);
const _purple = Color(0xFF9A83EE);
const _gold = Color(0xFFD5A83E);
const _rose = Color(0xFFE37891);

const List<_Intro> _intro = [
  (title: 'Welcome to', accent: 'NotesNav',
    description: 'Your study space for notes, previous-year questions, quizzes and offline learning.',
    center: null, features: [
      TourFeature(Icons.menu_book_rounded, 'Notes', _blue),
      TourFeature(Icons.picture_as_pdf_rounded, 'PYQs', _rose),
      TourFeature(Icons.quiz_rounded, 'Quizzes', _purple),
      TourFeature(Icons.download_rounded, 'Offline', _teal),
      TourFeature(Icons.school_rounded, 'Study', _gold),
    ]),
  (title: 'Find the right', accent: 'Study material',
    description: 'Choose your university, branch and semester. Find subject-wise notes and PYQs, or search for a specific topic.',
    center: Icons.menu_book_rounded, features: [
      TourFeature(Icons.account_balance_rounded, 'University', _blue),
      TourFeature(Icons.calendar_month_rounded, 'Semester', _gold),
      TourFeature(Icons.search_rounded, 'Quick search', _teal),
      TourFeature(Icons.picture_as_pdf_rounded, 'PYQs', _rose),
      TourFeature(Icons.layers_rounded, 'Subjects', _purple),
    ]),
  (title: 'Practice today.', accent: 'Improve tomorrow.',
    description: 'Try timed Strict Mode or learn with instant feedback in Fun Mode. Review your answers, scores and recent attempts.',
    center: Icons.quiz_rounded, features: [
      TourFeature(Icons.timer_rounded, 'Strict mode', _gold),
      TourFeature(Icons.sentiment_very_satisfied_rounded, 'Fun mode', _teal),
      TourFeature(Icons.check_circle_rounded, 'Answers', _blue),
      TourFeature(Icons.bar_chart_rounded, 'Scores', _purple),
      TourFeature(Icons.history_rounded, 'History', _rose),
    ]),
  (title: 'Keep studying', accent: 'Even offline',
    description: 'Save available PDFs in your Offline Library. Open your downloaded notes without internet. Sign in to access your purchased notes.',
    center: Icons.folder_rounded, features: [
      TourFeature(Icons.download_rounded, 'Save PDF', _teal),
      TourFeature(Icons.wifi_off_rounded, 'Offline', _blue),
      TourFeature(Icons.library_books_rounded, 'Library', _purple),
      TourFeature(Icons.lock_outline_rounded, 'Purchases', _gold),
      TourFeature(Icons.picture_as_pdf_rounded, 'Read PDF', _rose),
    ]),
];

/// Header-free onboarding with animated page changes and real shared controls.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});
  final VoidCallback onFinished;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _login = 4;
  static const _course = 5;
  static const _total = 6;
  int _page = 0;
  bool _forward = true;
  bool _authBusy = false;
  bool _loading = false;
  bool _saving = false;
  bool _profileFailed = false;
  User? _user;
  NotesRepository? _repository;
  NotesRepository get _repo => _repository ??= NotesRepository();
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
    if (_page < _login) {
      if (_page == _login - 1) _user = FirebaseAuth.instance.currentUser;
      _go(_page + 1);
    } else if (_page == _login && _user != null) {
      _go(_course);
      _loadCourse();
    } else if (_page == _course) {
      _finishCourse();
    }
  }

  Future<void> _loadCourse() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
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
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        _user = FirebaseAuth.instance.currentUser;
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
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid != _profileUid) {
      _user = FirebaseAuth.instance.currentUser;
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
    final duration = reducedMotion ? Duration.zero : const Duration(milliseconds: 320);
    final locked = _authBusy || _saving;
    final canNext = !locked && (_page < _login ||
        (_page == _login && _user != null) ||
        (_page == _course && _courseComplete && !_loading));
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
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          for (final old in previous) IgnorePointer(child: old),
                          if (current != null) current,
                        ],
                      ),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: Offset(_forward ? .12 : -.12, 0),
                            end: Offset.zero,
                          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
                          child: child,
                        ),
                      ),
                      child: SingleChildScrollView(
                        key: ValueKey(_page),
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                        child: _content(context),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        if (_page == _login && _user == null)
                          TextButton(
                            onPressed: locked ? null : widget.onFinished,
                            child: const Text('Continue as guest'),
                          ),
                        if (_page == _course)
                          TextButton(
                            onPressed: locked ? null : widget.onFinished,
                            child: const Text('Finish later'),
                          ),
                        Row(
                          spacing: 8,
                          children: [
                            if (_page > 0)
                              IconButton(
                                tooltip: 'Previous',
                                onPressed: locked ? null : () => _go(_page - 1),
                                icon: const Icon(Icons.arrow_back_rounded),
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
                                  Text(_saving ? 'Saving…' : _page == _course ? 'Finish' : 'Next'),
                                  if (_saving)
                                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  else
                                    AnimatedSwitcher(
                                      duration: duration,
                                      child: Icon(_page == _course ? Icons.check_rounded : Icons.arrow_forward_rounded,
                                        key: ValueKey(_page == _course), size: 22),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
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

  Widget _heading(BuildContext context, String title, String accent, String description) {
    final theme = Theme.of(context);
    final style = theme.textTheme.headlineLarge?.copyWith(height: 1.08, fontWeight: FontWeight.w800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text.rich(TextSpan(style: style, children: [
          TextSpan(text: '$title\n', style: TextStyle(color: theme.colorScheme.onSurface)),
          TextSpan(text: accent, style: TextStyle(color: theme.colorScheme.primary)),
        ])),
        Text(description, style: theme.textTheme.bodyLarge?.copyWith(height: 1.4)),
      ],
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    if (_page < _login) {
      final slide = _intro[_page];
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
          _heading(context, 'Your account.', 'Your study space',
            'Use the same Google account as on the website to access unlocked notes and your profile.'),
          const OnboardingGraphics(compact: true, features: [
            TourFeature(Icons.person_rounded, 'Profile', _blue),
            TourFeature(Icons.verified_user_rounded, 'Account', _teal),
            TourFeature(Icons.workspace_premium_rounded, 'Purchases', _gold),
          ]),
          if (_user == null)
            GoogleAuthButton(
              onBusyChanged: (busy) {
                if (mounted) setState(() => _authBusy = busy);
              },
              onSignedIn: (_) {
                if (mounted) setState(() => _user = FirebaseAuth.instance.currentUser);
              },
            )
          else
            Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(spacing: 10, children: [
                Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary),
                Expanded(child: Text('Signed in as ${_user!.displayName ?? _user!.email ?? 'your account'}')),
              ]),
            )),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _heading(context, 'Make it', 'Your course',
          'Choose your course details to see relevant notes and quizzes. You can change them in Profile anytime.'),
        const OnboardingGraphics(compact: true, centerIcon: Icons.school_rounded, features: [
          TourFeature(Icons.account_balance_rounded, 'University', _blue),
          TourFeature(Icons.account_tree_rounded, 'Branch', _purple),
          TourFeature(Icons.calendar_month_rounded, 'Semester', _gold),
        ]),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_profileFailed)
          TextButton.icon(onPressed: _loadCourse, icon: const Icon(Icons.refresh),
            label: const Text('Could not load your profile. Retry'))
        else if (_draft != null)
          IgnorePointer(
            ignoring: _saving,
            child: EducationFields(
              key: ValueKey(_profileUid),
              initial: _draft!,
              repo: _repo,
              onChanged: (value) => setState(() => _draft = value),
            ),
          ),
      ],
    );
  }
}
