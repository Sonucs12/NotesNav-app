import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/messages.dart';
import '../quiz_ask_ai.dart';

class QuizAskAiButton extends StatelessWidget {
  const QuizAskAiButton({super.key, required this.question, this.subject = '', this.quizTitle = ''});
  final QuizQuestionItem question;
  final String subject;
  final String quizTitle;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA);
    return Tooltip(
      message: 'Ask AI',
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        icon: const Icon(Icons.auto_awesome, size: 18),
        label: const Text('Ask AI'),
      onPressed: () async {
        final opened = await QuizAskAi.open(QuizAskAi.prompt(question,
          subject: subject, quizTitle: quizTitle));
        if (context.mounted && !opened) {
          showMessage(context, 'Could not open ChatGPT. Copy the question prompt from your clipboard.');
        }
      },
      ),
    );
  }
}
