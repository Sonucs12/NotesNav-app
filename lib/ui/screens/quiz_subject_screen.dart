import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/quiz_list_row.dart';
import '../widgets/section_card.dart';
import '../widgets/smooth_scroll.dart';

/// All quizzes of one subject. Receives the list already loaded by the quiz
/// page, so opening it never fetches again.
class QuizSubjectScreen extends StatelessWidget {
  const QuizSubjectScreen({
    super.key,
    required this.subject,
    required this.quizzes,
    required this.onOpenQuiz,
  });

  final String subject;
  final List<QuizMetadata> quizzes;
  final void Function(BuildContext context, QuizMetadata quiz) onOpenQuiz;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(subject)),
    body: SmoothScroll(
      builder: (context, controller) => SingleChildScrollView(
        controller: controller,
        primary: false,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SectionCard(
            icon: Icons.quiz_outlined,
            title: 'Quizzes (${quizzes.length})',
            children: [
              SectionCardRows(rowGap: 6, children: [
                for (final q in quizzes)
                  QuizListRow(quiz: q, onTap: () => onOpenQuiz(context, q)),
              ]),
            ],
          ),
        )),
      ),
    ),
  );
}
