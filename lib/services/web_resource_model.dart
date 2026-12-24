part of 'web_resource_search.dart';

enum WebFilter { all, pdf, pyq, syllabus, notes, book, official }

class WebResource {
  const WebResource({required this.title, required this.url, required this.sourceUrl,
    required this.publisher, required this.official, required this.type,
    required this.format, required this.tags, this.checkedAt});
  final String title, url, sourceUrl, publisher, type, format, tags;
  final bool official;
  final String? checkedAt;
  bool get isPdf => format == 'pdf';
  bool get isDrive => const {'drive.google.com','drive.usercontent.google.com'}.contains(Uri.tryParse(url)?.host);
  bool get isImage => format == 'image';
  bool get verifiedBook => type == 'book' && (tags.split(' ').contains('verifiedbook') ||
      (Uri.tryParse(sourceUrl)?.host == 'open.umn.edu' &&
       (Uri.tryParse(sourceUrl)?.path.startsWith('/opentextbooks/textbooks/') ?? false)));
  bool get indexable {
    if (type != 'book') return true;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    final titleText = title.toLowerCase();
    if (RegExp(r'\b(?:exams?|finals?|midterms?|quizzes?|homework|assignments?|solutions?|errata|slides?|handouts?|syllabus|question papers?|answer keys?|sample chapters?|prefaces?)\b').hasMatch(titleText) ||
        RegExp(r'(?:^|/)(?:exams?|homework|hw|midterms?|finals?|solutions?|slides?|assignments?)(?:[/._-]|$)').hasMatch(path)) return false;
    if (verifiedBook) return true;
    final host = Uri.tryParse(url)?.host ?? '';
    if (host == 'jeffe.cs.illinois.edu') {
      return path == '/teaching/algorithms/' ||
        path == '/teaching/algorithms/book/algorithms-jeffe.pdf';
    }
    if (RegExp(r'^(?:final|all|download|view|open|index|pdf|home|chapter|lecture)(?:\s+(?:final|all|download|view|open|index|pdf|home|chapter|lecture|\d+))*$').hasMatch(titleText.trim())) return false;
    return true;
  }
  WebResource withCheckedAt(String stamp) => WebResource(
    title: title, url: url, sourceUrl: sourceUrl, publisher: publisher,
    official: official, type: type, format: format, tags: tags, checkedAt: stamp);

  bool sameMetadata(WebResource other) => title == other.title && url == other.url &&
    sourceUrl == other.sourceUrl && publisher == other.publisher && official == other.official &&
    type == other.type && format == other.format && tags == other.tags && checkedAt == other.checkedAt;

  static WebResource newer(WebResource old, WebResource next) {
    if (old.verifiedBook && !next.verifiedBook) return old;
    if (next.verifiedBook && !old.verifiedBook) return next;
    final a = DateTime.tryParse(old.checkedAt ?? '');
    final b = DateTime.tryParse(next.checkedAt ?? '');
    if (a != null && (b == null || b.isBefore(a))) return old;
    if (old.official && !next.official) return old;
    return next;
  }
  bool get generalNotes => type == 'notes' && tags.split(' ').contains('generalnotes');
  String get identity {
    final uri = Uri.tryParse(url);
    if (uri != null && {'drive.google.com','drive.usercontent.google.com'}.contains(uri.host)) {
      final id = uri.queryParameters['id'] ??
          RegExp(r'^/file/d/([A-Za-z0-9_-]+)/').firstMatch(uri.path)?.group(1);
      if (id != null && RegExp(r'^[A-Za-z0-9_-]{8,200}$').hasMatch(id)) return 'drive:$id';
    }
    return url;
  }

  String get sourceLabel {
    final host = Uri.tryParse(url)?.host;
    if (host == 'drive.google.com' || host == 'drive.usercontent.google.com') {
      return publisher == 'Google Drive' ? publisher : '$publisher · Google Drive';
    }
    return publisher;
  }

  static bool validUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && uri.scheme == 'https' && uri.userInfo.isEmpty &&
        (!uri.hasPort || uri.port == 443) &&
        RegExp(r'^[a-z0-9-]+(?:\.[a-z0-9-]+)+$').hasMatch(uri.host) &&
        RegExp(r'[a-z]').hasMatch(uri.host.split('.').last) &&
        !uri.host.endsWith('.local') && !uri.host.endsWith('.localhost') &&
        !uri.host.endsWith('.internal') && !uri.host.endsWith('.test');
  }

  static WebResource? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    String field(String key) => raw[key] is String ? raw[key] as String : '';
    final title = field('title'), url = field('url'), source = field('sourceUrl');
    final publisher = field('publisher'), type = field('type'), format = field('format');
    if (title.isEmpty || title.length > 400 || publisher.isEmpty ||
        !validUrl(url) || !validUrl(source) ||
        !['pdf', 'page', 'image'].contains(format) ||
        !['syllabus', 'pyq', 'notes', 'book', 'notification', 'other'].contains(type)) return null;
    final row = WebResource(title: title, url: url, sourceUrl: source,
      publisher: publisher, official: raw['official'] == true, type: type,
      format: format, tags: field('tags'), checkedAt: field('checkedAt').isEmpty ? null : field('checkedAt'));
    if (row.isImage && !row.tags.split(' ').contains('verifiedimage')) return null;
    return row.indexable ? row : null;
  }

  PdfNote asNote() {
    if (!isPdf) throw StateError('Not a PDF');
    return PdfNote(id: 'web-' + sha256.convert(utf8.encode(url)).toString(), title: title,
      filePath: url, isPyq: type == 'pyq', subjectId: 'external-web',
      subjectName: 'Web resources', semesterId: 'external', semesterName: 'External');
  }
}
