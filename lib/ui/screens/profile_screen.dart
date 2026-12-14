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

    final courseChips = [
      if (p.university.isNotEmpty) (Icons.school_outlined, p.university),
      if (p.branch.isNotEmpty) (Icons.menu_book_outlined, p.branch),
      if (p.semester.isNotEmpty) (Icons.workspace_premium_outlined, p.semester),
    ];

    return PageBody(
      title: 'Profile',
      children: [
        SectionCard(
          icon: Icons.person_outline,
          title: 'Public Profile',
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
                      if (p.location.isNotEmpty)
                        Text(p.location, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (courseChips.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: courseChips
                    .map(
                      (c) => Chip(
                        avatar: Icon(c.$1, size: 16),
                        label: Text(c.$2),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            _ProfileFieldRow(label: 'College name', value: p.location),
            _ProfileFieldRow(label: 'Website', value: p.website),
            _ProfileFieldRow(label: 'Bio', value: p.bio),
          ],
        ),
        SectionCard(
          icon: Icons.school_outlined,
          title: 'Education',
          children: [
            _ProfileFieldRow(label: 'University', value: p.university),
            _ProfileFieldRow(label: 'Branch', value: p.branch),
            _ProfileFieldRow(label: 'Semester', value: p.semester),
          ],
        ),
        SectionCard(
          icon: Icons.qr_code_2_outlined,
          title: 'UPI QR Code',
          children: [
            if (p.supportQrUrl.isNotEmpty)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    p.supportQrUrl,
                    width: 140,
                    height: 140,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Text(
                      p.supportQrUrl,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              )
            else
              Text(
                'No UPI QR code added yet. Add one in Edit Profile so readers can support you.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        SectionCard(
          icon: Icons.link_outlined,
          title: 'Social Links',
          children: [
            _ProfileFieldRow(label: 'WhatsApp', value: p.whatsapp),
            _ProfileFieldRow(label: 'LinkedIn', value: p.linkedin),
            _ProfileFieldRow(label: 'Reddit', value: p.reddit),
            _ProfileFieldRow(label: 'YouTube', value: p.youtube),
          ],
        ),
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
              child: OutlinedButton.icon(
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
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
