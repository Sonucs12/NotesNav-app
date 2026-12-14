import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/profile_edit_sheet.dart';
import '../widgets/section_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.profile,
    required this.repo,
    required this.onSaveProfile,
    required this.onOpenLogin,
    required this.onAuthChanged,
  });

  final User? user;
  final UserProfileData profile;
  final NotesRepository repo;
  final Future<void> Function(UserProfileData updated) onSaveProfile;
  final VoidCallback onOpenLogin;
  final VoidCallback onAuthChanged;

  Future<void> _signOut(BuildContext context) async {
    await GoogleSignIn().signOut();
    await FirebaseAuth.instance.signOut();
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
    final colors = theme.colorScheme;
    final p = profile;
    final activeUser = user;

    if (activeUser == null) {
      return PageBody(
        title: 'Profile',
        children: [
          SectionCard(
            icon: Icons.person_outline,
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
        ],
      );
    }

    final displayName = p.displayName.isNotEmpty
        ? p.displayName
        : activeUser.displayName ?? 'Student';

    return PageBody(
      title: 'Profile',
      children: [
        SectionCard(
          icon: Icons.person_outline,
          title: 'NotesNav Account',
          children: [
            Row(
              spacing: 14,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundImage: activeUser.photoURL != null
                      ? NetworkImage(activeUser.photoURL!)
                      : null,
                  child: activeUser.photoURL == null
                      ? Text(
                          displayName.characters.first.toUpperCase(),
                          style: theme.textTheme.titleLarge,
                        )
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(displayName, style: theme.textTheme.titleMedium),
                      Text(
                        activeUser.email ?? activeUser.uid,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _ProfileFieldRow(label: 'University', value: p.university),
            _ProfileFieldRow(label: 'Branch', value: p.branch),
            _ProfileFieldRow(label: 'Semester', value: p.semester),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openEditor(context),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit Profile'),
                  ),
                ),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: colors.onError,
                    ),
                    onPressed: () => _signOut(context),
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign Out'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileFieldRow extends StatelessWidget {
  const _ProfileFieldRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.onSurfaceVariant,
          ),
        ),
        Text(
          value.isNotEmpty ? value : 'Not set',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: value.isNotEmpty ? colors.onSurface : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
