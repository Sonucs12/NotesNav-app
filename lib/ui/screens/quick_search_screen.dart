import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_select.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/note_tile.dart';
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
    final list = await widget.repo.getBranches(id);
    if (!mounted) return;
    setState(() {
      _branches = list;
      _branchId = list.isNotEmpty ? list.first.id : null;
    });
    if (_branchId != null) {
      await _selectBranch(_branchId!);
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
    final list = await widget.repo.getSemesters(id);
    if (!mounted) return;
    setState(() {
      _semesters = list;
      _semesterId = list.isNotEmpty ? list.first.id : null;
    });
    if (_semesterId != null) {
      await _selectSemester(_semesterId!);
    }
  }

  Future<void> _selectSemester(String id) async {
    setState(() {
      _semesterId = id;
      _subjects = const [];
      _notes = const [];
      _subjectId = null;
    });
    final list = await widget.repo.getSubjects(id);
    if (!mounted) return;
    setState(() {
      _subjects = list;
      _subjectId = list.isNotEmpty ? list.first.id : null;
    });
    if (_subjectId != null) {
      await _selectSubject(_subjectId!);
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
    final colors = Theme.of(context).colorScheme;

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
            Row(
              spacing: 16,
              children: [
                _ResultTab(
                  label: 'Notes',
                  count: notesList.length,
                  selected: _kindFilter == 'notes',
                  onTap: () => setState(() => _kindFilter = 'notes'),
                ),
                _ResultTab(
                  label: 'PYQs',
                  count: pyqsList.length,
                  selected: _kindFilter == 'pyq',
                  onTap: () => setState(() => _kindFilter = 'pyq'),
                ),
              ],
            ),
            Divider(height: 1, color: colors.outlineVariant),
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
              Column(
                children: [
                  for (var i = 0; i < filteredNotes.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: colors.outlineVariant),
                    _buildTile(filteredNotes[i]),
                  ],
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTile(PdfNote note) {
    final unlocked = _isUnlocked(note);
    final saved = widget.offlineIds.contains(note.id);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onLongPress: () => showNoteOptionsSheet(
        context: context,
        note: note,
        isUnlocked: unlocked,
        isSavedOffline: saved,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note),
      ),
      child: NoteTile(
        note: note,
        isUnlocked: unlocked,
        isSavedOffline: saved,
        onTap: () => widget.onOpenNote(note),
        onSaveOffline: () => widget.onToggleOffline(note),
      ),
    );
  }
}

class _ResultTab extends StatelessWidget {
  const _ResultTab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? colors.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          spacing: 6,
          children: [
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? colors.onSurface : colors.onSurfaceVariant,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
