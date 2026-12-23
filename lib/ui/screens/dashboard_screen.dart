import 'package:flutter/material.dart';

import '../widgets/page_body.dart';
import '../widgets/ui_spacing.dart';
import 'onboarding/onboarding_graphics.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.name,
    this.university = '',
    required this.onOpenMyNotes,
    required this.onOpenQuizzes,
    this.recentFiles,
  });

  final String name;
  final String university;
  final VoidCallback onOpenMyNotes;
  final VoidCallback onOpenQuizzes;
  final Widget? recentFiles;

  @override
  static const _side = EdgeInsets.symmetric(horizontal: 12);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PageBody(
      title: 'Dashboard',
      showTitle: false,
      // No outer side padding: the shortcut row scrolls from screen edge to edge.
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(padding: _side, child: _WelcomeCard(name: name, university: university)),
        SizedBox(height: 176, child: ListView(
          scrollDirection: Axis.horizontal,
          padding: _side,
          children: [
            _StudyShortcut(title: 'View your notes', icon: Icons.menu_book_outlined,
              accent: colors.primary, onTap: onOpenMyNotes),
            const SizedBox(width: UiSpacing.dashboardShortcutGap),
            _StudyShortcut(title: 'Practice quizzes', icon: Icons.quiz_outlined,
              accent: colors.tertiary, onTap: onOpenQuizzes),
          ],
        )),
        if (recentFiles != null) Padding(padding: _side, child: recentFiles!),
      ],
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.name, required this.university});
  final String name, university;

  static const _features = [
    TourFeature(Icons.description_outlined, 'Notes', Color(0xFFEF7777)),
    TourFeature(Icons.history_edu_outlined, 'PYQs', Color(0xFFE6B84C)),
    TourFeature(Icons.quiz_outlined, 'Quizzes', Color(0xFF79B9F5)),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: UiSpacing.cardGap,
          children: [
            Text('Hiii 😊,', style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 2,
              children: [
                _WelcomeName(key: ValueKey(name), name: name),
                Text(university.trim().isEmpty
                    ? 'Your study companion for notes, PYQs and quizzes.'
                    : 'Your study companion for ${university.trim()} students.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
            const OnboardingGraphics(features: _features, compact: true),
          ],
        ),
      ),
    );
  }
}

/// Only the name is animated. Its final layout is reserved from the first
/// frame, and unchanged profile data cannot restart this entrance.
class _WelcomeName extends StatefulWidget {
  const _WelcomeName({super.key, required this.name});
  final String name;

  @override
  State<_WelcomeName> createState() => _WelcomeNameState();
}

class _WelcomeNameState extends State<_WelcomeName> with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 520));
  late final _curve = CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
  late final _slide = Tween(begin: const Offset(0, -.65), end: Offset.zero).animate(_curve);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (!_started) {
      _entrance.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _curve.dispose();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RepaintBoundary(child: ClipRect(
      child: FadeTransition(opacity: _curve,
        child: SlideTransition(position: _slide,
          child: Text(widget.name, style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
    ));
  }
}

class _StudyShortcut extends StatelessWidget {
  const _StudyShortcut({required this.title, required this.icon,
    required this.accent, required this.onTap});
  final String title;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(width: 164, child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              RepaintBoundary(child: SizedBox(width: 76, height: 62,
                child: Stack(alignment: Alignment.center, children: [
                  Positioned(right: 3, top: 4, child: Transform.rotate(
                    angle: .15, child: Container(width: 46, height: 50,
                      decoration: BoxDecoration(color: accent.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(12))))),
                  Positioned(left: 5, bottom: 4, child: Transform.rotate(
                    angle: -.10, child: Container(width: 48, height: 50,
                      decoration: BoxDecoration(color: Color.alphaBlend(
                        accent.withValues(alpha: .18), theme.colorScheme.surfaceContainerHighest),
                        border: Border.all(color: accent.withValues(alpha: .35)),
                        borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, color: accent, size: 28)))),
                ]),
              )),
              const Spacer(),
              Row(children: [
                Expanded(child: Text(title, style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface))),
                Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
              ]),
            ],
          ),
        ),
      ),
    ));
  }
}
