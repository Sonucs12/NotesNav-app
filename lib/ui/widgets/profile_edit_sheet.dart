import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';

Future<void> showProfileEditSheet({
  required BuildContext context,
  required UserProfileData initial,
  required Future<void> Function(UserProfileData updated) onSave,
}) {
  final name = TextEditingController(text: initial.displayName);
  final university = TextEditingController(text: initial.university);
  final branch = TextEditingController(text: initial.branch);
  final semester = TextEditingController(text: initial.semester);
  final location = TextEditingController(text: initial.location);
  final bio = TextEditingController(text: initial.bio);
  final whatsapp = TextEditingController(text: initial.whatsapp);
  var saving = false;

  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              const SheetHeading(title: 'Edit profile', icon: Icons.edit_outlined),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Display Name'),
              ),
              TextField(
                controller: university,
                decoration: const InputDecoration(labelText: 'University'),
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: TextField(
                      controller: branch,
                      decoration: const InputDecoration(labelText: 'Branch'),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: semester,
                      decoration: const InputDecoration(labelText: 'Semester'),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: location,
                decoration: const InputDecoration(labelText: 'Location / City'),
              ),
              TextField(
                controller: whatsapp,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'WhatsApp Number'),
              ),
              TextField(
                controller: bio,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Bio'),
              ),
              FilledButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        setModalState(() => saving = true);
                        try {
                          await onSave(
                            UserProfileData(
                              displayName: name.text.trim(),
                              university: university.text.trim(),
                              branch: branch.text.trim(),
                              semester: semester.text.trim(),
                              location: location.text.trim(),
                              bio: bio.text.trim(),
                              whatsapp: whatsapp.text.trim(),
                              website: initial.website,
                            ),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) showError(ctx, e, fallback: 'Could not save your profile. Try again.');
                        } finally {
                          if (ctx.mounted) setModalState(() => saving = false);
                        }
                      },
                icon: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(saving ? 'Saving...' : 'Save Profile'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
