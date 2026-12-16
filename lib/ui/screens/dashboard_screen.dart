import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/settings_detail_row.dart';
import '../widgets/ui_spacing.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.userEmail,
    required this.profile,
    required this.purchasedCount,
    required this.offlineCount,
    required this.onOpenQuickSearch,
    required this.onOpenQuizzes,
    required this.onOpenPurchases,
    required this.onOpenOffline,
    required this.onOpenMyNotes,
    required this.onOpenProfile,
    this.onOpenPdfStudio,
  });

  final String? userEmail;
  final UserProfileData profile;
  final int purchasedCount;
  final int offlineCount;
  final VoidCallback onOpenQuickSearch;
  final VoidCallback onOpenQuizzes;
  final VoidCallback onOpenPurchases;
  final VoidCallback onOpenOffline;
  final VoidCallback onOpenMyNotes;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenPdfStudio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = profile.displayName.isNotEmpty
        ? profile.displayName
        : userEmail != null
            ? userEmail!.split('@').first
            : 'Student';

    return PageBody(
      title: 'Welcome, $name',
      children: [
        SectionCard(
          icon: Icons.dashboard_outlined,
          title: 'Your Dashboard',
          children: [
            SectionCardRows(children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
              minTileHeight: 52,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(Icons.search, color: theme.colorScheme.onPrimaryContainer),
              ),
              title: Text('Quick Search Notes & PYQs', style: settingsDetailTitleStyle(context)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenQuickSearch,
            ),
            if (onOpenPdfStudio != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
                minTileHeight: 52,
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(Icons.auto_awesome_outlined, color: theme.colorScheme.onPrimaryContainer),
                ),
                title: Text('Generate Notes & PDFs', style: settingsDetailTitleStyle(context)),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenPdfStudio,
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
              minTileHeight: 52,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(Icons.emoji_events_outlined, color: theme.colorScheme.onSecondaryContainer),
              ),
              title: Text('Quizzes & Practice Tests', style: settingsDetailTitleStyle(context)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenQuizzes,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
              minTileHeight: 52,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.tertiaryContainer,
                child: Icon(Icons.description_outlined, color: theme.colorScheme.onTertiaryContainer),
              ),
              title: Text('My Notes', style: settingsDetailTitleStyle(context)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenMyNotes,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
              minTileHeight: 52,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.library_books_outlined),
              ),
              title: Text('Offline Library ($offlineCount)', style: settingsDetailTitleStyle(context)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenOffline,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 2),
              minTileHeight: 52,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.person_outline),
              ),
              title: Text('Profile', style: settingsDetailTitleStyle(context)),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenProfile,
            ),
            ]),
          ],
        ),
      ],
    );
  }
}
