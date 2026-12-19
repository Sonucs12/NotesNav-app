import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/google_account_history.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/cached_profile_avatar.dart';
import '../widgets/profile_edit_sheet.dart';
import '../widgets/section_card.dart';
import '../widgets/ui_spacing.dart';
import '../../features/index_admin/index_admin_screen.dart';
import '../../features/index_admin/index_admin_cache.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.profile,
    required this.repo,
    required this.onSaveProfile,
    required this.onOpenLogin,
    required this.onAuthChanged,
    required this.shortcuts,
  });

  final User? user;
  final UserProfileData profile;
  final NotesRepository repo;
  final Future<void> Function(UserProfileData updated) onSaveProfile;
  final VoidCallback onOpenLogin;
  final VoidCallback onAuthChanged;
  final Widget shortcuts;

  Future<void> _signOut(BuildContext context) async {
    final auth = FirebaseAuth.instance;
    final google = auth.currentUser?.providerData.any((p) => p.providerId == 'google.com') ?? false;
    if (google) {
      await GoogleAccountHistory.instance.rememberUser(auth.currentUser);
      try { await GoogleSignIn().signOut(); } catch (_) {
        // A provider logout failure must not block Firebase session cleanup.
      }
    }
    final uid = auth.currentUser?.uid;
    await auth.signOut();
    if (uid != null) {
      try { await IndexAdminCache.clear(uid); } catch (_) {}
    }
    onAuthChanged();
    if (context.mounted) showMessage(context, 'Signed out.');
  }

  Future<void> _openEditor(BuildContext context) async {
    await showProfileEditSheet(
      context: context,
      initial: profile,
      repo: repo,
      onSave: (updated) async {
        await onSaveProfile(updated);
        if (context.mounted) {
          showMessage(context, 'Profile updated.');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = profile;
    final activeUser = user;

    if (activeUser == null) {
      return PageBody(
        title: 'Profile',
        children: [
          SectionCard(
            icon: Icons.person,
            title: 'NotesNav Account',
            children: [
              const Text(
                'Sign in with Google to sync your purchases, profile, and course notes.',
              ),
              FilledButton.icon(
                onPressed: onOpenLogin,
                icon: const Icon(Icons.login),
                label: const Text('Login / Sign Up with Google'),
              ),
            ],
          ),
          shortcuts,
        ],
      );
    }

    final displayName = p.displayName.isNotEmpty
        ? p.displayName
        : activeUser.displayName ?? 'Student';

    return PageBody(
      title: 'Profile',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: UiSpacing.cardGap,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    CachedProfileAvatar(
                      userId: activeUser.uid,
                      photoUrl: activeUser.photoURL,
                      displayName: displayName,
                    ),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(displayName, style: theme.textTheme.titleMedium,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text(activeUser.email ?? activeUser.uid,
                          style: theme.textTheme.bodySmall,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    )),
                  ],
                ),
                Divider(height: 1, color: theme.colorScheme.outlineVariant),
                _ProfileFieldRow(icon: Icons.school, label: 'University', value: p.university),
                _ProfileFieldRow(icon: Icons.menu_book, label: 'Branch', value: p.branch),
                _ProfileFieldRow(icon: Icons.layers, label: 'Semester', value: p.semester),
                FilledButton(
                  onPressed: () => _openEditor(context),
                  child: const Text('Edit profile'),
                ),
              ],
            ),
          ),
        ),
        shortcuts,
        IndexAdminShortcut(key: ValueKey(activeUser.uid), user: activeUser),
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Icon(Icons.logout, color: theme.colorScheme.error),
            title: Text('Sign out', style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error, fontWeight: FontWeight.w500)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _signOut(context),
          ),
        ),
      ],
    );
  }
}

class _ProfileFieldRow extends StatelessWidget {
  const _ProfileFieldRow({required this.icon, required this.label, required this.value});
  final IconData icon;

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      spacing: 12,
      children: [
        Icon(icon, size: 22, color: colors.onSurfaceVariant),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label, style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant, letterSpacing: 0)),
            Text(value.isNotEmpty ? value : 'Not set',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500, letterSpacing: 0,
                color: value.isNotEmpty ? colors.onSurface : colors.onSurfaceVariant)),
          ],
        )),
      ],
    );
  }
}
