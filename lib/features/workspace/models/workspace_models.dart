import '../../../models/note_models.dart';
import '../../../services/web_resource_search.dart';

String workspaceName(String value) => value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

class WorkspaceProfile {
  const WorkspaceProfile({required this.university, required this.course,
    required this.branch, required this.semester, required this.subjects,
    this.semesterId = ''});
  final String university, course, branch, semester, semesterId;
  final List<HierarchyItem> subjects;
  String get preference => '$university $course $branch $semester'.trim();
  String get identity => [university, course, branch, semester].map(workspaceName).join('|');
  Map<String, dynamic> toJson() => {'university': university, 'course': course,
    'branch': branch, 'semester': semester, 'semesterId': semesterId,
    'subjects': subjects.map((s) => s.toJson()).toList()};
  factory WorkspaceProfile.fromJson(Map<String, dynamic> j) => WorkspaceProfile(
    university: j['university'] as String, course: j['course'] as String,
    branch: j['branch'] as String, semester: j['semester'] as String,
    semesterId: j['semesterId'] as String? ?? '',
    subjects: List.unmodifiable((j['subjects'] as List).map((s) =>
      HierarchyItem.fromJson(Map<String, dynamic>.from(s as Map)))));
}

enum WorkspaceCategory { syllabus, notes, pyqs, books }

class WorkspaceResource {
  WorkspaceResource.catalog(PdfNote value)
    : note = value, web = null, category = value.isPyq ? WorkspaceCategory.pyqs : WorkspaceCategory.notes;
  const WorkspaceResource.external(WebResource value, this.category)
    : note = null, web = value;
  final PdfNote? note;
  final WebResource? web;
  final WorkspaceCategory category;
  String get title => note?.title ?? web!.title;
  String get source => note != null ? 'NotesNav' : web!.sourceLabel;
  String get key => note != null ? 'catalog:${note!.id}' : web!.identity;
  String? get url => note?.resolvedPdfUrl ?? web?.url;
  String get identity {
    final u = Uri.tryParse(url ?? '');
    if (u != null && const {'drive.google.com', 'drive.usercontent.google.com'}.contains(u.host)) {
      final id = u.queryParameters['id'] ?? RegExp(r'/d/([A-Za-z0-9_-]+)').firstMatch(u.path)?.group(1);
      if (id != null) return 'drive:$id';
    }
    return u != null && u.hasAuthority ? u.removeFragment().toString() : key;
  }
}

class SyllabusUnit {
  const SyllabusUnit(this.title, {this.completed = false});
  final String title;
  final bool completed;
  Map<String, dynamic> toJson() => {'title': title, 'completed': completed};
  factory SyllabusUnit.fromJson(Map<String, dynamic> j) =>
    SyllabusUnit(j['title'] as String, completed: j['completed'] == true);
}

/// Catalog rows win over matching public URLs, preserving the existing access gate.
List<WorkspaceResource> mergeWorkspaceResources(Iterable<WorkspaceResource> rows) {
  final sorted = rows.toList()..sort((a,b) => (a.note == null ? 1 : 0).compareTo(b.note == null ? 1 : 0));
  final seen = <String>{};
  return List.unmodifiable(sorted.where((r) => seen.add(r.identity)));
}
