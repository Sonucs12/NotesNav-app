import 'package:flutter/material.dart';

import '../../features/quiz/quiz_utils.dart';
import '../../features/quiz/models/versioned_quiz.dart';
import '../../features/quiz/screens/quiz_result_screen.dart';
import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/quiz_attempt_service.dart';
import '../../services/quiz_attempt_store.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
import '../widgets/app_swipe_tab_pager.dart';
import '../widgets/education_select_sheet.dart';
import '../widgets/course_selection_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/quiz_attempt_row.dart';
import '../widgets/smooth_scroll.dart';
import '../widgets/quiz_sheets.dart';
import '../widgets/quiz_list_row.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui_spacing.dart';
import 'quiz_play_screen.dart';
import 'quiz_subject_screen.dart';

class QuizzesScreen extends StatefulWidget {
  const QuizzesScreen({
    super.key,
    required this.repo,
    required this.profile,
    required this.onSaveProfile,
    required this.isSignedIn,
    this.userId,
    this.attemptStore,
    required this.onOpenLogin,
  });

  final NotesRepository repo;
  final UserProfileData profile;
  final bool isSignedIn;
  final String? userId;
  final QuizAttemptStore? attemptStore;
  final VoidCallback onOpenLogin;
  final Future<void> Function(UserProfileData updated) onSaveProfile;

  @override
  State<QuizzesScreen> createState() => _QuizzesScreenState();
}

class _QuizzesScreenState extends State<QuizzesScreen> {
  late QuizAttemptService _attemptService = QuizAttemptService(userId: widget.userId, store: widget.attemptStore);

  List<QuizMetadata> _quizzes = const [];
  final _attempts = ValueNotifier<List<QuizAttemptRecord>>(const []);
  Map<String, QuizAttemptRecord> _bestById = {};
  int _attemptLoadGeneration = 0;
  bool _loading = true;

  static const _tabs = ['for_you', 'all', 'history'];
  final _tab = ValueNotifier('all');
  final _pages = PageController(initialPage: 1);
  final _tabStorage = PageStorageBucket();
  final _filters = ValueNotifier((query: '', semester: 'all', branch: 'all', difficulty: 'all'));

  @override
  void dispose() {
    _pages.dispose();
    _tab.dispose();
    _filters.dispose();
    _attempts.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _reloadAttempts(_attemptService);
  }

  @override
  void didUpdateWidget(covariant QuizzesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.attemptStore != widget.attemptStore) {
      _attemptService = QuizAttemptService(userId: widget.userId, store: widget.attemptStore);
      // Do not retain the old account's history or best-attempt index.
      _attempts.value = const [];
      _bestById = {};
      _reloadAttempts(_attemptService);
    }
  }

  bool _current(QuizAttemptService service) =>
      mounted && identical(_attemptService, service);

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.repo.getQuizzes();
      if (mounted) setState(() { _quizzes = list; _loading = false; });
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load quizzes. Try again.');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _reloadAttempts(QuizAttemptService service) async {
    final generation = ++_attemptLoadGeneration;
    bool current() => _current(service) && generation == _attemptLoadGeneration;
    try {
      final attempts = await service.getAttempts();
      if (!current()) return;
      _bestById = bestAttemptByQuizId(attempts);
      _attempts.value = attempts;
    } catch (e) {
      if (current()) showError(context, e, fallback: 'Could not load quiz history.');
    }
  }

  void _openQuiz(BuildContext sheetContext, QuizMetadata q) {
    final service = _attemptService;
    showQuizDetailSheet(
      context: sheetContext, quiz: q, bestAttempt: _bestById[q.id],
      onStartQuiz: (mode) {
        if (!_current(service)) return;
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => QuizPlayScreen(
            quiz: q, mode: mode, repo: widget.repo,
            attempts: service, onCompleted: () => _reloadAttempts(service),
          ),
        ));
      },
    );
  }

  void _openSubject(QuizSubjectGroup group) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => QuizSubjectScreen(
        subject: group.name, quizzes: group.quizzes, onOpenQuiz: _openQuiz,
      ),
    ));
  }

  bool _matchesProfile(QuizMetadata q) => matchesQuizProfile(q, widget.profile);

  Future<void> _openAttemptReview(QuizAttemptRecord attempt) async {
    final service = _attemptService;
    try {
      // Never reinterpret index-only historical answers against a changed catalog.
      // A versioned attempt carries the exact submitted question set.
      final questions = attempt.hasVersionedReview
          ? attempt.questionSnapshot : const <QuizQuestionItem>[];
      if (!_current(service)) return;
      final quiz = _quizzes.where((q) => q.id == attempt.quizId).firstOrNull;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Attempt Review')),
            body: QuizResultScreen(
              attempt: attempt,
              questions: questions,
              archivedWithoutSnapshot: !attempt.hasVersionedReview,
              quiz: quiz,
              onRetake: quiz == null
                  ? null
                  : () {
                      Navigator.pop(context);
                      if (!_current(service)) return;
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => QuizPlayScreen(
                            quiz: quiz,
                            mode: attempt.mode,
                            repo: widget.repo,
                            attempts: service,
                            onCompleted: () => _reloadAttempts(service),
                          ),
                        ),
                      );
                    },
            ),
          ),
        ),
      );
    } catch (e) {
      if (_current(service)) {
        showError(context, e, fallback: 'Could not load quiz questions.');
      }
    }
  }

  List<QuizMetadata>? _indexedQuizzes;
  late List<String> _semesters;
  late List<String> _branches;
  (String, String, String)? _profileKey;
  ({String query, String semester, String branch, String difficulty})? _indexedFilters;
  List<QuizMetadata> _all = const [];
  List<QuizMetadata> _forYou = const [];
  List<QuizSubjectGroup> _allGroups = const [];
  List<QuizSubjectGroup> _forYouGroups = const [];

  void _indexResults() {
    final filters = _filters.value;
    final profileKey = (widget.profile.university, widget.profile.branch, widget.profile.semester);
    final changed = !identical(_indexedQuizzes, _quizzes);
    if (changed) {
      _indexedQuizzes = _quizzes;
      _semesters = _quizzes.map((q) => q.semester).where((s) => s.isNotEmpty).toSet().toList()..sort();
      _branches = _quizzes.map((q) => q.branch).where((s) => s.isNotEmpty).toSet().toList()..sort();
    }
    if (changed || filters != _indexedFilters) {
      _indexedFilters = filters;
      final query = filters.query.trim().toLowerCase();
      _all = _quizzes.where((q) =>
        (filters.semester == 'all' || q.semester == filters.semester) &&
        (filters.branch == 'all' || q.branch == filters.branch) &&
        (filters.difficulty == 'all' || q.difficulty == filters.difficulty) &&
        (query.isEmpty || q.title.toLowerCase().contains(query) ||
          q.subject.toLowerCase().contains(query))).toList();
      _allGroups = groupQuizzesBySubject(_all);
      _profileKey = null;
    }
    if (profileKey != _profileKey) {
      _profileKey = profileKey;
      _forYou = _all.where(_matchesProfile).toList();
      _forYouGroups = groupQuizzesBySubject(_forYou);
    }
  }

  void _searchChanged(String value) {
    final f = _filters.value;
    _filters.value = (query: value, semester: f.semester, branch: f.branch, difficulty: f.difficulty);
  }

  void _selectTab(String value) => animateAppTabPage(context, _pages, _tabs.indexOf(value));

  // Keep normal content margins inside each page, never outside PageView.
  Widget _inset(Widget child, {EdgeInsets padding = UiSpacing.page}) =>
    Padding(padding: padding, child: Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: child),
    ));

  Widget _scrollPage(String tab, Widget child) => SmoothScroll(
    key: ValueKey(tab),
    builder: (context, controller) => SingleChildScrollView(
      key: PageStorageKey('quiz-tab-$tab'),
      controller: controller,
      primary: false,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640), child: child,
      )),
    ),
  );

  @override
  Widget build(BuildContext context) {
    _indexResults();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _inset(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: UiSpacing.pageGap, children: [
          Text('Quizzes & Practice', style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.start),
          ValueListenableBuilder<String>(
            valueListenable: _tab,
            builder: (context, selected, _) => AppSegmentedTabs<String>(
              selected: selected, onChanged: _selectTab,
              items: const [
                AppTabItem(value: 'for_you', label: 'For You'),
                AppTabItem(value: 'all', label: 'All'),
                AppTabItem(value: 'history', label: 'History'),
              ],
            ),
          ),
        ]),
      ),
      Expanded(child: PageStorage(
        bucket: _tabStorage,
        child: AppSwipeTabPager(
          pageKey: const ValueKey('quiz-tab-pager'),
          controller: _pages,
          itemCount: _tabs.length,
          onPageChanged: (index) => _tab.value = _tabs[index],
          itemBuilder: (context, index) {
            final tab = _tabs[index];
            return _scrollPage(tab, tab == 'history'
                ? _history(context) : _catalog(context, tab));
          },
        ),
      )),
    ]);
  }

  Widget _catalog(BuildContext context, String tab) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: UiSpacing.courseResultsGap, children: [
      CourseSelectionRow(
        profile: widget.profile,
        isSignedIn: widget.isSignedIn,
        onLoginTap: widget.onOpenLogin,
        onChangeTap: () {
          if (!widget.isSignedIn) {
            widget.onOpenLogin();
            return;
          }
          showEducationSelectSheet(
          context: context,
          initial: widget.profile,
          repo: widget.repo,
          onSave: (updated) async {
            await widget.onSaveProfile(updated);
            if (mounted) showMessage(this.context, 'Quiz preferences updated.');
          },
          );
        },
      ),
      ValueListenableBuilder(
        valueListenable: _filters,
        builder: (context, filters, _) {
          _indexResults();
          final filtered = tab == 'for_you' ? _forYou : _all;
          final groups = tab == 'for_you' ? _forYouGroups : _allGroups;
          // Grouped by subject; while searching show matching quizzes directly.
          final searching = filters.query.trim().isNotEmpty;
          return SectionCard(
            icon: Icons.quiz_outlined,
            title: searching ? 'Quizzes (${filtered.length})' : 'Subjects (${groups.length})',
            children: [
              Row(spacing: 8, children: [
                Expanded(child: AppSearchField(
                  hintText: 'Search quiz or subject...',
                  compact: true,
                  initialText: filters.query,
                  syncInitialText: true,
                  onChanged: _searchChanged,
                )),
                SizedBox.square(dimension: UiSpacing.compactSearchHeight,
                  child: IconButton.filledTonal(
                    style: IconButton.styleFrom(padding: EdgeInsets.zero,
                      minimumSize: const Size.square(UiSpacing.compactSearchHeight)),
                    onPressed: () {
                      final current = _filters.value;
                      showQuizFilterSheet(
                        context: context, semesters: _semesters, branches: _branches,
                        selectedSemester: current.semester,
                        selectedBranch: current.branch,
                        selectedDifficulty: current.difficulty,
                        onApply: (sem, br, diff) => _filters.value = (
                          query: _filters.value.query, semester: sem, branch: br, difficulty: diff),
                      );
                    },
                    icon: const Icon(Icons.tune), tooltip: 'Filter quizzes',
                  ),
                ),
              ]),
              if (_loading)
                const SkeletonSectionList()
              else if (filtered.isEmpty)
                const EmptyState(Icons.quiz_outlined, 'No matching quizzes found.')
              else
                SectionCardRows(rowGap: 6, children: [
                  if (searching)
                    for (final q in filtered)
                      QuizListRow(quiz: q, onTap: () => _openQuiz(context, q))
                  else
                    for (final g in groups)
                      QuizListRow.subject(
                        name: g.name, count: g.quizzes.length,
                        onTap: () => _openSubject(g),
                      ),
                ]),
            ],
          );
        },
      ),
    ]);

  Widget _history(BuildContext context) => ValueListenableBuilder<List<QuizAttemptRecord>>(
    valueListenable: _attempts,
    builder: (context, attempts, _) => SectionCard(
    icon: Icons.history,
    title: 'Recent Attempts (${attempts.length})',
    fullWidthRows: attempts.isNotEmpty,
    trailing: attempts.isEmpty ? null : IconButton(
      tooltip: 'Clear history',
      onPressed: () async {
        final service = _attemptService;
        final confirmed = await showConfirmDialog(
          context: context, title: 'Clear quiz history?',
          message: 'All saved quiz attempts for this account will be removed.', confirmLabel: 'Clear', destructive: true,
        );
        if (!confirmed || !_current(service)) return;
        try {
          await service.clearAttempts();
          await _reloadAttempts(service);
        } catch (e) {
          if (_current(service)) showError(context, e, fallback: 'Could not clear quiz history.');
        }
      },
      icon: const Icon(Icons.delete_outline, size: 22), padding: EdgeInsets.zero,
    ),
    children: [
      if (attempts.isEmpty)
        const EmptyState(Icons.history, 'No quiz attempts recorded yet.')
      else
        SectionCardRows(children: [
          for (final attempt in attempts)
            QuizAttemptRow(attempt: attempt, onTap: () => _openAttemptReview(attempt)),
        ]),
    ],
  ));
}
