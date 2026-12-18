import '../../models/note_models.dart';

/// Ordering metadata is independent of storage, network and presentation.
class PdfOrderKey {
  const PdfOrderKey({required this.title, this.subjectName, this.subjectId,
    this.semester, this.university, this.isPyq = false});
  final String title;
  final String? subjectName, subjectId, semester, university;
  final bool isPyq;

  factory PdfOrderKey.fromNote(PdfNote note) => PdfOrderKey(
    title: note.title, subjectName: note.subjectName, subjectId: note.subjectId,
    semester: note.semesterName ?? note.semesterId, university: note.universityId,
    isPyq: note.isPyq,
  );
  factory PdfOrderKey.fromOffline(OfflineNoteMeta note) => PdfOrderKey(
    title: note.title, subjectName: note.subjectName, subjectId: note.subjectId,
    semester: note.semesterName ?? note.semesterId, isPyq: note.isPyq == true,
  );
}

final _unitPattern = RegExp(r'\bunit[\s._:–—-]*([0-9]+|[ivxlcdm]+)(?![a-z0-9])', caseSensitive: false);
final _partPattern = RegExp(r'\bpart[\s._:–—-]*([0-9]+|[ivxlcdm]+)(?![a-z0-9])', caseSensitive: false);
const _roman = ['','i','ii','iii','iv','v','vi','vii','viii','ix','x','xi','xii','xiii','xiv','xv','xvi','xvii','xviii','xix','xx'];
int? _number(RegExpMatch? match) {
  if (match == null) return null;
  final token = match.group(1)!.toLowerCase();
  final decimal = int.tryParse(token);
  if (decimal != null) return decimal > 0 ? decimal : null;
  final roman = _roman.indexOf(token);
  return roman > 0 ? roman : null;
}

String _normalize(String? value) => (value ?? '').trim().toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ');
String _semester(String? value) => _normalize(value)
    .replaceAll(RegExp(r'\bsemester\b|\bsem\b'), 'sem');

/// Keep subject/course groups contiguous, in order of first appearance.
/// Within each group, units and their parts are numerical; unnumbered
/// documents retain input order after the numbered ones. PYQs keep their
/// input order inside their own subject group. No mutations or API calls.
List<T> orderStudyPdfs<T>(Iterable<T> items, {required PdfOrderKey Function(T) keyOf}) {
  final groups = <(String, String, String, bool), List<({T item, int? unit, int? part, int index})>>{};
  var index = 0;
  for (final item in items) {
    final key = keyOf(item);
    final unitMatch = _unitPattern.firstMatch(key.title);
    final unit = key.isPyq ? null : _number(unitMatch);
    final part = unit == null ? null : _number(_partPattern.firstMatch(key.title.substring(unitMatch!.end)));
    final name = _normalize(key.subjectName);
    final id = _normalize(key.subjectId);
    // A title prefix is a conservative fallback only when no subject is known.
    // Unknown Unit 1 / Unit 2 files must not be grouped across courses.
    final prefix = unitMatch == null ? '' : _normalize(key.title.substring(0, unitMatch.start))
        .replaceAll(RegExp(r'[\s._:–—-]+$'), '');
    final subject = name.isNotEmpty ? 'name:$name' : id.isNotEmpty ? 'id:$id'
        : unit != null && prefix.isNotEmpty ? 'title:$prefix' : 'unknown:$index';
    final group = (_normalize(key.university), _semester(key.semester), subject, key.isPyq);
    (groups[group] ??= []).add((item: item, unit: unit, part: part, index: index++));
  }
  final ordered = <T>[];
  for (final group in groups.values) {
    group.sort((a, b) {
      if (a.unit == null && b.unit != null) return 1;
      if (b.unit == null && a.unit != null) return -1;
      if (a.unit != null && b.unit != null) {
        final units = a.unit!.compareTo(b.unit!);
        if (units != 0) return units;
        final parts = (a.part ?? 0).compareTo(b.part ?? 0);
        if (parts != 0) return parts;
      }
      return a.index.compareTo(b.index);
    });
    ordered.addAll(group.map((entry) => entry.item));
  }
  return ordered;
}

List<PdfNote> orderPdfNotes(Iterable<PdfNote> notes) =>
    orderStudyPdfs(notes, keyOf: PdfOrderKey.fromNote);
