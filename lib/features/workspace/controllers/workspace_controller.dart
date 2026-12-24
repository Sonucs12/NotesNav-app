import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../models/note_models.dart';
import '../../../services/web_resource_search.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_store.dart';
import '../models/workspace_models.dart';

class WorkspaceSubjectState {
  WorkspaceSubjectState(this.subject);
  final HierarchyItem subject;
  final resources = ValueNotifier<List<WorkspaceResource>>(const []);
  final units = ValueNotifier<List<SyllabusUnit>>(const []);
  final busy = ValueNotifier<bool>(true);
  List<WorkspaceResource> catalog = const [];
  bool saving = false;
  void update(List<WorkspaceResource> external) {
    final next = mergeWorkspaceResources([...catalog, ...external]);
    if (listEquals(resources.value.map((r) => (r.key,r.title,r.category,r.source)).toList(),
        next.map((r) => (r.key,r.title,r.category,r.source)).toList())) return;
    resources.value = next;
  }
  void dispose() { resources.dispose(); units.dispose(); busy.dispose(); }
}

class WorkspaceController {
  WorkspaceController(this.repository, this.store);
  final WorkspaceRepository repository;
  final WorkspaceStore store;
  final subjects = <String, WorkspaceSubjectState>{};
  final status = ValueNotifier<String>('Reading academic profile…');
  final profile = ValueNotifier<WorkspaceProfile?>(null);
  final progress = ValueNotifier<double>(0);
  bool _closed = false, _running = false;
  bool get running => _running;

  Future<WorkspaceProfile?> initial(UserProfileData user) async {
    final saved = await store.loadProfile();
    if (_closed) return null;
    if (saved != null) return saved;
    try { return await repository.resolve(user); }
    catch (_) { return null; }
  }

  Future<void> start(WorkspaceProfile p) async {
    if (_closed || _running) return;
    _running = true;
    try {
      await store.saveProfile(p);
      if (_closed) return;
      for (final s in p.subjects) {
        final state = subjects.putIfAbsent(s.id, () => WorkspaceSubjectState(s));
        final units = await store.loadUnits(p,s.id);
        if (_closed) return;
        state.units.value = units;
      }
      profile.value = p;
      await _collect(p);
    } catch (_) {
      if (!_closed) status.value = 'Could not build collection. Retry.';
    } finally { _running = false; }
  }

  Future<void> refresh() async {
    final p = profile.value;
    if (_closed || _running || p == null) return;
    _running = true;
    try { await _collect(p); }
    finally { _running = false; }
  }

  Future<void> _collect(WorkspaceProfile p) async {
    var failed = false;
    progress.value = 0;
    status.value = 'Collecting NotesNav notes and PYQs…';
    for (final s in subjects.values) { s.busy.value = true; }
    try {
      final rows = await repository.catalog(p);
      if (_closed) return;
      final grouped = <String,List<WorkspaceResource>>{};
      for (final row in rows) {
        final subjectId = row.subjectId;
        if (subjectId == null || subjectId.isEmpty) continue;
        (grouped[subjectId] ??= []).add(WorkspaceResource.catalog(row));
      }
      for (final s in subjects.values) {
        s.catalog = grouped[s.subject.id] ?? const [];
        s.update(s.resources.value.where((r) => r.web != null).toList());
      }
    } catch (_) { failed = true; }
    if (_closed) return;
    status.value = 'Searching the existing resource index…';
    WebResourceIndex? index;
    try { index = await repository.web.load(); }
    catch (_) { failed = true; }
    if (_closed) return;
    var done = 0;
    final total = p.subjects.length;
    for (final subject in p.subjects) {
      if (_closed) return;
      final state = subjects[subject.id]!;
      try {
        if (index != null) {
          final rows = await repository.indexed(index,p,subject,const {});
          if (_closed) return;
          state.update(rows);
        }
      } catch (_) { failed = true; }
      if (_closed) return;
      progress.value = ++done / (total * 2);
      state.busy.value = false;
    }
    done = 0;
    for (final subject in p.subjects) {
      if (_closed) return;
      status.value = 'Discovering web resources · ${subject.name}';
      final state = subjects[subject.id]!;
      final overlay = <String, WebResource>{};
      try {
        await for (final batch in repository.discover(p,subject).timeout(const Duration(seconds: 45))) {
          if (_closed) return;
          for (final row in batch) { overlay[row.url] = row; }
        }
        if (_closed) return;
        if (overlay.isNotEmpty && index != null) {
          final rows = await repository.indexed(index,p,subject,overlay);
          if (_closed) return;
          state.update(rows);
        }
      } catch (_) { failed = true; }
      if (_closed) return;
      progress.value = (total + ++done) / (total * 2);
    }
    status.value = failed ? 'Collection available · Some sources unavailable' : 'Collection updated';
  }

  Future<void> saveUnits(WorkspaceSubjectState state, List<SyllabusUnit> next) async {
    final p = profile.value;
    if (_closed || p == null || state.saving) return;
    state.saving = true;
    try {
      await store.saveUnits(p,state.subject.id,next);
      if (!_closed) state.units.value = List.unmodifiable(next);
    } finally { state.saving = false; }
  }

  void dispose() {
    _closed = true;
    repository.dispose();
    for (final s in subjects.values) { s.dispose(); }
    profile.dispose(); status.dispose(); progress.dispose();
  }
}
