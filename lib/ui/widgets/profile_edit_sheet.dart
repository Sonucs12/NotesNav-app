import 'package:flutter/material.dart';
import 'app_progress.dart';

import '../../models/profile_draft.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_bottom_sheet.dart';
import 'education_fields.dart';
import 'support_qr_editor.dart';
import 'ui_spacing.dart';
import 'messages.dart';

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
  final _dirty = ValueNotifier(false);
  late final _baseline = profileDraftValues(widget.initial);
  late final _fields = [_name, _bio, _location, _website, _supportQr,
    _whatsapp, _linkedin, _reddit, _youtube];

  @override
  void initState() {
    super.initState();
    for (final field in _fields) {
      field.addListener(_checkChanges);
    }
    // Capture the baseline before the first edit.
    _checkChanges();
  }

  UserProfileData _draft() => UserProfileData(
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
  );

  void _checkChanges() {
    _dirty.value = profileDraftValues(_draft()) != _baseline;
  }

  void _educationChanged(UserProfileData value) {
    _education = value;
    _checkChanges();
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.removeListener(_checkChanges);
      field.dispose();
    }
    _uploadingQr.dispose();
    _dirty.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _uploadingQr.value || !_dirty.value) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(_draft());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not save your profile. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return LayoutBuilder(builder: (context, constraints) {
      // The keyboard may consume most of a short landscape viewport.
      // Keep the footer and scrollable body within the actual sheet height.
      final bottom = keyboard.clamp(0.0,
        (constraints.maxHeight - 104).clamp(0.0, double.infinity)).toDouble();
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: UiSpacing.cardGap,
              children: [
                const SheetHeading(title: 'Edit profile'),
                Flexible(child: SingleChildScrollView(
                  primary: true,
                  physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
            _LabeledField(
              label: 'Display name',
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
              label: 'College name',
              controller: _location,
              hint: 'Your college name',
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
                  onChanged: _educationChanged,
                ),
              ],
            ),
            SupportQrEditor(controller: _supportQr, busy: _uploadingQr, disabled: _saving),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  'Social links',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _LabeledField(
                  label: 'WhatsApp',
                  icon: Icons.chat_bubble_outline,
                  controller: _whatsapp,
                  hint: 'Phone number',
                  keyboardType: TextInputType.phone,
                ),
                _LabeledField(
                  label: 'LinkedIn',
                  icon: Icons.business_center_outlined,
                  controller: _linkedin,
                  hint: 'Profile URL',
                  keyboardType: TextInputType.url,
                ),
                _LabeledField(
                  label: 'Reddit',
                  icon: Icons.alternate_email,
                  controller: _reddit,
                  hint: 'Username',
                ),
                _LabeledField(
                  label: 'YouTube',
                  icon: Icons.play_circle_outline,
                  controller: _youtube,
                  hint: 'Channel URL',
                  keyboardType: TextInputType.url,
                ),
              ],
            ),
                    ],
                  ),
                )),
                ValueListenableBuilder<bool>(
                  valueListenable: _dirty,
                  builder: (context, dirty, _) {
                    if (!dirty && !_saving) return const SizedBox.shrink();
                    return ValueListenableBuilder<bool>(
                      valueListenable: _uploadingQr,
                      builder: (context, uploading, _) => FilledButton.icon(
                        onPressed: _saving || uploading ? null : _save,
                        icon: _saving
                            ? const SizedBox.square(dimension: 18,
                                child: AppLoadingIndicator(strokeWidth: 2))
                            : const Icon(Icons.save_outlined),
                        label: Text(_saving ? 'Saving…' : 'Save profile'),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.icon,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
        ),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: icon == null ? null : Icon(icon, size: 20, color: colors.onSurfaceVariant),
            filled: true,
            fillColor: colors.surfaceContainerHigh,
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(borderSide: BorderSide(color: colors.primary, width: 1.5)),
          ),
        ),
      ],
    );
  }
}
