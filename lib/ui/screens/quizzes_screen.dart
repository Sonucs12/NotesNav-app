import 'package:flutter/material.dart';

import '../../features/quiz/quiz_utils.dart';
import '../../features/quiz/screens/quiz_result_screen.dart';
import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/quiz_attempt_service.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
import '../widgets/education_select_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/quiz_sheets.dart';
import '../widgets/quiz_list_row.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import 'quiz_play_screen.dart';

class QuizzesScreen extends StatefulWidget {
  const QuizzesScreen({
    super.key,
    required this.repo,
    required this.profile,
    required this.onSaveProfile,
  });

  final NotesRepository repo;
  final UserProfileData profile;
  final Future<void> Function(UserProfileData updated) onSaveProfile;

  @override
  State<QuizzesScreen> createState() => _QuizzesScreenState();
}

class _QuizzesScreenState extends State<QuizzesScreen> {
  final _attemptService = QuizAttemptService();

  List<QuizMetadata> _quizzes = const [];
  List<QuizAttemptRecord> _attempts = const [];
  bool _loading = true;

  String _tab = 'all'; // 'for_you' | 'all' | 'history'
  String _search = '';
  String _semester = 'all';
  String _branch = 'all';
  String _difficulty = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.repo.getQuizzes();
      final attempts = await _attemptService.getAttempts();
      if (mounted) {
        setState(() {
          _quizzes = list;
          _attempts = attempts;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load quizzes. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reloadAttempts() async {
    final attempts = await _attemptService.getAttempts();
    if (mounted) setState(() => _attempts = attempts);
  }

  bool _matchesProfile(QuizMetadata q) => matchesQuizProfile(q, widget.profile);

  Future<void> _openAttemptReview(QuizAttemptRecord attempt) async {
    try {
      final questions = await widget.repo.getQuizQuestions(attempt.quizId);
      if (!mounted) return;
      final quiz = _quizzes.where((q) => q.id == attempt.quizId).firstOrNull;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Attempt Review')),
            body: QuizResultScreen(
              attempt: attempt,
              questions: questions,
              quiz: quiz,
              onRetake: quiz == null
                  ? null
                  : () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => QuizPlayScreen(
                            quiz: quiz,
                            mode: attempt.mode,
                            repo: widget.repo,
                            attempts: _attemptService,
                            onCompleted: _reloadAttempts,
                          ),
                        ),
                      );
                    },
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        showError(context, e, fallback: 'Could not load quiz questions.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final semesters = _quizzes
        .map((q) => q.semester)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final branches = _quizzes
        .map((q) => q.branch)
        .where((b) => b.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final bestById = bestAttemptByQuizId(_attempts);
    final query = _search.trim().toLowerCase();
    final filtered = _quizzes.where((q) {
      if (_tab == 'for_you' && !_matchesProfile(q)) return false;
      if (_semester != 'all' && q.semester != _semester) return false;
      if (_branch != 'all' && q.branch != _branch) return false;
      if (_difficulty != 'all' && q.difficulty != _difficulty) return false;
      if (query.isNotEmpty &&
          !q.title.toLowerCase().contains(query) &&
          !q.subject.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    return PageBody(
      title: 'Quizzes & Practice',
      children: [
        AppSegmentedTabs<String>(
          selected: _tab,
          onChanged: (v) => setState(() => _tab = v),
          items: const [
            AppTabItem(value: 'for_you', label: 'For You'),
            AppTabItem(value: 'all', label: 'All'),
            AppTabItem(value: 'history', label: 'History'),
          ],
        ),
        if (_tab != 'history')
          _PersonalizeBanner(
            profile: widget.profile,
            onChangeTap: () => showEducationSelectSheet(
              context: context,
              initial: widget.profile,
              repo: widget.repo,
              onSave: (updated) async {
                await widget.onSaveProfile(updated);
                if (mounted) {
                  showMessage(context, 'Quiz preferences updated.');
                }
              },
            ),
          ),
        if (_tab == 'history')
          SectionCard(
            icon: Icons.history,
            title: 'Recent Attempts (${_attempts.length})',
            trailing: _attempts.isEmpty ? null : IconButton(
              tooltip: 'Clear history',
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Clear quiz history?'),
                    content: const Text('All saved quiz attempts will be removed.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
                    ],
                  ),
                );
                if (confirmed != true || !mounted) return;
                await _attemptService.clearAttempts();
                await _reloadAttempts();
              },
              icon: const Icon(Icons.delete_outline, size: 22),
              padding: EdgeInsets.zero,
            ),
            children: [
              if (_attempts.isEmpty)
                const EmptyState(Icons.history, 'No quiz attempts recorded yet.')
              else
                SectionCardRows(
                  rowGap: 6,
                  children: _attempts
                      .map(
                        (a) => ListTile(
                          leading: const Icon(Icons.check_circle_outline,
                              color: Color(0xFF10B981)),
                          minVerticalPadding: 8,
                          title: Text(a.quizTitle,
                              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.onSurface),
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${formatAttemptDate(a.completedAtIso)}\n${a.resolvedCorrectCount}/${a.total} correct · ${a.resolvedPercentage}%',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openAttemptReview(a),
                        ),
                      )
                      .toList(),
                ),
            ],
          )
        else
          SectionCard(
            icon: Icons.quiz_outlined,
            title: 'Quizzes (${filtered.length})',
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: AppSearchField(
                      hintText: 'Search quiz or subject...',
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => showQuizFilterSheet(
                      context: context,
                      semesters: semesters,
                      branches: branches,
                      selectedSemester: _semester,
                      selectedBranch: _branch,
                      selectedDifficulty: _difficulty,
                      onApply: (sem, br, diff) => setState(() {
                        _semester = sem;
                        _branch = br;
                        _difficulty = diff;
                      }),
                    ),
                    icon: const Icon(Icons.tune),
                    tooltip: 'Filter quizzes',
                  ),
                ],
              ),
              if (_loading)
                const SkeletonSectionList()
              else if (filtered.isEmpty)
                const EmptyState(Icons.quiz_outlined, 'No matching quizzes found.')
              else
                SectionCardRows(
                  rowGap: 6,
                  children: [
                    for (final q in filtered)
                      QuizListRow(
                        quiz: q,
                        bestAttempt: bestById[q.id],
                        onTap: () => showQuizDetailSheet(
                          context: context,
                          quiz: q,
                          bestAttempt: bestById[q.id],
                          onStartQuiz: (mode) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => QuizPlayScreen(
                                  quiz: q,
                                  mode: mode,
                                  repo: widget.repo,
                                  attempts: _attemptService,
                                  onCompleted: _reloadAttempts,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _PersonalizeBanner extends StatelessWidget {
  const _PersonalizeBanner({
    required this.profile,
    required this.onChangeTap,
  });

  final UserProfileData profile;
  final VoidCallback onChangeTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const indigo = Color(0xFF6366F1);

    final parts = [
      if (profile.branch.trim().isNotEmpty) profile.branch.trim(),
      if (profile.semester.trim().isNotEmpty) profile.semester.trim(),
      if (profile.university.trim().isNotEmpty) profile.university.trim(),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: indigo.withValues(alpha: isDark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: indigo.withValues(alpha: isDark ? 0.38 : 0.25),
        ),
      ),
      child: Row(
        spacing: 10,
        children: [
          const Icon(Icons.school_outlined, size: 18, color: indigo),
          Expanded(
            child: parts.isNotEmpty
                ? Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Quizzes personalized for ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        TextSpan(
                          text: parts.join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  )
                : Text(
                    'Set your branch, semester & university for personalized quizzes.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
          ),
          TextButton(
            onPressed: onChangeTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              parts.isNotEmpty ? 'Change' : 'Set',
              style: theme.textTheme.labelMedium?.copyWith(
                color: indigo,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
