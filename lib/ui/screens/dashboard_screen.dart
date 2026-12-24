import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../features/reading_progress/continue_reading.dart';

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
    required this.onOpenFocus,
    required this.onOpenStudio,
    this.reading,
    this.onContinueReading,
    this.recentNotes,
    this.recentFiles,
  });

  final String name;
  final String university;
  final VoidCallback onOpenMyNotes;
  final VoidCallback onOpenQuizzes;
  final VoidCallback onOpenFocus, onOpenStudio;
  final ValueListenable<ReadingResume?>? reading;
  final ValueChanged<ReadingResume>? onContinueReading;
  final Widget? recentNotes;
  final Widget? recentFiles;

  static const _side = EdgeInsets.symmetric(horizontal: 12);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Compact cards at normal text size, with room for two-line titles at larger sizes.
    final titleSize = theme.textTheme.titleMedium?.fontSize ?? 16.0;
    final extraTitleHeight = (MediaQuery.textScalerOf(context).scale(titleSize) - titleSize)
        .clamp(0.0, double.infinity).toDouble() * 2.3;
    return PageBody(
      title: 'Dashboard',
      showTitle: false,
      // No outer side padding: the shortcut row scrolls from screen edge to edge.
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(padding: _side, child: _WelcomeCard(name: name, university: university)),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Padding(padding: _side, child: Text('Quick access',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          SizedBox(height: 144.0 + extraTitleHeight, child: ListView(
            key: const PageStorageKey('dashboard-quick-access'),
            scrollDirection: Axis.horizontal,
            padding: _side,
            children: [
              _StudyShortcut(title: 'View your notes',
                icon: Icons.menu_book_rounded, extra: Icons.bookmark_rounded,
                accent: colors.primary, onTap: onOpenMyNotes),
              const SizedBox(width: UiSpacing.dashboardShortcutGap),
              _StudyShortcut(title: 'Practice quizzes',
                icon: Icons.emoji_events_rounded, extra: Icons.bolt_rounded,
                accent: colors.tertiary, onTap: onOpenQuizzes),
              const SizedBox(width: UiSpacing.dashboardShortcutGap),
              _StudyShortcut(title: 'Focus Mode',
                icon: Icons.timer_rounded, extra: Icons.spa_rounded,
                accent: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF80CFA3) : const Color(0xFF33845C), onTap: onOpenFocus),
              const SizedBox(width: UiSpacing.dashboardShortcutGap),
              _StudyShortcut(title: 'PDF Studio',
                icon: Icons.auto_awesome_rounded, extra: Icons.description_rounded,
                accent: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFFBBA5F4) : const Color(0xFF8665C5), onTap: onOpenStudio),
            ],
          )),
        ]),
        if (reading != null && onContinueReading != null)
          ValueListenableBuilder<ReadingResume?>(valueListenable: reading!,
            builder: (_, resume, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, spacing: UiSpacing.pageGap,
              children: [
                if (resume != null) Padding(padding: _side,
                  child: ContinueReadingCard(resume: resume,
                    onResume: () => onContinueReading!(resume))),
                if (recentNotes != null) Padding(padding: _side, child: recentNotes!),
                if (recentFiles != null) Padding(padding: _side, child: recentFiles!),
              ],
            ))
        else ...[
          if (recentNotes != null) Padding(padding: _side, child: recentNotes!),
          if (recentFiles != null) Padding(padding: _side, child: recentFiles!),
        ],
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

class _StudyShortcut extends StatefulWidget {
  const _StudyShortcut({required this.title, required this.icon,
    required this.extra, required this.accent, required this.onTap});
  final String title;
  final IconData icon, extra;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_StudyShortcut> createState() => _StudyShortcutState();
}

class _StudyShortcutState extends State<_StudyShortcut> {
  // Hover/press only rebuilds the animated bits through this notifier.
  final _active = ValueNotifier<bool>(false);
  int _hover = 0;
  int _press = 0;

  void _set() => _active.value = _hover + _press > 0;

  @override
  void dispose() {
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title, icon = widget.icon;
    final extra = widget.extra, accent = widget.accent, onTap = widget.onTap;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = theme.colorScheme.surface;
    // Colourful in both themes: a strong accent wash in light, a deeper one in dark.
    final top = Color.alphaBlend(accent.withValues(alpha: dark ? .42 : .30), surface);
    final bottom = Color.alphaBlend(accent.withValues(alpha: dark ? .16 : .08), surface);
    final ink = theme.colorScheme.onSurface;
    return SizedBox(width: 160, child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: bottom,
      child: InkWell(
        onTap: onTap,
        onHover: (v) { _hover = v ? 1 : 0; _set(); },
        onHighlightChanged: (v) { _press = v ? 1 : 0; _set(); },
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom])),
          child: Stack(children: [
            Positioned(right: -26, top: -26, child: _Disc(size: 110, color: accent.withValues(alpha: dark ? .22 : .16))),
            Positioned(right: 30, top: 58, child: _Disc(size: 22, color: accent.withValues(alpha: .20))),
            Positioned(left: -20, bottom: -34, child: _Disc(size: 84, color: accent.withValues(alpha: dark ? .14 : .10))),
            Positioned(right: 16, top: 16, child: RepaintBoundary(child: ValueListenableBuilder<bool>(
              valueListenable: _active,
              builder: (context, on, _) => AnimatedRotation(turns: on ? .06 : .03,
                duration: const Duration(milliseconds: 220), curve: Curves.easeOutBack,
                child: AnimatedScale(scale: on ? 1.2 : 1, duration: const Duration(milliseconds: 220),
                  child: Icon(extra, size: 28, color: accent.withValues(alpha: .55))))))),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ValueListenableBuilder<bool>(valueListenable: _active, builder: (context, on, tile) =>
                  AnimatedScale(scale: on ? 1.12 : 1, duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack, child: AnimatedRotation(turns: on ? -.02 : 0,
                      duration: const Duration(milliseconds: 200), child: tile)),
                  child: Container(width: 56, height: 56,
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: .35), blurRadius: 12, offset: const Offset(0, 5))]),
                    child: Icon(icon, size: 32, color: theme.colorScheme.surface))),
                const Spacer(),
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: ink, height: 1.15)),
              ]),
            ),
          ]),
        ),
      ),
    ));
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.size, required this.color});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size,
    child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: color)));
}
