import 'dart:convert';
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
  String _search = '';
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
        _search = '';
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
      await for (final notes in widget.repo.watchCourseNotesAndPyqs(
        sem.id, subjects.map((s) => s.id).toList(),
        isActive: () => _isCurrent(generation),
      )) {
        if (!_isCurrent(generation)) return;
        final next = notes.map((note) => PdfNote.fromJson({
            ...note.toJson(),
            'subjectName': subjects.where((s) => s.id == note.subjectId).firstOrNull?.name ?? note.subjectName,
            'semesterId': sem.id,
            'semesterName': sem.name,
        })).toList();
        if (!_loading && !_courseNotFound &&
            jsonEncode(_subjects.map((s) => s.toJson()).toList()) == jsonEncode(subjects.map((s) => s.toJson()).toList()) &&
            jsonEncode(_items.map((n) => n.toJson()).toList()) == jsonEncode(next.map((n) => n.toJson()).toList())) continue;
        setState(() { _subjects = subjects; _items = next; _loading = false; _courseNotFound = false; });
      }
    } catch (e) {
      if (_isCurrent(generation)) showError(context, e, fallback: 'Could not load course notes. Try again.');
    } finally {
      if (_isCurrent(generation) && _loading) setState(() => _loading = false);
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

  @override
  Widget build(BuildContext context) {
    final query = _search.trim().toLowerCase();
    final grouped = <({HierarchyItem subject, List<PdfNote> notes, List<PdfNote> pyqs})>[];
    for (final s in _subjects) {
      final subjItems = _items.where((n) => n.subjectId == s.id).toList();
      if (subjItems.isEmpty) continue;
      final subjectMatch = query.isEmpty || s.name.toLowerCase().contains(query);
      final filtered = subjectMatch
          ? subjItems
          : subjItems.where((n) => n.title.toLowerCase().contains(query)).toList();
      if (filtered.isEmpty) continue;
      grouped.add((
        subject: s,
        notes: orderPdfNotes(filtered.where((n) => !n.isPyq)),
        pyqs: orderPdfNotes(filtered.where((n) => n.isPyq)),
      ));
    }

    final hasCourse = widget.userEmail != null && _profileComplete;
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
                notes: group.notes,
                pyqs: group.pyqs,
                buildRow: (n) => _buildNoteRow(context, n),
              ),
            ),
        ],
    ];
    return PageBody(
      title: 'Course Material',
      children: [
        if (hasCourse)
          AppSearchField(
            key: ValueKey(_lastCourseKey),
            hintText: 'Filter by subject or note title...',
            onChanged: (v) => setState(() => _search = v),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: UiSpacing.courseResultsGap,
            children: [
              CourseSelectionRow(profile: widget.profile,
                isSignedIn: widget.userEmail != null,
                onLoginTap: widget.onOpenLogin, onChangeTap: _openCourseEditor),
              results.first,
            ],
          ),
          ...results.skip(1),
      ],
    );
  }

  Widget _buildNoteRow(BuildContext context, PdfNote note) {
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

class _SubjectCourseCard extends StatefulWidget {
  const _SubjectCourseCard({
    super.key,
    required this.subjectName,
    required this.notes,
    required this.pyqs,
    required this.buildRow,
  });

  final String subjectName;
  final List<PdfNote> notes;
  final List<PdfNote> pyqs;
  final Widget Function(PdfNote note) buildRow;

  @override
  State<_SubjectCourseCard> createState() => _SubjectCourseCardState();
}

class _SubjectCourseCardState extends State<_SubjectCourseCard> {
  late String _tab =
      widget.notes.isNotEmpty || widget.pyqs.isEmpty ? 'notes' : 'pyq';

  @override
  Widget build(BuildContext context) {
    final active = _tab == 'pyq' ? widget.pyqs : widget.notes;
    return SectionCard(
      icon: Icons.book_outlined,
      title: widget.subjectName,
      trailing: YoutubeSubjectButton(subject: widget.subjectName),
      children: [
        NotesPyqTabs(
          selected: _tab,
          notesCount: widget.notes.length,
          pyqsCount: widget.pyqs.length,
          onChanged: (value) => setState(() => _tab = value),
        ),
        if (active.isEmpty)
          EmptyState(
            Icons.description_outlined,
            _tab == 'pyq'
                ? 'No PYQs found for this subject.'
                : 'No notes found for this subject.',
          )
        else
          SectionCardRows(children: active.map(widget.buildRow).toList()),
      ],
    );
  }
}
