import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/messages.dart';
import '../widgets/app_action_row.dart';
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
            SectionCard(
              icon: Icons.apps_outlined,
              title: 'What you can do',
              children: [
                for (final (index, title) in const [
                  (1, 'Study material & Quick Search'),
                  (2, 'Quizzes & Practice'),
                  (3, 'Offline Library & Library Space'),
                  (4, 'Your account & purchases'),
                  (5, 'Your course'),
                ]) ...[
                  if (index > 1) const Divider(height: 16),
                  _FeatureIntro(title: title, feature: introFeatures[index]),
                ],
                const Divider(height: 16),
                Text('Web search', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600, color: colors.onSurface)),
                const _AboutText(
                  'Find **public study resources** beyond NotesNav, including notes, PYQs, syllabi and books from educational websites, GitHub and verified Google Drive PDF links. Open available PDFs in the app, visit original sources or save files for offline study.',
                ),
                const _AboutText(
                  'General subject notes can help with your course even if they are not university-specific. External links remain subject to their owners’ access rules.',
                ),
              ],
            ),
            SectionCard(
              icon: Icons.menu_book_outlined,
              title: 'Guide',
              children: [SectionCardRows(children: [
                AppActionRow(icon: Icons.auto_awesome_outlined, title: 'How to create notes',
                  onTap: () => openNotesNavGuide(context, topic: GuideTopic.notes)),
                AppActionRow(icon: Icons.folder_outlined, title: 'How to use Library Space',
                  onTap: () => openNotesNavGuide(context, topic: GuideTopic.library)),
                AppActionRow(icon: Icons.travel_explore, title: 'How to use Web search',
                  onTap: () => openNotesNavGuide(context, topic: GuideTopic.webSearch)),
              ])],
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
        _AboutText(feature.description),
        if (title == 'Study material & Quick Search')
          const _AboutText('Read **free notes** or purchase detailed study notes.'),
        if (title == 'Offline Library & Library Space') ...[
          const _AboutText('**Pause and resume downloads** and keep studying without internet.'),
          const _AboutText('Create folders and subfolders in **Library Space**, link existing device PDFs, search, rename and move references without changing the original files.'),
        ],
        OnboardingGraphics(compact: true, centerIcon: feature.center, features: feature.features),
      ],
    );
  }
}
