import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';

/// Same educational prompt as NotesNav Web. No in-app AI API or credentials.
class QuizAskAi {
  static String prompt(QuizQuestionItem question, {String subject = '', String quizTitle = ''}) {
    final letter = String.fromCharCode(65 + question.correctIndex);
    return [
      'I am practicing multiple-choice questions for my exam on NotesNav platform.',
      if (subject.isNotEmpty) 'Subject: $subject',
      if (quizTitle.isNotEmpty) 'Quiz: $quizTitle',
      '\nQuestion:\n${question.question}',
      '\nOptions:',
      for (var i = 0; i < question.options.length; i++)
        '${String.fromCharCode(65 + i)}) ${question.options[i]}',
      '\nCorrect Answer: Option $letter) ${question.options[question.correctIndex]}',
      if (question.explanation.isNotEmpty)
        '\nProvided Explanation:\n${question.explanation}',
      '\nPlease provide a comprehensive, step-by-step explanation:',
      '1. Detailed breakdown of why Option $letter is correct.',
      '2. Why each of the other options (A, B, C, D) is incorrect or where students commonly get confused.',
      '3. Key concepts, formulas, or rules to remember for similar exam questions.',
    ].join('\n');
  }

  static Uri chatUri(String prompt) => Uri.https('chatgpt.com', '/', {'q': prompt});

  /// Copy the prompt as a fallback if the external app does not accept a query.
  static Future<bool> open(String prompt) async {
    try { await Clipboard.setData(ClipboardData(text: prompt)); } catch (_) {}
    try {
      return await launchUrl(chatUri(prompt), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
