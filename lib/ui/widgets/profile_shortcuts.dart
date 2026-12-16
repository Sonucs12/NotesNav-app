import 'package:flutter/material.dart';

import 'section_card.dart';
import 'settings_detail_row.dart';
import 'ui_spacing.dart';

/// The existing dashboard actions, now below account details in Profile.
class ProfileShortcuts extends StatelessWidget {
  const ProfileShortcuts({super.key, required this.offlineCount,
    required this.onOpenQuickSearch, required this.onOpenQuizzes,
    required this.onOpenOffline, required this.onOpenMyNotes,
    this.onOpenPdfStudio});
  final int offlineCount;
  final VoidCallback onOpenQuickSearch;
  final VoidCallback onOpenQuizzes;
  final VoidCallback onOpenOffline;
  final VoidCallback onOpenMyNotes;
  final VoidCallback? onOpenPdfStudio;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rows = <({String title, IconData icon, Color background, Color foreground, VoidCallback action})>[
      (title: 'Quick Search Notes & PYQs', icon: Icons.search,
        background: c.primaryContainer, foreground: c.onPrimaryContainer, action: onOpenQuickSearch),
      if (onOpenPdfStudio != null)
        (title: 'Generate Notes & PDFs', icon: Icons.auto_awesome_outlined,
          background: c.primaryContainer, foreground: c.onPrimaryContainer, action: onOpenPdfStudio!),
      (title: 'Quizzes & Practice Tests', icon: Icons.emoji_events_outlined,
        background: c.secondaryContainer, foreground: c.onSecondaryContainer, action: onOpenQuizzes),
      (title: 'My Notes', icon: Icons.description_outlined,
        background: c.tertiaryContainer, foreground: c.onTertiaryContainer, action: onOpenMyNotes),
      (title: 'Offline Library ($offlineCount)', icon: Icons.library_books_outlined,
        background: c.surfaceContainerHighest, foreground: c.onSurface, action: onOpenOffline),
    ];
    return SectionCard(icon: Icons.dashboard_outlined, title: 'Your Dashboard',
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
  }
}
