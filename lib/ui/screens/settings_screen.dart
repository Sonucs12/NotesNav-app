import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/profile_edit_sheet.dart';
import '../widgets/section_card.dart';
import '../widgets/update_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.user,
    required this.profile,
    required this.onSaveProfile,
    required this.onAuthChanged,
    required this.updates,
  });

  final SettingsController settings;
  final User? user;
  final UserProfileData profile;
  final Future<void> Function(UserProfileData updated) onSaveProfile;
  final VoidCallback onAuthChanged;
  final UpdateController updates;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      showMessage(context, 'Enter your email and password.');
      return;
    }
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      widget.onAuthChanged();
      if (mounted) showMessage(context, 'Signed in to NotesNav.');
    } on FirebaseAuthException catch (e) {
      if (mounted) showMessage(context, e.message ?? 'Sign in failed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    widget.onAuthChanged();
    if (mounted) showMessage(context, 'Signed out.');
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final p = widget.profile;

    return PageBody(
      title: 'Profile & Settings',
      subtitle: 'Manage your NotesNav profile, account, and theme.',
      children: [
        SectionCard(
          icon: Icons.person_outline,
          title: 'NotesNav Account',
          children: [
            if (user != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(
                  p.displayName.isNotEmpty
                      ? p.displayName
                      : user.displayName ?? 'Student',
                ),
                subtitle: Text(user.email ?? user.uid),
              ),
              if (p.university.isNotEmpty || p.branch.isNotEmpty || p.semester.isNotEmpty)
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
                          await widget.onSaveProfile(updated);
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
                      onPressed: _signOut,
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign Out'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _signIn,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(_busy ? 'Signing in...' : 'Sign In'),
              ),
            ],
          ],
        ),
        ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) {
            final current = widget.settings.value.theme;
            return SectionCard(
              icon: Icons.palette_outlined,
              title: 'Theme',
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'system', label: Text('System')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                  ],
                  selected: {current},
                  onSelectionChanged: (sel) => widget.settings.setTheme(sel.first),
                ),
              ],
            );
          },
        ),
        UpdateCard(updates: widget.updates),
      ],
    );
  }
}
