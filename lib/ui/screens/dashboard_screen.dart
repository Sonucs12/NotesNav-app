import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.userEmail,
    required this.profile,
    required this.purchasedCount,
    required this.offlineCount,
    required this.myNotesCount,
    required this.onOpenQuickSearch,
    required this.onOpenQuizzes,
    required this.onOpenPurchases,
    required this.onOpenOffline,
    required this.onOpenMyNotes,
    required this.onOpenProfile,
  });

  final String? userEmail;
  final UserProfileData profile;
  final int purchasedCount;
  final int offlineCount;
  final int myNotesCount;
  final VoidCallback onOpenQuickSearch;
  final VoidCallback onOpenQuizzes;
  final VoidCallback onOpenPurchases;
  final VoidCallback onOpenOffline;
  final VoidCallback onOpenMyNotes;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = profile.displayName.isNotEmpty
        ? profile.displayName
        : userEmail != null
            ? userEmail!.split('@').first
            : 'Student';

    final courseLine = [
      if (profile.branch.isNotEmpty) profile.branch,
      if (profile.semester.isNotEmpty) profile.semester,
      if (profile.university.isNotEmpty) profile.university,
    ].join(' • ');

    return PageBody(
      title: 'Welcome, $name',
      subtitle: courseLine.isNotEmpty
          ? courseLine
          : 'Your NotesNav study hub for notes, PYQs, quizzes, and offline reading.',
      children: [
        SectionCard(
          icon: Icons.dashboard_outlined,
          title: 'Your Dashboard',
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(Icons.search, color: theme.colorScheme.onPrimaryContainer),
              ),
              title: const Text('Quick Search Notes & PYQs'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenQuickSearch,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(Icons.emoji_events_outlined, color: theme.colorScheme.onSecondaryContainer),
              ),
              title: const Text('Quizzes & Practice Tests'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenQuizzes,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.tertiaryContainer,
                child: Icon(Icons.article_outlined, color: theme.colorScheme.onTertiaryContainer),
              ),
              title: Text('My Notes & Posts ($myNotesCount)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenMyNotes,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.library_books_outlined),
              ),
              title: Text('Offline Library ($offlineCount)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenOffline,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.person_outline),
              ),
              title: const Text('Profile'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenProfile,
            ),
          ],
        ),
      ],
    );
  }
}
