import 'package:flutter/material.dart';
import 'app_progress.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_bottom_sheet.dart';
import 'education_fields.dart';
import 'messages.dart';

bool hasCompleteCourse(UserProfileData profile) =>
    profile.university.trim().isNotEmpty &&
    profile.branch.trim().isNotEmpty &&
    profile.semester.trim().isNotEmpty;

/// Shared bottom sheet for selecting University -> Branch -> Semester using
/// [NotesRepository]'s existing SWR-cached hierarchy calls.
Future<void> showEducationSelectSheet({
  required BuildContext context,
  required UserProfileData initial,
  required NotesRepository repo,
  required Future<void> Function(UserProfileData updated) onSave,
  String title = 'Personalize Course',
  bool requiredSelection = false,
}) {
  return showAppBottomSheet<void>(
    context: context,
    dismissible: !requiredSelection,
    builder: (ctx) => _EducationSelectBody(
      initial: initial,
      repo: repo,
      onSave: onSave,
      title: title,
    ),
  );
}

class _EducationSelectBody extends StatefulWidget {
  const _EducationSelectBody({
    required this.initial,
    required this.repo,
    required this.onSave,
    required this.title,
  });

  final UserProfileData initial;
  final NotesRepository repo;
  final Future<void> Function(UserProfileData updated) onSave;
  final String title;

  @override
  State<_EducationSelectBody> createState() => _EducationSelectBodyState();
}

class _EducationSelectBodyState extends State<_EducationSelectBody> {
  late UserProfileData _draft = widget.initial;
  bool _saving = false;

  bool get _complete => hasCompleteCourse(_draft);

  Future<void> _save() async {
    if (_saving || !_complete) return;
    setState(() => _saving = true);
    try {
      if (_draft.university != widget.initial.university ||
          _draft.branch != widget.initial.branch ||
          _draft.semester != widget.initial.semester) {
        await widget.onSave(_draft);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showError(context, e, fallback: 'Could not update course selection.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
        primary: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            SheetHeading(
              title: widget.title,
              icon: Icons.school_outlined,
            ),
            IgnorePointer(
              ignoring: _saving,
              child: EducationFields(
                initial: widget.initial,
                repo: widget.repo,
                onChanged: (value) => setState(() => _draft = value),
              ),
            ),
            FilledButton.icon(
              onPressed: _saving || !_complete ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: AppLoadingIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(_saving ? 'Saving...' : 'Save Course'),
            ),
          ],
        ),
      ),
    );
  }
}
