import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_bottom_sheet.dart';
import 'education_fields.dart';
import 'support_qr_editor.dart';

Future<void> showProfileEditSheet({
  required BuildContext context,
  required UserProfileData initial,
  required NotesRepository repo,
  required Future<void> Function(UserProfileData updated) onSave,
}) {
  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) => _ProfileEditSheetBody(
      initial: initial,
      repo: repo,
      onSave: onSave,
    ),
  );
}

class _ProfileEditSheetBody extends StatefulWidget {
  const _ProfileEditSheetBody({
    required this.initial,
    required this.repo,
    required this.onSave,
  });

  final UserProfileData initial;
  final NotesRepository repo;
  final Future<void> Function(UserProfileData updated) onSave;

  @override
  State<_ProfileEditSheetBody> createState() => _ProfileEditSheetBodyState();
}

class _ProfileEditSheetBodyState extends State<_ProfileEditSheetBody> {
  late final _name = TextEditingController(text: widget.initial.displayName);
  late final _bio = TextEditingController(text: widget.initial.bio);
  late final _location = TextEditingController(text: widget.initial.location);
  late final _website = TextEditingController(text: widget.initial.website);
  late final _supportQr = TextEditingController(text: widget.initial.supportQrUrl);
  late final _whatsapp = TextEditingController(text: widget.initial.whatsapp);
  late final _linkedin = TextEditingController(text: widget.initial.linkedin);
  late final _reddit = TextEditingController(text: widget.initial.reddit);
  late final _youtube = TextEditingController(text: widget.initial.youtube);

  late UserProfileData _education = widget.initial;

  bool _saving = false;
  final _uploadingQr = ValueNotifier(false);

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _location.dispose();
    _website.dispose();
    _supportQr.dispose();
    _uploadingQr.dispose();
    _whatsapp.dispose();
    _linkedin.dispose();
    _reddit.dispose();
    _youtube.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _uploadingQr.value) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        UserProfileData(
          displayName: _name.text.trim(),
          bio: _bio.text.trim(),
          website: _website.text.trim(),
          location: _location.text.trim(),
          university: _education.university.trim(),
          branch: _education.branch.trim(),
          semester: _education.semester.trim(),
          supportQrUrl: _supportQr.text.trim(),
          whatsapp: _whatsapp.text.trim(),
          linkedin: _linkedin.text.trim(),
          reddit: _reddit.text.trim(),
          youtube: _youtube.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        primary: true,
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text('Edit Profile', style: theme.textTheme.titleLarge),
            _LabeledField(
              label: 'Display Name',
              controller: _name,
              hint: 'Your name',
            ),
            _LabeledField(
              label: 'Bio',
              controller: _bio,
              hint: 'Tell something about yourself',
              maxLines: 3,
            ),
            _LabeledField(
              label: 'College Name',
              controller: _location,
              hint: 'Your College Name',
            ),
            _LabeledField(
              label: 'Website',
              controller: _website,
              hint: 'https://',
              keyboardType: TextInputType.url,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(
                  'Education',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                EducationFields(
                  initial: widget.initial,
                  repo: widget.repo,
                  onChanged: (value) => _education = value,
                ),
              ],
            ),
            SupportQrEditor(controller: _supportQr, busy: _uploadingQr, disabled: _saving),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  'Social Links',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _LabeledField(
                  label: 'WhatsApp Number',
                  controller: _whatsapp,
                  hint: 'WhatsApp number',
                  keyboardType: TextInputType.phone,
                ),
                _LabeledField(
                  label: 'LinkedIn URL',
                  controller: _linkedin,
                  hint: 'LinkedIn URL',
                  keyboardType: TextInputType.url,
                ),
                _LabeledField(
                  label: 'Reddit Username',
                  controller: _reddit,
                  hint: 'Reddit username',
                ),
                _LabeledField(
                  label: 'YouTube Channel URL',
                  controller: _youtube,
                  hint: 'YouTube channel URL',
                  keyboardType: TextInputType.url,
                ),
              ],
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _uploadingQr,
              builder: (context, uploading, _) => FilledButton.icon(
              onPressed: _saving || uploading ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving...' : 'Save Profile'),
            )),
          ],
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}
