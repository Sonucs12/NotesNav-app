import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../core/utils/pdf_order.dart';
import '../../services/notes_repository.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_select.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/youtube_lecture_action.dart';
import '../widgets/note_tile.dart';
import '../widgets/notes_pyq_tabs.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui_spacing.dart';

class QuickSearchScreen extends StatefulWidget {
  const QuickSearchScreen({
    super.key,
    required this.repo,
    required this.purchasedIds,
    required this.offlineIds,
    required this.onOpenNote,
    required this.onToggleOffline,
    this.active = true,
    this.offlineService,
  });

  final NotesRepository repo;
  final bool active;
  final OfflinePdfService? offlineService;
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

  final _kindFilter = ValueNotifier('notes');
  final _search = ValueNotifier('');
  int _generation = 0;

  @override
  void dispose() {
    _kindFilter.dispose();
    _search.dispose();
    super.dispose();
  }
  bool _loadingHierarchy = true;
  bool _loadingNotes = false;

  @override
  void initState() {
    super.initState();
    _loadUniversities();
  }

  @override
  void didUpdateWidget(covariant QuickSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final subjectId = _subjectId;
    if (widget.active && !oldWidget.active && subjectId != null) {
      _selectSubject(subjectId, revalidate: true);
    }
  }

  Future<void> _loadUniversities() async {
    setState(() => _loadingHierarchy = true);
    try {
      final list = await widget.repo.getUniversities();
      if (!mounted) return;
      setState(() => _universities = list);
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not load courses. Try again.');
    } finally {
      if (mounted) setState(() => _loadingHierarchy = false);
    }
  }

  Future<void> _selectUniversity(String id) async {
    if (_universityId == id) return;
    final generation = ++_generation;
    setState(() {
      _universityId = id;
      _branches = const [];
      _semesters = const [];
      _subjects = const [];
      _notes = const [];
      _loadingNotes = false;
      _branchId = null;
      _semesterId = null;
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getBranches(id);
      if (!mounted || generation != _generation) return;
      setState(() => _branches = list);
    } catch (e) {
      if (mounted && generation == _generation) showError(context, e, fallback: 'Could not load branches. Try again.');
    }
  }

  Future<void> _selectBranch(String id) async {
    if (_branchId == id) return;
    final generation = ++_generation;
    setState(() {
      _branchId = id;
      _semesters = const [];
      _subjects = const [];
      _notes = const [];
      _loadingNotes = false;
      _semesterId = null;
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getSemesters(id);
      if (!mounted || generation != _generation) return;
      setState(() => _semesters = list);
    } catch (e) {
      if (mounted && generation == _generation) showError(context, e, fallback: 'Could not load semesters. Try again.');
    }
  }

  Future<void> _selectSemester(String id) async {
    if (_semesterId == id) return;
    final generation = ++_generation;
    setState(() {
      _semesterId = id;
      _subjects = const [];
      _notes = const [];
      _loadingNotes = false;
      _subjectId = null;
    });
    try {
      final list = await widget.repo.getSubjects(id);
      if (!mounted || generation != _generation) return;
      setState(() => _subjects = list);
    } catch (e) {
      if (mounted && generation == _generation) showError(context, e, fallback: 'Could not load subjects. Try again.');
    }
  }

  Future<void> _selectSubject(String id, {bool revalidate = false}) async {
    if (_subjectId == id && !revalidate) return;
    final generation = ++_generation;
    if (!revalidate) {
      setState(() {
        _subjectId = id;
        _notes = const [];
        _loadingNotes = true;
      });
    }
    try {
      bool current() => mounted && generation == _generation && _subjectId == id;
      await for (final list in widget.repo.watchNotesBySubject(id, isActive: current)) {
        if (!current()) return;
        final next = list.map((note) => PdfNote.fromJson({
          ...note.toJson(),
          'subjectId': id,
          'subjectName': _subjects.where((s) => s.id == id).firstOrNull?.name ?? note.subjectName,
          'semesterId': _semesterId,
          'semesterName': _semesters.where((s) => s.id == _semesterId).firstOrNull?.name ?? note.semesterName,
        })).toList();
        if (!_loadingNotes && jsonEncode(_notes.map((n) => n.toJson()).toList()) ==
            jsonEncode(next.map((n) => n.toJson()).toList())) continue;
        setState(() { _notes = next; _loadingNotes = false; });
      }
    } catch (e) {
      if (mounted && generation == _generation) showError(context, e, fallback: 'Could not load notes. Try again.');
    } finally {
      if (mounted && generation == _generation && _loadingNotes) setState(() => _loadingNotes = false);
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
    final selectedSubject =
        _subjects.where((s) => s.id == _subjectId).firstOrNull;

    return SliverPageBody(
      title: 'Quick Search',
      slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.only(bottom: UiSpacing.courseResultsGap),
          child: _loadingHierarchy && _universities.isEmpty ? const SkeletonCourseForm() :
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
        )),
        if (_subjectId == null)
          const SliverToBoxAdapter(child: SectionCard(
            icon: Icons.menu_book_outlined,
            title: 'Results',
            children: [
              EmptyState(
                Icons.description_outlined,
                'Select a subject to see its notes and PYQs.',
              ),
            ],
          ))
        else
          _QuickResults(
            notes: _notes, loading: _loadingNotes, kind: _kindFilter,
            subject: selectedSubject?.name, search: _search, buildTile: _buildTile,
            field: AppSearchField(hintText: 'Filter by title...', initialText: _search.value,
              onChanged: (v) => _search.value = v),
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
        service: widget.offlineService,
        isUnlocked: unlocked,
        isSavedOffline: saved,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note),
      ),
    );
  }
}

class _QuickResults extends StatefulWidget {
  const _QuickResults({required this.notes, required this.loading,
    required this.kind, required this.search, required this.buildTile,
    required this.subject, required this.field});
  final String? subject;
  final Widget field;
  final List<PdfNote> notes;
  final bool loading;
  final ValueNotifier<String> kind;
  final ValueNotifier<String> search;
  final Widget Function(PdfNote) buildTile;

  @override
  State<_QuickResults> createState() => _QuickResultsState();
}

class _QuickResultsState extends State<_QuickResults> {
  late List<PdfNote> _notes;
  late List<PdfNote> _pyqs;
  late List<PdfNote> _filteredNotes;
  late List<PdfNote> _filteredPyqs;

  void _split() {
    _notes = orderPdfNotes(widget.notes.where((note) => !note.isPyq));
    _pyqs = orderPdfNotes(widget.notes.where((note) => note.isPyq));
    _filter();
  }
  void _filter() {
    final query = widget.search.value.trim().toLowerCase();
    List<PdfNote> matching(List<PdfNote> source) => query.isEmpty ? source :
      source.where((note) => note.title.toLowerCase().contains(query)).toList();
    _filteredNotes = matching(_notes);
    _filteredPyqs = matching(_pyqs);
  }
  Timer? _delay;
  void _searchChanged() {
    _delay?.cancel();
    if (widget.search.value.isEmpty) {
      setState(_filter);
    } else {
      _delay = Timer(const Duration(milliseconds: 160), () => setState(_filter));
    }
  }
  @override
  void initState() {
    super.initState();
    _split();
    widget.search.addListener(_searchChanged);
  }
  @override
  void didUpdateWidget(covariant _QuickResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.search != widget.search) {
      oldWidget.search.removeListener(_searchChanged);
      widget.search.addListener(_searchChanged);
    }
    if (!identical(oldWidget.notes, widget.notes)) {
      _split();
    } else if (oldWidget.search != widget.search) {
      _filter();
    }
  }
  @override
  void dispose() {
    _delay?.cancel();
    widget.search.removeListener(_searchChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: widget.kind,
    builder: (context, selected, _) {
      final list = selected == 'pyq' ? _filteredPyqs : _filteredNotes;
      return SliverSectionRows(
        header: SectionCard(
          icon: Icons.menu_book_outlined,
          title: widget.subject ?? 'Results',
          trailing: widget.subject == null ? null : YoutubeSubjectButton(subject: widget.subject!),
          children: [
            widget.field,
            NotesPyqTabs(selected: selected, notesCount: _filteredNotes.length,
              pyqsCount: _filteredPyqs.length, onChanged: (value) => widget.kind.value = value),
          ],
        ),
        empty: widget.loading ? const Padding(
          padding: EdgeInsets.symmetric(horizontal: UiSpacing.rowOuter),
          child: SkeletonSectionList(),
        ) : list.isEmpty ? const Padding(
          padding: EdgeInsets.symmetric(horizontal: UiSpacing.rowOuter),
          child: EmptyState(Icons.description_outlined, 'No PDFs found for this filter.'),
        ) : null,
        itemCount: list.length,
        itemBuilder: (_, i) => widget.buildTile(list[i]),
      );
    },
  );
}
