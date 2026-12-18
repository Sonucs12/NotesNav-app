import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_select.dart';
import 'app_progress.dart';

/// Shared course picker for profile editing and onboarding. Uses the existing
/// cached hierarchy queries and discards out-of-order selection responses.
class EducationFields extends StatefulWidget {
  const EducationFields({
    super.key, required this.initial, required this.repo, required this.onChanged,
  });
  final UserProfileData initial;
  final NotesRepository repo;
  final ValueChanged<UserProfileData> onChanged;

  @override
  State<EducationFields> createState() => _EducationFieldsState();
}

class _EducationFieldsState extends State<EducationFields> {
  late UserProfileData _value = widget.initial;
  List<HierarchyItem> _universities = const [];
  List<HierarchyItem> _branches = const [];
  List<HierarchyItem> _semesters = const [];
  int _generation = 0;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  HierarchyItem? _find(List<HierarchyItem> items, String name) => items
      .where((i) => i.name.trim().toLowerCase() == name.trim().toLowerCase())
      .firstOrNull;

  bool _current(int generation) => mounted && generation == _generation;

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() { _loading = true; _failed = false; });
    try {
      final universities = await widget.repo.getUniversities();
      if (!_current(generation)) return;
      setState(() => _universities = universities);
      final university = _find(universities, _value.university);
      final branches = university == null ? <HierarchyItem>[]
          : await widget.repo.getBranches(university.id);
      if (!_current(generation)) return;
      setState(() => _branches = branches);
      final branch = _find(branches, _value.branch);
      final semesters = branch == null ? <HierarchyItem>[]
          : await widget.repo.getSemesters(branch.id);
      if (!_current(generation)) return;
      setState(() => _semesters = semesters);
    } catch (_) {
      if (_current(generation)) setState(() => _failed = true);
    } finally {
      if (_current(generation)) setState(() => _loading = false);
    }
  }

  void _change(UserProfileData value) {
    setState(() => _value = value);
    widget.onChanged(value);
  }

  Future<void> _university(String name) async {
    if (name == _value.university) return;
    final generation = ++_generation;
    _branches = const [];
    _semesters = const [];
    _loading = true;
    _failed = false;
    _change(_value.copyWith(university: name, branch: '', semester: ''));
    try {
      final university = _find(_universities, name);
      if (university == null) return;
      final branches = await widget.repo.getBranches(university.id);
      if (_current(generation)) setState(() => _branches = branches);
    } catch (_) {
      if (_current(generation)) setState(() => _failed = true);
    } finally {
      if (_current(generation)) setState(() => _loading = false);
    }
  }

  Future<void> _branch(String name) async {
    if (name == _value.branch) return;
    final generation = ++_generation;
    _semesters = const [];
    _loading = true;
    _failed = false;
    _change(_value.copyWith(branch: name, semester: ''));
    try {
      final branch = _find(_branches, name);
      if (branch == null) return;
      final semesters = await widget.repo.getSemesters(branch.id);
      if (_current(generation)) setState(() => _semesters = semesters);
    } catch (_) {
      if (_current(generation)) setState(() => _failed = true);
    } finally {
      if (_current(generation)) setState(() => _loading = false);
    }
  }

  List<SelectOption<String>> _options(List<HierarchyItem> items) => [
    for (final item in items) SelectOption(value: item.name, label: item.name),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        AppSelectGroup(children: [
          AppSelectRow<String>(
            label: 'University',
            value: _value.university.isEmpty ? null : _value.university,
            placeholder: _value.university.isEmpty ? 'Select university' : _value.university,
            options: _options(_universities),
            onChanged: _university,
          ),
          AppSelectRow<String>(
            label: 'Branch',
            value: _value.branch.isEmpty ? null : _value.branch,
            placeholder: _value.branch.isEmpty ? 'Select branch' : _value.branch,
            options: _options(_branches),
            onChanged: _branch,
          ),
          AppSelectRow<String>(
            label: 'Semester',
            value: _value.semester.isEmpty ? null : _value.semester,
            placeholder: _value.semester.isEmpty ? 'Select semester' : _value.semester,
            options: _options(_semesters),
            onChanged: (name) => _change(_value.copyWith(semester: name)),
          ),
        ]),
        // Reserve a fixed status slot so selectors do not jump during loading.
        SizedBox(height: 6, child: _loading ? const AppLinearProgress(value: null) : null),
        if (_failed)
          TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh),
            label: const Text('Could not load courses. Retry')),
      ],
    );
  }
}
