import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../../services/web_resource_search.dart';
import '../../../services/web_search_worker.dart';
import '../models/workspace_models.dart';

class WorkspaceRepository {
  WorkspaceRepository(this.notes);
  final NotesRepository notes;
  final web = WebResourceService.instance;
  final _worker = WebSearchWorker();

  Future<WorkspaceProfile?> resolve(UserProfileData profile, {String course = ''}) async {
    if ([profile.university, profile.branch, profile.semester].any((s) => s.trim().isEmpty)) return null;
    HierarchyItem? match(List<HierarchyItem> rows, String name) =>
      rows.where((r) => workspaceName(r.name) == workspaceName(name)).firstOrNull;
    final u = match(await notes.getUniversities(), profile.university);
    if (u == null) return null;
    final b = match(await notes.getBranches(u.id), profile.branch);
    if (b == null) return null;
    final s = match(await notes.getSemesters(b.id), profile.semester);
    if (s == null) return null;
    final subjects = await notes.getSubjects(s.id);
    if (subjects.isEmpty) return null;
    return WorkspaceProfile(university: u.name, course: course, branch: b.name,
      semester: s.name, semesterId: s.id, subjects: List.unmodifiable(subjects));
  }

  Future<List<PdfNote>> catalog(WorkspaceProfile profile) =>
    profile.semesterId.isEmpty ? Future.value(const <PdfNote>[]) :
    notes.getCourseNotesAndPyqs(profile.semesterId, profile.subjects.map((s) => s.id).toList());

  Future<List<WorkspaceResource>> indexed(WebResourceIndex index,
    WorkspaceProfile profile, HierarchyItem subject, Map<String, WebResource> overlay) async {
    final ranked = await _worker.rank(index, overlay, subject.name, profile.preference);
    return [
      for (final pair in const [(WebFilter.notes, WorkspaceCategory.notes),
        (WebFilter.pyq, WorkspaceCategory.pyqs), (WebFilter.book, WorkspaceCategory.books),
        (WebFilter.syllabus, WorkspaceCategory.syllabus)])
        for (final row in (ranked.tabs[pair.$1]?.matches ?? const <WebResource>[])
          .where((r) => pair.$2 != WorkspaceCategory.books || r.verifiedBook)
          .where((r) => pair.$2 != WorkspaceCategory.syllabus || r.official).take(30))
          WorkspaceResource.external(row, pair.$2),
    ];
  }

  /// Existing web service handles persistence and throttling. One query at a time
  /// avoids multiple crawlers competing for network and isolate resources.
  Stream<List<WebResource>> discover(WorkspaceProfile p, HierarchyItem subject) async* {
    final query = '${p.preference} ${subject.name}';
    if (await web.liveRefreshDue(query, WebFilter.all)) {
      yield* web.liveSearchBatches(query, WebFilter.all);
    }
  }
  void dispose() => _worker.dispose();
}
