import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_bottom_sheet.dart';
import 'app_select.dart';
import 'messages.dart';

/// Shared bottom sheet for selecting University -> Branch -> Semester using
/// [NotesRepository]'s existing SWR-cached hierarchy calls.
Future<void> showEducationSelectSheet({
  required BuildContext context,
  required UserProfileData initial,
  required NotesRepository repo,
  required Future<void> Function(UserProfileData updated) onSave,
  String title = 'Personalize Course',
}) {
  return showAppBottomSheet<void>(
    context: context,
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
  List<HierarchyItem> _universities = const [];
  List<HierarchyItem> _branches = const [];
  List<HierarchyItem> _semesters = const [];

  late String _university = widget.initial.university;
  late String _branch = widget.initial.branch;
  late String _semester = widget.initial.semester;

  bool _saving = false;

  static bool _same(String a, String b) =>
      a.trim().isNotEmpty && a.trim().toLowerCase() == b.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    try {
      final unis = await widget.repo.getUniversities();
      if (!mounted) return;
      setState(() => _universities = unis);

      final uni = unis.where((u) => _same(u.name, _university)).firstOrNull;
      if (uni == null) return;

      final branches = await widget.repo.getBranches(uni.id);
      if (!mounted) return;
      setState(() => _branches = branches);

      final br = branches.where((b) => _same(b.name, _branch)).firstOrNull;
      if (br == null) return;

      final sems = await widget.repo.getSemesters(br.id);
      if (!mounted) return;
      setState(() => _semesters = sems);
    } catch (_) {}
  }

  Future<void> _pickUniversity(String name) async {
    setState(() {
      _university = name;
      _branch = '';
      _semester = '';
      _branches = const [];
      _semesters = const [];
    });
    final uni = _universities.where((u) => u.name == name).firstOrNull;
    if (uni == null) return;
    final branches = await widget.repo.getBranches(uni.id);
    if (mounted) setState(() => _branches = branches);
  }

  Future<void> _pickBranch(String name) async {
    setState(() {
      _branch = name;
      _semester = '';
      _semesters = const [];
    });
    final br = _branches.where((b) => b.name == name).firstOrNull;
    if (br == null) return;
    final sems = await widget.repo.getSemesters(br.id);
    if (mounted) setState(() => _semesters = sems);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.initial.copyWith(
          university: _university.trim(),
          branch: _branch.trim(),
          semester: _semester.trim(),
        ),
      );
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
            AppSelectGroup(
              children: [
                AppSelectRow<String>(
                  label: 'University',
                  value: _university.isEmpty ? null : _university,
                  placeholder: 'Select university',
                  options: _universities
                      .map((u) => SelectOption(value: u.name, label: u.name))
                      .toList(),
                  onChanged: _pickUniversity,
                ),
                AppSelectRow<String>(
                  label: 'Branch',
                  value: _branch.isEmpty ? null : _branch,
                  placeholder: 'Select branch',
                  options: _branches
                      .map((b) => SelectOption(value: b.name, label: b.name))
                      .toList(),
                  onChanged: _pickBranch,
                ),
                AppSelectRow<String>(
                  label: 'Semester',
                  value: _semester.isEmpty ? null : _semester,
                  placeholder: 'Select semester',
                  options: _semesters
                      .map((s) => SelectOption(value: s.name, label: s.name))
                      .toList(),
                  onChanged: (v) => setState(() => _semester = v),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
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
