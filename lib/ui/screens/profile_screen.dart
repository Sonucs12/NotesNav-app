import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../models/note_models.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/profile_edit_sheet.dart';
import '../widgets/section_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.profile,
    required this.onSaveProfile,
    required this.onOpenLogin,
    required this.onAuthChanged,
  });

  final User? user;
  final UserProfileData profile;
  final Future<void> Function(UserProfileData updated) onSaveProfile;
  final VoidCallback onOpenLogin;
  final VoidCallback onAuthChanged;

  Future<void> _signOut(BuildContext context) async {
    await GoogleSignIn().signOut();
    await FirebaseAuth.instance.signOut();
    onAuthChanged();
    if (context.mounted) showMessage(context, 'Signed out.');
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final activeUser = user;

    return PageBody(
      title: 'Profile',
      subtitle: 'Manage your NotesNav account and academic details.',
      children: [
        SectionCard(
          icon: Icons.person_outline,
          title: 'NotesNav Account',
          children: [
            if (activeUser != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(
                  p.displayName.isNotEmpty
                      ? p.displayName
                      : activeUser.displayName ?? 'Student',
                ),
                subtitle: Text(activeUser.email ?? activeUser.uid),
              ),
              if (p.university.isNotEmpty ||
                  p.branch.isNotEmpty ||
                  p.semester.isNotEmpty)
                Text(
                  [
                    if (p.university.isNotEmpty) p.university,
                    if (p.branch.isNotEmpty) p.branch,
                    if (p.semester.isNotEmpty) p.semester,
                  ].join(' • '),
                ),
              if (p.bio.isNotEmpty) Text(p.bio),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => showProfileEditSheet(
                        context: context,
                        initial: p,
                        onSave: (updated) async {
                          await onSaveProfile(updated);
                          if (context.mounted) {
                            showMessage(context, 'Profile updated.');
                          }
                        },
                      ),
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
            ] else ...[
              const Text(
                'Sign in with Google to sync your purchases, profile, and NotesNav posts.',
              ),
              FilledButton.icon(
                onPressed: onOpenLogin,
                icon: const Icon(Icons.login),
                label: const Text('Login / Sign Up with Google'),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
