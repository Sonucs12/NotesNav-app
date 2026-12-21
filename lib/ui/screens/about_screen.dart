import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/messages.dart';
import '../widgets/reading_paragraph.dart';
import 'guide_screen.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/share_app_sheet.dart';
import 'onboarding/onboarding_graphics.dart';
import 'onboarding/intro_features.dart';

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
                      OnboardingGraphics(compact: true, features: introFeatures.first.features),
                      Text('Built for engineering students',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary, fontWeight: FontWeight.w600)),
                      Text('Spend less time looking for notes.',
                        style: theme.textTheme.headlineSmall?.copyWith(height: 1.2)),
                      const ReadingParagraph(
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
                ReadingParagraph(
                  'NotesNav began as a personal project to share my own **handwritten engineering notes** with other students. I wanted to make the B.Tech and Diploma study materials I used for exams and daily preparation easier to find.',
                ),
                ReadingParagraph(
                  'Searching through different websites, Telegram groups and old messages takes time. I created NotesNav to keep useful study resources in one place. This app brings the NotesNav website experience to your phone.',
                ),
                ReadingParagraph(
                  'The goal is to build a **student community** where students can share their own notes, PDFs and handwritten materials through the website, so others can learn from them.',
                ),
              ],
            ),
            const SectionCard(
              icon: Icons.school_outlined,
              title: 'Organized for your course',
              children: [
                ReadingParagraph(
                  'Study materials for **Bihar Engineering University (BEU)** and **State Board of Technical Education (SBTE), Bihar** are organized by university or board, branch, semester and subject.',
                ),
                ReadingParagraph(
                  'Choose your course in **My Notes** to find relevant PDFs and PYQs. Always check the material against your **current syllabus**.',
                ),
              ],
            ),
            SectionCard(
              icon: Icons.apps_outlined,
              title: 'What you can do',
              children: [
                for (final (index, title) in const [
                  (1, 'Study material & Quick Search'),
                  (2, 'Quizzes & Practice'),
                  (3, 'Offline Library & Library Space'),
                  (4, 'Tools for your study day'),
                  (5, 'Your account & purchases'),
                  (6, 'Your course'),
                ]) ...[
                  if (index > 1) const Divider(height: 16),
                  _FeatureIntro(title: title, feature: introFeatures[index]),
                ],
                const Divider(height: 16),
                Text('Tools and reminders', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600, color: colors.onSurface)),
                const ReadingParagraph(
                  'Open **Tools** to use **PDF Studio** for formatted study PDFs, **Web Search** for public resources, **Chat to PDF** for selected conversations and **Focus Mode** for distraction-free study.',
                ),
                const ReadingParagraph(
                  'In **Settings → Notifications**, choose your official notice alerts and study reminders. The notices inbox keeps recent announcements together, while reminders can bring you back to notes, PYQs or a focus session.',
                ),
                const Divider(height: 16),
                Text('Web search', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600, color: colors.onSurface)),
                const ReadingParagraph(
                  'Find **public study resources** beyond NotesNav, including notes, PYQs, syllabi and books from educational websites, GitHub and verified Google Drive PDF links. Open available PDFs in the app, visit original sources or save files for offline study.',
                ),
                const ReadingParagraph(
                  'General subject notes can help with your course even if they are not university-specific. External links remain subject to their owners’ access rules.',
                ),
                for (final topic in [GuideTopic.notices, GuideTopic.focus]) ...[
                  const Divider(height: 16),
                  Text(topic.title, style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600, color: colors.onSurface)),
                  ReadingParagraph(topic.summary),
                ],
              ],
            ),
            SectionCard(
              icon: Icons.menu_book_outlined,
              title: 'Guide',
              children: [SectionCardRows(children: [
                for (final topic in GuideTopic.values) GuideLink(topic),
              ])],
            ),
            SectionCard(
              icon: Icons.people_outline,
              title: 'Learn and share',
              children: [
                const ReadingParagraph(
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
            Row(
              spacing: 8,
              children: [
                Expanded(child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Explore'),
                )),
                IconButton.outlined(
                  tooltip: 'Visit Website',
                  onPressed: () => _visitWebsite(context),
                  icon: const Icon(Icons.language),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureIntro extends StatelessWidget {
  const _FeatureIntro({required this.title, required this.feature});
  final String title;
  final IntroFeature feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(title, style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
        ReadingParagraph(feature.description),
        if (title == 'Study material & Quick Search')
          const ReadingParagraph('Read **free notes** or purchase detailed study notes.'),
        if (title == 'Tools for your study day') ...[
          const ReadingParagraph('Finish a **Focus Mode** timer to grow a tree in **My grove**. You can track daily app use and care for the grove on your phone.'),
        ],
        if (title == 'Offline Library & Library Space') ...[
          const ReadingParagraph('**Pause and resume downloads** and keep studying without internet.'),
          const ReadingParagraph('Create folders and subfolders in **Library Space**, link existing device PDFs, search, rename and move references without changing the original files.'),
        ],
        OnboardingGraphics(compact: true, centerIcon: feature.center, features: feature.features),
      ],
    );
  }
}
