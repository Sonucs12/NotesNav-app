import 'package:flutter/material.dart';

import 'section_card.dart';
import 'settings_detail_row.dart';
import 'ui_spacing.dart';

/// The existing dashboard actions, now below account details in Profile.
class ProfileShortcuts extends StatelessWidget {
  const ProfileShortcuts({super.key, required this.offlineCount,
    required this.onOpenQuickSearch, required this.onOpenQuizzes,
    required this.onOpenOffline, required this.onOpenMyNotes,
    this.onOpenPdfStudio, this.onOpenTools, this.notices});
  final Widget? notices;
  final int offlineCount;
  final VoidCallback onOpenQuickSearch;
  final VoidCallback onOpenQuizzes;
  final VoidCallback onOpenOffline;
  final VoidCallback onOpenMyNotes;
  final VoidCallback? onOpenPdfStudio;
  final VoidCallback? onOpenTools;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rows = <({String title, IconData icon, Color background, Color foreground, VoidCallback action})>[
      (title: 'Quick Search Notes & PYQs', icon: Icons.search,
        background: c.primaryContainer, foreground: c.onPrimaryContainer, action: onOpenQuickSearch),
      if (onOpenPdfStudio != null && onOpenTools == null)
        (title: 'Generate Notes & PDFs', icon: Icons.auto_awesome,
          background: c.primaryContainer, foreground: c.onPrimaryContainer, action: onOpenPdfStudio!),
      (title: 'Quizzes & Practice Tests', icon: Icons.emoji_events,
        background: c.secondaryContainer, foreground: c.onSecondaryContainer, action: onOpenQuizzes),
      (title: 'My Notes', icon: Icons.description,
        background: c.tertiaryContainer, foreground: c.onTertiaryContainer, action: onOpenMyNotes),
      (title: 'Offline Library ($offlineCount)', icon: Icons.library_books,
        background: c.surfaceContainerHighest, foreground: c.onSurface, action: onOpenOffline),
    ];
    final dashboard = SectionCard(icon: Icons.dashboard, title: 'Your Dashboard', trailing: notices,
      children: [SectionCardRows(children: [
        for (final row in rows)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
            minTileHeight: 52,
            leading: CircleAvatar(radius: 18, backgroundColor: row.background,
              child: Icon(row.icon, color: row.foreground)),
            title: Text(row.title, style: settingsDetailTitleStyle(context)),
            trailing: const Icon(Icons.chevron_right), onTap: row.action,
          ),
      ])],
    );
    if (onOpenTools == null) return dashboard;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: UiSpacing.pageGap, children: [
      dashboard,
      Card(clipBehavior: Clip.antiAlias, child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(radius: 20, backgroundColor: c.primaryContainer,
          child: Icon(Icons.widgets_outlined, color: c.onPrimaryContainer)),
        title: Text('Tools', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: const Text('PDF Studio, Web Search & browser extension'),
        trailing: const Icon(Icons.chevron_right), onTap: onOpenTools,
      )),
    ]);
  }
}
