/// Builds search terms locally, without inventing missing syllabus topics.
String _clean(String? value) => (value ?? '').trim()
    .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')
    .replaceFirst(RegExp(r'\s*\(\d+\)$'), '')
    .replaceAll(RegExp(r'_+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ').trim();

final _unit = RegExp(r'\bunit[\s.:\-–—]*([0-9]+|[ivxlcdm]+)(?![a-z0-9])', caseSensitive: false);
final _generic = RegExp(r'\b(?:handwritten\s+notes|study\s+material|lecture\s+notes|short\s+notes|notes|pdf|download)\b', caseSensitive: false);
String _trim(String value) => value.replaceAll(RegExp(r'^[\s:.,\-–—]+|[\s:.,\-–—]+$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
String _key(String value) => value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
const _placeholderSubjects = {'webresources', 'external', 'untitled', 'unknown', 'notset'};
const _roman = ['', 'i','ii','iii','iv','v','vi','vii','viii','ix','x','xi','xii','xiii','xiv','xv','xvi','xvii','xviii','xix','xx'];

String _withoutSubject(String text, String subject) {
  if (subject.isEmpty || text.isEmpty) return text;
  final words = RegExp(r'[A-Za-z0-9]+').allMatches(subject).map((m) => m.group(0)!).toList();
  if (words.isEmpty) return text;
  final full = words.map(RegExp.escape).join(r'[\s&+.,/\-–—]+');
  text = text.replaceAll(RegExp(r'\b' + full + r'\b', caseSensitive: false), ' ');
  final acronyms = <String>{
    words.map((w) => w[0]).join(),
    words.where((w) => !['and','of','the','to','in','for'].contains(w.toLowerCase())).map((w) => w[0]).join(),
  };
  for (final acronym in acronyms.where((a) => a.length >= 2 && a.length <= 8)) {
    text = text.replaceFirst(RegExp(r'^\s*' + RegExp.escape(acronym) + r'\b[\s:.,\-–—]*', caseSensitive: false), '');
  }
  return _trim(text);
}

Uri? youtubeLectureUrl({String title = '', String? subject, bool isPyq = false, bool fullCourse = false}) {
  var name = _clean(subject);
  if (_placeholderSubjects.contains(_key(name))) name = '';
  if (fullCourse) {
    if (name.isEmpty) return null;
    return Uri.https('www.youtube.com', '/results', {'search_query': '$name full course playlist'});
  }
  var source = _clean(title);
  if (_key(source) == 'untitledpdf' || _key(source) == 'untitled') source = '';
  source = _trim(source.replaceAll(_generic, ' '));
  final match = _unit.firstMatch(source);
  String unit = '';
  if (match != null) {
    final raw = match.group(1)!;
    final roman = _roman.indexOf(raw.toLowerCase());
    unit = 'Unit ' + (int.tryParse(raw) ?? (roman > 0 ? roman : raw.toUpperCase())).toString();
    if (name.isEmpty) {
      name = _trim(source.substring(0, match.start));
      source = source.substring(match.end);
    } else {
      source = source.substring(0, match.start) + ' ' + source.substring(match.end);
    }
  }
  final topic = _withoutSubject(_trim(source), name);
  final terms = [name, unit, topic].where((v) => v.isNotEmpty).join(' ');
  if (terms.isEmpty || (name.isEmpty && topic.isEmpty)) return null;
  final pyq = isPyq || RegExp(r'\b(?:pyqs?|previous[\s-]+year|question\s+paper)\b', caseSensitive: false).hasMatch(terms);
  final query = terms + (pyq ? ' question paper solutions' : ' lectures');
  return Uri.https('www.youtube.com', '/results', {'search_query': query});
}
