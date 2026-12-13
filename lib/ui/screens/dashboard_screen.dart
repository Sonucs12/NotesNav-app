import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/update_card.dart';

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
    required this.updates,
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
  final UpdateController updates;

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
        UpdateCard(updates: updates, onlyWhenAvailable: true),
        SectionCard(
          icon: Icons.bolt_outlined,
          title: 'Quick Actions',
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: onOpenQuickSearch,
                  icon: const Icon(Icons.search),
                  label: const Text('Quick Search'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onOpenQuizzes,
                  icon: const Icon(Icons.quiz_outlined),
                  label: const Text('Quizzes'),
                ),
                OutlinedButton.icon(
                  onPressed: onOpenPurchases,
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: Text('Purchases ($purchasedCount)'),
                ),
                OutlinedButton.icon(
                  onPressed: onOpenOffline,
                  icon: const Icon(Icons.offline_pin_outlined),
                  label: Text('Offline ($offlineCount)'),
                ),
              ],
            ),
          ],
        ),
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
              subtitle: const Text('Find PDFs by University, Branch, Semester & Subject'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenQuickSearch,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(Icons.quiz_outlined, color: theme.colorScheme.onSecondaryContainer),
              ),
              title: const Text('Quizzes & Practice Tests'),
              subtitle: const Text('Test mode with timer or practice with explanations'),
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
              subtitle: const Text('View and manage your uploaded NotesNav posts'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenMyNotes,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.offline_pin_outlined),
              ),
              title: Text('Offline Library ($offlineCount)'),
              subtitle: const Text('Read saved PDFs inside the app without internet'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenOffline,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.person_outline),
              ),
              title: const Text('Profile & Settings'),
              subtitle: Text(userEmail ?? 'Sign in to sync purchases & profile'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenProfile,
            ),
          ],
        ),
      ],
    );
  }
}
