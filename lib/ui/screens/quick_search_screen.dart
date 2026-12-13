import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/note_tile.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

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

  String _kindFilter = 'all'; // 'all' | 'notes' | 'pyq'
  String _search = '';
  bool _loadingHierarchy = true;
  bool _loadingNotes = false;

  @override
  void initState() {
    super.initState();
    _loadUniversities();
  }

  Future<void> _loadUniversities({bool refresh = false}) async {
    setState(() => _loadingHierarchy = true);
    try {
      final list = await widget.repo.getUniversities(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _universities = list;
        _universityId = list.isNotEmpty ? list.first.id : null;
      });
      if (_universityId != null) {
        await _selectUniversity(_universityId!, refresh: refresh);
      }
    } finally {
      if (mounted) setState(() => _loadingHierarchy = false);
    }
  }

  Future<void> _selectUniversity(String id, {bool refresh = false}) async {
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
    final list = await widget.repo.getBranches(id, refresh: refresh);
    if (!mounted) return;
    setState(() {
      _branches = list;
      _branchId = list.isNotEmpty ? list.first.id : null;
    });
    if (_branchId != null) {
      await _selectBranch(_branchId!, refresh: refresh);
    }
  }

  Future<void> _selectBranch(String id, {bool refresh = false}) async {
    setState(() {
      _branchId = id;
      _semesters = const [];
      _subjects = const [];
      _notes = const [];
      _semesterId = null;
      _subjectId = null;
    });
    final list = await widget.repo.getSemesters(id, refresh: refresh);
    if (!mounted) return;
    setState(() {
      _semesters = list;
      _semesterId = list.isNotEmpty ? list.first.id : null;
    });
    if (_semesterId != null) {
      await _selectSemester(_semesterId!, refresh: refresh);
    }
  }

  Future<void> _selectSemester(String id, {bool refresh = false}) async {
    setState(() {
      _semesterId = id;
      _subjects = const [];
      _notes = const [];
      _subjectId = null;
    });
    final list = await widget.repo.getSubjects(id, refresh: refresh);
    if (!mounted) return;
    setState(() {
      _subjects = list;
      _subjectId = list.isNotEmpty ? list.first.id : null;
    });
    if (_subjectId != null) {
      await _selectSubject(_subjectId!, refresh: refresh);
    }
  }

  Future<void> _selectSubject(String id, {bool refresh = false}) async {
    setState(() {
      _subjectId = id;
      _loadingNotes = true;
    });
    try {
      final list = await widget.repo.getNotesBySubject(id, refresh: refresh);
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
    final filteredNotes = _notes.where((n) {
      if (_kindFilter == 'notes' && n.isPyq) return false;
      if (_kindFilter == 'pyq' && !n.isPyq) return false;
      if (q.isNotEmpty && !n.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    return PageBody(
      title: 'Quick Search',
      subtitle: 'Find BEU notes and PYQs by University, Branch, Semester, and Subject.',
      children: [
        SectionCard(
          icon: Icons.school_outlined,
          title: 'Course Selection',
          children: [
            if (_loadingHierarchy && _universities.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              )
            else ...[
              DropdownButtonFormField<String>(
                value: _universityId,
                decoration: const InputDecoration(labelText: 'University'),
                items: _universities
                    .map((u) => DropdownMenuItem(value: u.id, child: Text(u.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _selectUniversity(v);
                },
              ),
              DropdownButtonFormField<String>(
                value: _branchId,
                decoration: const InputDecoration(labelText: 'Branch'),
                items: _branches
                    .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _selectBranch(v);
                },
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _semesterId,
                      decoration: const InputDecoration(labelText: 'Semester'),
                      items: _semesters
                          .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) _selectSemester(v);
                      },
                    ),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _subjectId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Subject'),
                      items: _subjects
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(s.name, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) _selectSubject(v);
                      },
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => _loadUniversities(refresh: true),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh'),
                ),
              ),
            ],
          ],
        ),
        SectionCard(
          icon: Icons.menu_book_outlined,
          title: 'Results (${filteredNotes.length})',
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('All')),
                ButtonSegment(value: 'notes', label: Text('Notes')),
                ButtonSegment(value: 'pyq', label: Text('PYQs')),
              ],
              selected: {_kindFilter},
              onSelectionChanged: (s) => setState(() => _kindFilter = s.first),
            ),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Filter by title...',
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            if (_loadingNotes)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (filteredNotes.isEmpty)
              const EmptyState(
                Icons.description_outlined,
                'No PDFs found for this filter.',
              )
            else
              Column(
                children: filteredNotes.map((note) {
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
                }).toList(),
              ),
          ],
        ),
      ],
    );
  }
}
