import 'dart:async';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../core/utils/pdf_order.dart';
import '../../services/notes_repository.dart';
import '../widgets/app_search_field.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/youtube_lecture_action.dart';
import '../widgets/note_tile.dart';
import '../widgets/notes_pyq_tabs.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/education_select_sheet.dart';
import '../widgets/course_selection_row.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui_spacing.dart';

class CourseNotesScreen extends StatefulWidget {
  const CourseNotesScreen({
    super.key,
    required this.userEmail,
    required this.profile,
    required this.repo,
    required this.purchasedIds,
    required this.offlineIds,
    required this.onSaveProfile,
    required this.onOpenLogin,
    required this.onOpenNote,
    required this.onToggleOffline,
    this.active = true,
    this.offlineService,
  });

  final String? userEmail;
  final UserProfileData profile;
  final NotesRepository repo;
  final bool active;
  final OfflinePdfService? offlineService;
  final Set<String> purchasedIds;
  final Set<String> offlineIds;
  final Future<void> Function(UserProfileData updated) onSaveProfile;
  final VoidCallback onOpenLogin;
  final void Function(PdfNote note) onOpenNote;
  final void Function(PdfNote note) onToggleOffline;

  @override
  State<CourseNotesScreen> createState() => _CourseNotesScreenState();
}

class _CourseNotesScreenState extends State<CourseNotesScreen> {
  bool _loading = false;
  bool _courseNotFound = false;
  List<HierarchyItem> _subjects = const [];
  List<PdfNote> _items = const [];
  final _search = ValueNotifier('');
  Timer? _delay;
  void _filter(String value) {
    _delay?.cancel();
    final query = value.trim().toLowerCase();
    if (query.isEmpty) {
      _filterTabs.clear();
      _search.value = '';
    } else {
      _delay = Timer(const Duration(milliseconds: 160), () => _search.value = query);
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _search.dispose();
    super.dispose();
  }
  final _preferredTabs = <String, String>{};
  final _filterTabs = <String, String>{};
  List<PdfNote>? _indexedItems;
  final _bySubject = <String, ({List<PdfNote> notes, List<PdfNote> pyqs})>{};

  void _indexNotes() {
    if (identical(_indexedItems, _items)) return;
    _indexedItems = _items;
    _bySubject.clear();
    for (final item in _items) {
      final id = item.subjectId;
      if (id == null) continue;
      final group = _bySubject.putIfAbsent(id, () => (notes: <PdfNote>[], pyqs: <PdfNote>[]));
      (item.isPyq ? group.pyqs : group.notes).add(item);
    }
    _bySubject.updateAll((_, group) =>
      (notes: orderPdfNotes(group.notes), pyqs: orderPdfNotes(group.pyqs)));
  }
  String _lastCourseKey = '';
  int _loadGeneration = 0;

  bool _isCurrent(int generation) => mounted && generation == _loadGeneration;

  @override
  void initState() {
    super.initState();
    _resolveAndLoad();
  }

  @override
  void didUpdateWidget(covariant CourseNotesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newKey = _courseKey(widget.userEmail, widget.profile);
    if (newKey != _lastCourseKey) {
      _resolveAndLoad();
    } else if (widget.active && !oldWidget.active) {
      _resolveAndLoad(keepVisible: true);
    }
  }

  static String _courseKey(String? email, UserProfileData p) =>
      '${email ?? ""}|${p.university}|${p.branch}|${p.semester}';

  static bool _sameRows<T>(List<T> a, List<T> b, Map<String, dynamic> Function(T) json) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i]) && !mapEquals(json(a[i]), json(b[i]))) return false;
    }
    return true;
  }

  static bool _sameName(String a, String b) =>
      a.trim().isNotEmpty &&
      b.trim().isNotEmpty &&
      a.trim().toLowerCase() == b.trim().toLowerCase();

  bool get _profileComplete =>
      widget.profile.university.trim().isNotEmpty &&
      widget.profile.branch.trim().isNotEmpty &&
      widget.profile.semester.trim().isNotEmpty;

  Future<void> _resolveAndLoad({bool keepVisible = false}) async {
    final generation = ++_loadGeneration;
    final profile = widget.profile;
    if (!keepVisible) {
      _preferredTabs.clear();
      _filterTabs.clear();
    }
    _lastCourseKey = _courseKey(widget.userEmail, profile);
    if (widget.userEmail == null || !_profileComplete) {
      setState(() {
        _loading = false;
        _courseNotFound = false;
        _subjects = const [];
        _items = const [];
      });
      return;
    }

    if (!keepVisible) {
      setState(() {
        _loading = true;
        _courseNotFound = false;
        _subjects = const [];
        _items = const [];
        _delay?.cancel();
        _search.value = '';
      });
    }

    try {
      final unis = await widget.repo.getUniversities();
      if (!_isCurrent(generation)) return;
      final uni = unis
          .where((u) => _sameName(u.name, profile.university))
          .firstOrNull;
      if (uni == null) {
        if (_isCurrent(generation)) setState(() {
          _courseNotFound = true; _subjects = const []; _items = const [];
        });
        return;
      }

      final branches = await widget.repo.getBranches(uni.id);
      if (!_isCurrent(generation)) return;
      final branch = branches
          .where((b) => _sameName(b.name, profile.branch))
          .firstOrNull;
      if (branch == null) {
        if (_isCurrent(generation)) setState(() {
          _courseNotFound = true; _subjects = const []; _items = const [];
        });
        return;
      }

      final sems = await widget.repo.getSemesters(branch.id);
      if (!_isCurrent(generation)) return;
      final sem = sems
          .where((s) => _sameName(s.name, profile.semester))
          .firstOrNull;
      if (sem == null) {
        if (_isCurrent(generation)) setState(() {
          _courseNotFound = true; _subjects = const []; _items = const [];
        });
        return;
      }

      final subjects = await widget.repo.getSubjects(sem.id);
      if (!_isCurrent(generation)) return;
      final names = {for (final subject in subjects) subject.id: subject.name};
      await for (final notes in widget.repo.watchCourseNotesAndPyqs(
        sem.id, subjects.map((s) => s.id).toList(),
        isActive: () => _isCurrent(generation),
      )) {
        if (!_isCurrent(generation)) return;
        final next = notes.map((note) => PdfNote.fromJson({
            ...note.toJson(),
            'subjectName': names[note.subjectId] ?? note.subjectName,
            'semesterId': sem.id,
            'semesterName': sem.name,
        })).toList();
        if (!_loading && !_courseNotFound &&
            _sameRows(_subjects, subjects, (s) => s.toJson()) &&
            _sameRows(_items, next, (n) => n.toJson())) continue;
        setState(() { _subjects = subjects; _items = next; _loading = false; _courseNotFound = false; });
      }
    } catch (e) {
      if (_isCurrent(generation)) showError(context, e, fallback: 'Could not load course notes. Try again.');
    } finally {
      if (_isCurrent(generation) && _loading) setState(() => _loading = false);
    }
  }

  /// Pull down: fetch the current versions, then re-run the normal load. Lists
  /// whose version is unchanged keep their cache; changed ones update in place.
  Future<void> _pullToRefresh() async {
    if (widget.userEmail == null || !_profileComplete) return;
    try {
      await widget.repo.refreshCatalog(_subjects.map((s) => s.id));
      await _resolveAndLoad(keepVisible: true);
    } catch (_) {
      // The cached list stays on screen if the check fails.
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

  Future<void> _openCourseEditor() async {
    if (widget.userEmail == null) {
      widget.onOpenLogin();
      return;
    }
    await showEducationSelectSheet(
      title: _profileComplete ? 'Change Course' : 'Personalize Course',
      context: context,
      initial: widget.profile,
      repo: widget.repo,
      onSave: widget.onSaveProfile,
    );
  }

  Widget _results(BuildContext context, String query) {
    final grouped = <({HierarchyItem subject, List<PdfNote> notes, List<PdfNote> pyqs})>[];
    _indexNotes();
    for (final s in _subjects) {
      final group = _bySubject[s.id];
      if (group == null) continue;
      final all = query.isEmpty || s.name.toLowerCase().contains(query);
      List<PdfNote> results(List<PdfNote> source) => all ? source :
        source.where((n) => n.title.toLowerCase().contains(query)).toList();
      final notes = results(group.notes);
      final pyqs = results(group.pyqs);
      if (notes.isNotEmpty || pyqs.isNotEmpty) {
        grouped.add((subject: s, notes: notes, pyqs: pyqs));
      }
    }

    final results = <Widget>[
        if (widget.userEmail == null)
          SectionCard(
            icon: Icons.login,
            title: 'Sign in to view Notes & PYQs',
            children: [
              const Text(
                'Your content is matched to your course, so an account is required.',
              ),
            ],
          )
        else if (!_profileComplete)
          SectionCard(
            icon: Icons.school_outlined,
            title: 'Set your education details',
            children: [
              const Text(
                'Add your university, branch, and semester to see Notes & PYQs for your course.',
              ),
            ],
          )
        else if (_courseNotFound)
          SectionCard(
            icon: Icons.error_outline,
            title: 'Course not found',
            children: [
              const Text(
                'Your university, branch, and semester could not be matched to the notes library. Please update your education details.',
              ),
              FilledButton.icon(
                onPressed: _openCourseEditor,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Change Course'),
              ),
            ],
          )
        else if (_loading && _items.isEmpty)
          const SectionCard(
            icon: Icons.menu_book_outlined,
            title: 'Loading course content...',
            children: [SkeletonSectionList(count: 5)],
          )
        else ...[
          if (grouped.isEmpty)
            const SectionCard(
              icon: Icons.menu_book_outlined,
              title: 'No course notes found',
              children: [
                EmptyState(
                  Icons.description_outlined,
                  'No Notes or PYQs matched your course filter yet.',
                ),
              ],
            )
          else
            ...grouped.map(
              (group) => _SubjectCourseCard(
                key: ValueKey(group.subject.id),
                subjectName: group.subject.name,
                preferred: _filterTabs[group.subject.id] ?? _preferredTabs[group.subject.id] ?? 'notes',
                filtered: query.isNotEmpty,
                onTab: (tab) {
                  final tabs = query.isEmpty ? _preferredTabs : _filterTabs;
                  tabs[group.subject.id] = tab;
                },
                notes: group.notes,
                pyqs: group.pyqs,
                buildRow: (n) => _buildNoteRow(context, n),
              ),
            ),
        ],
    ];
    return SliverMainAxisGroup(slivers: [
      for (var i = 0; i < results.length; i++)
        SliverPadding(key: results[i].key, padding: EdgeInsets.only(top: i == 0
            ? UiSpacing.courseResultsGap : UiSpacing.pageGap),
          sliver: results[i] is _SubjectCourseCard ? results[i] : SliverToBoxAdapter(child: results[i])),
    ]);
  }

  @override
  Widget build(BuildContext context) => SliverPageBody(
    title: 'Course Material',
    onRefresh: _pullToRefresh,
    slivers: [
      if (widget.userEmail != null && _profileComplete)
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.only(bottom: UiSpacing.pageGap),
          child: AppSearchField(key: ValueKey(_lastCourseKey),
            hintText: 'Filter by subject or note title...', onChanged: _filter))),
      SliverToBoxAdapter(child: CourseSelectionRow(profile: widget.profile,
        isSignedIn: widget.userEmail != null,
        onLoginTap: widget.onOpenLogin, onChangeTap: _openCourseEditor)),
      ValueListenableBuilder<String>(valueListenable: _search,
        builder: (context, query, _) => _results(context, query)),
    ],
  );

  Widget _buildNoteRow(BuildContext context, PdfNote note) {
    final unlocked = _isUnlocked(note);
    final saved = widget.offlineIds.contains(note.id);
    return NoteTile(
      key: ValueKey(note.id),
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

class _SubjectCourseCard extends StatefulWidget {
  const _SubjectCourseCard({
    super.key,
    required this.subjectName,
    required this.preferred, required this.filtered, required this.onTab,
    required this.notes,
    required this.pyqs,
    required this.buildRow,
  });

  final String subjectName, preferred;
  final bool filtered;
  final ValueChanged<String> onTab;
  final List<PdfNote> notes;
  final List<PdfNote> pyqs;
  final Widget Function(PdfNote note) buildRow;

  @override
  State<_SubjectCourseCard> createState() => _SubjectCourseCardState();
}

class _SubjectCourseCardState extends State<_SubjectCourseCard> {
  String? _manualTab;

  @override
  void didUpdateWidget(covariant _SubjectCourseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filtered != oldWidget.filtered) _manualTab = null;
  }

  @override
  Widget build(BuildContext context) {
    final preferred = _manualTab ?? widget.preferred;
    final tab = widget.notes.isEmpty ? 'pyq' : widget.pyqs.isEmpty ? 'notes' : preferred;
    final active = tab == 'pyq' ? widget.pyqs : widget.notes;
    return SliverSectionRows(
      itemCount: active.length,
      itemBuilder: (_, i) => widget.buildRow(active[i]),
      header: SectionCard(
      icon: Icons.book_outlined,
      title: widget.subjectName,
      trailing: YoutubeSubjectButton(subject: widget.subjectName),
      children: [
        NotesPyqTabs(
          selected: tab,
          notesCount: widget.notes.length,
          pyqsCount: widget.pyqs.length,
          onChanged: (value) {
            if ((value == 'notes' ? widget.notes : widget.pyqs).isEmpty) return;
            widget.onTab(value);
            setState(() => _manualTab = value);
          },
        ),
      ],
    ));
  }
}
