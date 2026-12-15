import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/share_app_sheet.dart';
import 'onboarding/onboarding_graphics.dart';

/// Native About page, based on the NotesNav website's About and dashboard
/// About pages, with the existing app's vector illustration and features.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static final website = Uri.parse('https://notesnav.vercel.app');

  Future<void> _visitWebsite(BuildContext context) async {
    try {
      if (await launchUrl(website, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Fall back to a readable message when no browser is available.
    }
    if (context.mounted) {
      showMessage(context, 'Open notesnav.vercel.app in your browser.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About NotesNav')),
      body: SafeArea(
        top: false,
        child: PageBody(
          title: 'About NotesNav',
          showTitle: false,
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.surfaceContainerHigh,
                      Color.alphaBlend(colors.primary.withValues(alpha: .12),
                        colors.surfaceContainerHigh),
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      const OnboardingGraphics(
                        compact: true,
                        features: [
                          TourFeature(Icons.menu_book_rounded, 'Notes', Color(0xFF6398F5)),
                          TourFeature(Icons.picture_as_pdf_rounded, 'PYQs', Color(0xFFE37891)),
                          TourFeature(Icons.quiz_rounded, 'Quizzes', Color(0xFF9A83EE)),
                          TourFeature(Icons.download_rounded, 'Offline', Color(0xFF26BFAF)),
                          TourFeature(Icons.school_rounded, 'Study', Color(0xFFD5A83E)),
                        ],
                      ),
                      Text('Built for engineering students',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary, fontWeight: FontWeight.w600)),
                      Text('Spend less time looking for notes.',
                        style: theme.textTheme.headlineSmall?.copyWith(height: 1.2)),
                      const _AboutText(
                        'NotesNav brings **semester notes**, **previous-year question papers (PYQs)** and **quizzes** together in one organized study space.',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SectionCard(
              icon: Icons.auto_stories_outlined,
              title: 'How NotesNav started',
              children: [
                _AboutText(
                  'NotesNav began as a personal project to share my own **handwritten engineering notes** with other students. I wanted to make the B.Tech and Diploma study materials I used for exams and daily preparation easier to find.',
                ),
                _AboutText(
                  'Searching through different websites, Telegram groups and old messages takes time. I created NotesNav to keep useful study resources in one place. This app brings the NotesNav website experience to your phone.',
                ),
                _AboutText(
                  'The goal is to build a **student community** where students can share their own notes, PDFs and handwritten materials through the website, so others can learn from them.',
                ),
              ],
            ),
            const SectionCard(
              icon: Icons.school_outlined,
              title: 'Organized for your course',
              children: [
                _AboutText(
                  'Study materials for **Bihar Engineering University (BEU)** and **State Board of Technical Education (SBTE), Bihar** are organized by university or board, branch, semester and subject.',
                ),
                _AboutText(
                  'Choose your course in My Notes to find relevant PDFs and PYQs. Always check the material against your current syllabus.',
                ),
              ],
            ),
            const SectionCard(
              icon: Icons.apps_outlined,
              title: 'What you can do',
              children: [
                _Feature(icon: Icons.menu_book_outlined, title: 'Notes & PYQs',
                  description: 'Read free notes and previous-year papers, or purchase detailed study notes.'),
                _Feature(icon: Icons.search, title: 'Quick Search',
                  description: 'Find notes by subject or title without searching through every semester.'),
                _Feature(icon: Icons.library_books_outlined, title: 'Offline Library',
                  description: 'Save available PDFs in the app and read them without internet.'),
                _Feature(icon: Icons.quiz_outlined, title: 'Quizzes & Practice',
                  description: 'Practice in Strict or Fun mode, review answers and revisit your attempts.'),
                _Feature(icon: Icons.person_outline, title: 'Your course & account',
                  description: 'Use your NotesNav Google account and select your course to personalize study material.'),
              ],
            ),
            SectionCard(
              icon: Icons.people_outline,
              title: 'Learn and share',
              children: [
                const _AboutText(
                  'Share useful notes with classmates, contribute your own material on the website, and leave **student feedback** if the notes helped you prepare for an exam.',
                ),
                OutlinedButton.icon(
                  onPressed: () => showShareAppSheet(context),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share NotesNav'),
                ),
              ],
            ),
            Text('Created by Sonu Kumar · BPMCE',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic, color: colors.onSurfaceVariant)),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Explore Now'),
            ),
            OutlinedButton.icon(
              onPressed: () => _visitWebsite(context),
              icon: const Icon(Icons.language),
              label: const Text('Visit Website'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keep inline emphasis consistent and compatible with system text scaling.
class _AboutText extends StatelessWidget {
  const _AboutText(this.content);
  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = content.split('**');
    return Text.rich(
      TextSpan(children: [
        for (var i = 0; i < parts.length; i++)
          TextSpan(
            text: parts[i],
            style: i.isOdd ? TextStyle(
              fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface,
            ) : null,
          ),
      ]),
      style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.description});
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: theme.colorScheme.primary, size: 22),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(title, style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
              Text(description, style: theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}
