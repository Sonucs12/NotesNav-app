import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_select.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/note_tile.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';

class QuickSearchScreen extends StatefulWidget {
  const QuickSearchScreen({
    super.key,
    required this.repo,
    required this.purchasedIds,
    required this.offlineIds,
    required this.onOpenNote,
    required this.onToggleOffline,
  });

  final NotesRepository repo;
  final Set<String> purchasedIds;
  final Set<String> offlineIds;
  final void Function(PdfNote note) onOpenNote;
  final void Function(PdfNote note) onToggleOffline;

  @override
  State<QuickSearchScreen> createState() => _QuickSearchScreenState();
}

class _QuickSearchScreenState extends State<QuickSearchScreen> {
  List<HierarchyItem> _universities = const [];
  List<HierarchyItem> _branches = const [];
  List<HierarchyItem> _semesters = const [];
  List<HierarchyItem> _subjects = const [];
  List<PdfNote> _notes = const [];

  String? _universityId;
  String? _branchId;
  String? _semesterId;
  String? _subjectId;

  String _kindFilter = 'notes'; // 'notes' | 'pyq'
  String _search = '';
  bool _loadingHierarchy = true;
  bool _loadingNotes = false;

  @override
  void initState() {
    super.initState();
    _loadUniversities();
  }

  Future<void> _loadUniversities() async {
    setState(() => _loadingHierarchy = true);
    try {
      final list = await widget.repo.getUniversities();
      if (!mounted) return;
      setState(() {
        _universities = list;
        _universityId = list.isNotEmpty ? list.first.id : null;
      });
      if (_universityId != null) {
        await _selectUniversity(_universityId!);
      }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load courses. Try again.');
    } finally {
      if (mounted) setState(() => _loadingHierarchy = false);
    }
  }

  Future<void> _selectUniversity(String id) async {
    setState(() {
      _universityId = id;
      _branches = const [];
      _semesters = const [];
      _subjects = const [];
      _notes = const [];
      _branchId = null;
      _semesterId = null;
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getBranches(id);
    if (!mounted) return;
    setState(() {
      _branches = list;
      _branchId = list.isNotEmpty ? list.first.id : null;
    });
    if (_branchId != null) {
      await _selectBranch(_branchId!);
    }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load branches. Try again.');
    }
  }

  Future<void> _selectBranch(String id) async {
    setState(() {
      _branchId = id;
      _semesters = const [];
      _subjects = const [];
      _notes = const [];
      _semesterId = null;
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getSemesters(id);
    if (!mounted) return;
    setState(() {
      _semesters = list;
      _semesterId = list.isNotEmpty ? list.first.id : null;
    });
    if (_semesterId != null) {
      await _selectSemester(_semesterId!);
    }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load semesters. Try again.');
    }
  }

  Future<void> _selectSemester(String id) async {
    setState(() {
      _semesterId = id;
      _subjects = const [];
      _notes = const [];
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getSubjects(id);
    if (!mounted) return;
    setState(() {
      _subjects = list;
      _subjectId = list.isNotEmpty ? list.first.id : null;
    });
    if (_subjectId != null) {
      await _selectSubject(_subjectId!);
    }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load subjects. Try again.');
    }
  }

  Future<void> _selectSubject(String id) async {
    setState(() {
      _subjectId = id;
      _loadingNotes = true;
    });
    try {
      final list = await widget.repo.getNotesBySubject(id);
      if (mounted) setState(() => _notes = list);
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load notes. Try again.');
    } finally {
      if (mounted) setState(() => _loadingNotes = false);
    }
  }

  bool _isUnlocked(PdfNote note) {
    if (!note.isPremium) return true;
    if (widget.purchasedIds.contains(note.id)) return true;
    if (note.originalPdfId != null &&
        widget.purchasedIds.contains(note.originalPdfId)) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final notesList = _notes.where((n) => !n.isPyq).toList();
    final pyqsList = _notes.where((n) => n.isPyq).toList();
    final activeList = _kindFilter == 'pyq' ? pyqsList : notesList;
    final filteredNotes = activeList
        .where((n) => q.isEmpty || n.title.toLowerCase().contains(q))
        .toList();

    final selectedSubject =
        _subjects.where((s) => s.id == _subjectId).firstOrNull;

    return PageBody(
      title: 'Quick Search',
      subtitle: 'Browse notes and PYQs quickly.',
      children: [
        if (_loadingHierarchy && _universities.isEmpty)
          const SkeletonCourseForm()
        else ...[
          AppSelectGroup(
            children: [
              AppSelectRow<String>(
                label: 'University',
                value: _universityId,
                placeholder: 'Select university',
                options: _universities
                    .map((u) => SelectOption(value: u.id, label: u.name))
                    .toList(),
                onChanged: _selectUniversity,
              ),
              AppSelectRow<String>(
                label: 'Branch',
                value: _branchId,
                placeholder: 'Select branch',
                options: _branches
                    .map((b) => SelectOption(value: b.id, label: b.name))
                    .toList(),
                onChanged: _selectBranch,
              ),
              AppSelectRow<String>(
                label: 'Semester',
                value: _semesterId,
                placeholder: 'Select semester',
                options: _semesters
                    .map((s) => SelectOption(value: s.id, label: s.name))
                    .toList(),
                onChanged: _selectSemester,
              ),
              AppSelectRow<String>(
                label: 'Subject',
                value: _subjectId,
                placeholder: 'Select subject',
                options: _subjects
                    .map((s) => SelectOption(value: s.id, label: s.name))
                    .toList(),
                onChanged: _selectSubject,
              ),
            ],
          ),
        ],
        SectionCard(
          icon: Icons.menu_book_outlined,
          title: selectedSubject?.name ?? 'Results',
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'notes', label: Text('Notes (${notesList.length})')),
                ButtonSegment(value: 'pyq', label: Text('PYQs (${pyqsList.length})')),
              ],
              selected: {_kindFilter},
              showSelectedIcon: false,
              onSelectionChanged: (value) => setState(() => _kindFilter = value.first),
            ),
            AppSearchField(
              hintText: 'Filter by title...',
              onChanged: (v) => setState(() => _search = v),
            ),
            if (_loadingNotes)
              const SkeletonSectionList()
            else if (filteredNotes.isEmpty)
              const EmptyState(
                Icons.description_outlined,
                'No PDFs found for this filter.',
              )
            else
              SectionCardRows(
                children: filteredNotes.map(_buildTile).toList(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTile(PdfNote note) {
    final unlocked = _isUnlocked(note);
    final saved = widget.offlineIds.contains(note.id);
    return NoteTile(
      note: note,
      isUnlocked: unlocked,
      isSavedOffline: saved,
      onTap: () => widget.onOpenNote(note),
      onSaveOffline: () => widget.onToggleOffline(note),
      onLongPress: () => showNoteOptionsSheet(
        context: context,
        note: note,
        isUnlocked: unlocked,
        isSavedOffline: saved,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note),
      ),
    );
  }
}
