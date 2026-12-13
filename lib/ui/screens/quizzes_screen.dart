import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/quiz_attempt_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_body.dart';
import '../widgets/quiz_sheets.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import 'quiz_play_screen.dart';

class QuizzesScreen extends StatefulWidget {
  const QuizzesScreen({
    super.key,
    required this.repo,
    required this.profile,
  });

  final NotesRepository repo;
  final UserProfileData profile;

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

  Future<void> _load({bool refresh = false}) async {
    setState(() => _loading = true);
    try {
      final list = await widget.repo.getQuizzes(refresh: refresh);
      final attempts = await _attemptService.getAttempts();
      if (mounted) {
        setState(() {
          _quizzes = list;
          _attempts = attempts;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reloadAttempts() async {
    final attempts = await _attemptService.getAttempts();
    if (mounted) setState(() => _attempts = attempts);
  }

  bool _matchesProfile(QuizMetadata q) {
    final pSem = widget.profile.semester.trim().toLowerCase();
    final pBranch = widget.profile.branch.trim().toLowerCase();
    final semOk = pSem.isEmpty ||
        q.semester.toLowerCase().contains(pSem) ||
        pSem.contains(q.semester.toLowerCase());
    final brOk = pBranch.isEmpty ||
        q.branch.isEmpty ||
        q.branch.toLowerCase().contains('common') ||
        q.branch.toLowerCase().contains(pBranch) ||
        pBranch.contains(q.branch.toLowerCase());
    return semOk && brOk;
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
      subtitle: 'Curated BEU subject quizzes with timed test & practice modes.',
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'for_you', label: Text('For You')),
            ButtonSegment(value: 'all', label: Text('All')),
            ButtonSegment(value: 'history', label: Text('History')),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        if (_tab == 'history')
          SectionCard(
            icon: Icons.history,
            title: 'Recent Attempts (${_attempts.length})',
            children: [
              if (_attempts.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await _attemptService.clearAttempts();
                      await _reloadAttempts();
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Clear History'),
                  ),
                ),
              if (_attempts.isEmpty)
                const EmptyState(Icons.history, 'No quiz attempts recorded yet.')
              else
                Column(
                  children: _attempts
                      .map(
                        (a) => ListTile(
                          leading: const Icon(Icons.check_circle_outline),
                          title: Text(a.quizTitle),
                          subtitle: Text(
                            '${a.subject.isNotEmpty ? "${a.subject} • " : ""}${a.mode.toUpperCase()} • ${a.score}/${a.total}',
                          ),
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
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search quiz or subject...',
                      ),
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
              RefreshActionButton(
                loading: _loading,
                onPressed: () => _load(refresh: true),
              ),
              if (_loading)
                const SkeletonSectionList()
              else if (filtered.isEmpty)
                const EmptyState(Icons.quiz_outlined, 'No matching quizzes found.')
              else
                Column(
                  children: filtered
                      .map(
                        (q) => ListTile(
                          leading: const Icon(Icons.quiz_outlined),
                          title: Text(q.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            [
                              if (q.subject.isNotEmpty) q.subject,
                              '${q.totalQuestions} Qs',
                              '${q.durationMinutes} min',
                              q.difficulty,
                            ].join(' • '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => showQuizDetailSheet(
                            context: context,
                            quiz: q,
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
                      )
                      .toList(),
                ),
            ],
          ),
      ],
    );
  }
}
