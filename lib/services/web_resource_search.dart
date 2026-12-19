import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:math' as math;
import 'package:html/parser.dart' as html;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';

part 'web_resource_live.dart';
part 'web_search_query.dart';

enum WebFilter { all, pdf, pyq, syllabus, notes, book, official }

class WebResource {
  const WebResource({required this.title, required this.url, required this.sourceUrl,
    required this.publisher, required this.official, required this.type,
    required this.format, required this.tags, this.checkedAt});
  final String title, url, sourceUrl, publisher, type, format, tags;
  final bool official;
  final String? checkedAt;
  bool get isPdf => format == 'pdf';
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
        path == '/teaching/algorithms/book.pdf';
    }
    if (RegExp(r'^(?:final|all|download|view|open|index|pdf|home|chapter|lecture)(?:\s+(?:final|all|download|view|open|index|pdf|home|chapter|lecture|\d+))*
  WebResource withCheckedAt(String stamp) => WebResource(
    title: title, url: url, sourceUrl: sourceUrl, publisher: publisher,
    official: official, type: type, format: format, tags: tags, checkedAt: stamp);

  bool sameMetadata(WebResource other) => title == other.title && url == other.url &&
    sourceUrl == other.sourceUrl && publisher == other.publisher && official == other.official &&
    type == other.type && format == other.format && tags == other.tags && checkedAt == other.checkedAt;

  static WebResource newer(WebResource old, WebResource next) {
    final a = DateTime.tryParse(old.checkedAt ?? '');
    final b = DateTime.tryParse(next.checkedAt ?? '');
    if (a != null && (b == null || b.isBefore(a))) return old;
    if (old.verifiedBook && !next.verifiedBook) return old;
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
        !['pdf', 'page'].contains(format) ||
        !['syllabus', 'pyq', 'notes', 'book', 'notification', 'other'].contains(type)) return null;
    final row = WebResource(title: title, url: url, sourceUrl: source,
      publisher: publisher, official: raw['official'] == true, type: type,
      format: format, tags: field('tags'), checkedAt: field('checkedAt').isEmpty ? null : field('checkedAt'));
    return row.indexable ? row : null;
  }

  PdfNote asNote() {
    if (!isPdf) throw StateError('Not a PDF');
    return PdfNote(id: 'web-' + sha256.convert(utf8.encode(url)).toString(), title: title,
      filePath: url, isPyq: type == 'pyq', subjectId: 'external-web',
      subjectName: 'Web resources', semesterId: 'external', semesterName: 'External');
  }
}

final _stopWords = {'a','an','the','for','of','in','on','from','and','please','find','get','give','me',
  'download','view','show','latest','free','original','actual','paper','papers','resource','resources','all'};

String normalizeWebQuery(String value) => value.toLowerCase()
  .replaceAll(RegExp(r'\bn\s*\.?\s*p\s*\.?\s*bali\b|\bnpbali\b'), 'npbali')
  .replaceAll(RegExp(r'\bmanish\s+goyal\b'), 'manishgoyal')
  .replaceAll(RegExp(r'\br\s*\.?\s*s\s*\.?\s*(?:khurmi|kurmi|krumi)\b'), 'rskhurmi')
  .replaceAll(RegExp(r'\bb\s*\.?\s*s\s*\.?\s*grewal\b'), 'bsgrewal')
  .replaceAll(RegExp(r'\bv\s*\.?\s*k\s*\.?\s*mehta\b'), 'vkmehta')
  .replaceAll(RegExp(r'\bb\s*\.?\s*l\s*\.?\s*theraja\b'), 'bltheraja')
  .replaceAll(RegExp(r'\br\s*\.?\s*k\s*\.?\s*bansal\b'), 'rkbansal')
  .replaceAll(RegExp(r'\bj\s*\.?\s*k\s*\.?\s*gupta\b'), 'jkgupta')
  .replaceAll(RegExp(r'\ba\s*\.?\s*k\s*\.?\s*theraja\b'), 'aktheraja')
  .replaceAll(RegExp(r'\b(?:s\s*\.?\s*chand|schand)\b'), 'schand')
  .replaceAll(RegExp(r'\b(?:engg|eng)\b'), 'engineering')
  .replaceAll(RegExp(r'\b(?:data structures?\s*(?:and|&)\s*algorithms?|dsa)\b'), 'dsa')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml ai ml')
  .replaceAll(RegExp(r'\bmachine learning\b'), 'ml')
  .replaceAll(RegExp(r'\bengineering (?:drawing|graphics)\b'), 'engineering graphics')
  .replaceAll(RegExp(r'\bmath(?:s)?\b'), 'mathematics')
  .replaceAll(RegExp(r'\bmech\b'), 'mechanical')
  .replaceAll(RegExp(r'\bc\+\+|\bcplusplus\b'), 'cpp')
  .replaceAll(RegExp(r'\bc#'), 'csharp')
  .replaceAll(RegExp(r'\bnext[. ]?js\b'), 'nextjs')
  .replaceAll(RegExp(r'\bnode[. ]?js\b'), 'nodejs')
  .replaceAll(RegExp(r'\btextbooks?\b|\bbooks\b'), 'book')
  .replaceAllMapped(RegExp(r'\b(engineering\s+)?(math(?:s|ematics)?|physics)\s*(?:[- ]\s*)?(iii|ii|i)\b'), (m) => (m[1] ?? '') + m[2]! + ' ' + (m[3] == 'iii' ? '3' : m[3] == 'ii' ? '2' : '1'))
  .replaceAll(RegExp(r'\bmaths?\b'), 'mathematics')
  .replaceAll(RegExp(r'\boperating systems?\b'), 'os')
  .replaceAll(RegExp(r'\bcomputer organization\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\bcomputer organisation\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\binternet\s+of\s+things\b|\bi\s*\.\s*o\s*\.\s*t\b'), 'iot')
  .replaceAll(RegExp(r'\bdatabase management systems?\b'), 'dbms')
  .replaceAll(RegExp(r'[_-]+'), ' ')
  .replaceAll(RegExp(r'\b(pd|pdfs)\b'), 'pdf')
  .replaceAll(RegExp(r'\b(appitude|aptitute|aptiude|aptitud|apptitude)\b'), 'aptitude')
  .replaceAll(RegExp(r'\b(sllabus|syllbus|syllbas|sylabus|syllubus|syllabuss)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(artifical|artficial)\b'), 'artificial')
  .replaceAll(RegExp(r'\b(inteligence|intelligance)\b'), 'intelligence')
  .replaceAll(RegExp(r'\b(previous paper|old question papers?)\b'), 'pyq')
  .replaceAll(RegExp(r'\b(general aptitude|ga)\b'), 'aptitude')
  .replaceAll(RegExp(r'\bartificial neural networks?\b'), 'ann')
  .replaceAllMapped(RegExp(r'\bgate(\d{4})\b'), (m) => 'gate ' + m[1]!)
  .replaceAll(RegExp(r'\bbihar\s+engineering\s+university\b'), 'beu')
  .replaceAll(RegExp(r'\bstate\s+board\s+of\s+technical\s+education(?:\s*,?\s+bihar)?\b'), 'sbte')
  .replaceAll(RegExp(r'\baryabhat{1,2}a\s+knowledge\s+university\b'), 'aku')
  .replaceAll(RegExp(r'\bgraduate\s+aptitude\s+test\s+in\s+engineering\b'), 'gate')
  .replaceAllMapped(RegExp(r'\b(beu|aku|sbte)\s+bihar\b'), (m) => m[1]!)
  .replaceAll(RegExp(r'computer science(?:\s*(?:and|&)\s*(?:engineering|information technology))?'), 'cse')
  .replaceAll(RegExp(r'\bcs\b'), 'cse')
  .replaceAll(RegExp(r'\belectrical and electronics engineering\b'), 'eee')
  .replaceAll(RegExp(r'\belectronics and communication engineering\b'), 'ece')
  .replaceAll(RegExp(r'\bce\b'), 'civil')
  .replaceAll(RegExp(r'\bee\b'), 'electrical')
  .replaceAllMapped(RegExp(r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth)\s+sem(?:ester)?\b'), (m) =>
    'semester' + (const ['first','second','third','fourth','fifth','sixth','seventh','eighth'].indexOf(m[1]!) + 1).toString())
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s+(viii|vii|vi|iv|iii|ii|v|i)\b'), (m) =>
    'semester' + (const ['i','ii','iii','iv','v','vi','vii','viii'].indexOf(m[1]!) + 1).toString())
  .replaceAll(RegExp(r'\b1st and 2nd semester\b'), 'semester1 semester2')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml')
  .replaceAll(RegExp(r'\bartificial intelligence\b'), 'ai')
  .replaceAll(RegExp(r'previous year(?:s)?(?: question)?(?: papers?)?|question papers?|pyqs?'), 'pyq')
  .replaceAll(RegExp(r'\b(?:curriculum|syllabi|syllabuses)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(?:study\s+materials?|lecture\s+notes?|notes?)\b'), 'notes')
  .replaceAll(RegExp(r'\b(?:artificial intelligence and machine learning|ai\s*[/&]\s*ml|ai\s+ml)\b'), 'aiml')
  .replaceAll(RegExp(r'\binformation technology\b'), 'it')
  .replaceAll(RegExp(r'\bb[. ]?tech\b'), 'btech')
  .replaceAllMapped(RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*sem(?:ester)?\b'), (m) => 'semester' + m[1]!)
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s*([1-8])(?:st|nd|rd|th)?\b'), (m) => 'semester' + m[1]!)
  .replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

Set<String> _tokens(String text) => normalizeWebQuery(text).split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word)).toSet();

const _domains = {'gate','beu','sbte','aku'};
const _categories = {'syllabus','pyq','notes','book','notification'};
const _branches = {'cse','ece','eee','civil','mechanical','electrical','aiml','it'};
const _bookAuthors = {'npbali','manishgoyal','rskhurmi','bsgrewal','vkmehta','bltheraja','rkbansal','jkgupta','aktheraja','cormen','silberschatz','korth','sudarshan','norvig','goodfellow','bengio','courville','alpaydin','downey','laaksonen','morin','karumanchi','lipschutz','forouzan','tanenbaum','galvin','weiss','navathe','balagurusamy','kanetkar','hkdass'};
bool _year(String word) => RegExp(r'^(19|20)\d{2}$').hasMatch(word);
bool _semester(String word) => RegExp(r'^semester[1-8]$').hasMatch(word);

int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  List<int>? before;
  for (var i = 1; i <= a.length; i++) {
    final current = <int>[i];
    for (var j = 1; j <= b.length; j++) {
      var cost = math.min(math.min(current[j-1]+1, previous[j]+1),
        previous[j-1] + (a[i-1] == b[j-1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i-1] == b[j-2] && a[i-2] == b[j-1]) {
        cost = math.min(cost, before![j-2]+1);
      }
      current.add(cost);
    }
    before = previous;
    previous = current;
  }
  return previous.last;
}

class _IndexedResource {
  _IndexedResource(this.resource) : title = _tokens(resource.title),
    words = _tokens([resource.title, resource.publisher, resource.tags, resource.type, resource.format].join(' ')),
    subjectWords = _tokens(resource.title + ' ' + (Uri.tryParse(resource.url)?.path ?? ''));
  final WebResource resource;
  final Set<String> title, words, subjectWords;
}

class _PrefixNode {
  final children = <int, _PrefixNode>{};
  String? word;
}

class _PrefixTrie {
  final root = _PrefixNode();

  void add(String word) {
    var node = root;
    for (final unit in word.codeUnits) {
      node = node.children.putIfAbsent(unit, _PrefixNode.new);
    }
    node.word = word;
  }

  void remove(String word) {
    var node = root;
    final path = <_PrefixNode>[root];
    for (final unit in word.codeUnits) {
      final child = node.children[unit];
      if (child == null) return;
      node = child;
      path.add(node);
    }
    node.word = null;
    for (var i = word.length; i > 0; i--) {
      if (path[i].word != null || path[i].children.isNotEmpty) break;
      path[i - 1].children.remove(word.codeUnitAt(i - 1));
    }
  }

  List<String> complete(String prefix) {
    var node = root;
    for (final unit in prefix.codeUnits) {
      final child = node.children[unit];
      if (child == null) return const [];
      node = child;
    }
    final out = <String>[];
    final pending = <_PrefixNode>[node];
    while (pending.isNotEmpty && out.length < 128) {
      final current = pending.removeLast();
      if (current.word != null) out.add(current.word!);
      pending.addAll(current.children.values);
    }
    return out;
  }
}

class WebResourceIndex {
  WebResourceIndex(List<WebResource> resources) {
    for (final resource in resources) { _upsert(resource); }
  }

  final _index = <String, _IndexedResource>{};
  final _postings = <String, Set<String>>{};
  final _frequency = <String, int>{};
  final _byLength = <int, Set<String>>{};
  final _trie = _PrefixTrie();
  final _corrections = <String, String>{};
  final _queryCache = <(String, WebFilter, String), List<WebResource>>{};
  List<WebResource>? _snapshot;
  int _totalTerms = 0;

  List<WebResource> get resources => _snapshot ??=
    List<WebResource>.unmodifiable(_index.values.map((row) => row.resource));

  void _unlink(_IndexedResource row) {
    _totalTerms -= row.words.length;
    for (final word in row.words) {
      final ids = _postings[word]!;
      ids.remove(row.resource.url);
      if (ids.isEmpty) {
        _postings.remove(word);
        _frequency.remove(word);
        _byLength[word.length]?.remove(word);
        _trie.remove(word);
      } else {
        _frequency[word] = ids.length;
      }
    }
  }

  void _upsert(WebResource resource) {
    if (!resource.indexable) return;
    final old = _index[resource.url];
    if (old?.resource.verifiedBook == true && !resource.verifiedBook) return;
    if (old != null) _unlink(old);
    final row = _IndexedResource(resource);
    _index[resource.url] = row;
    _totalTerms += row.words.length;
    for (final word in row.words) {
      final ids = _postings.putIfAbsent(word, () {
        _trie.add(word);
        (_byLength[word.length] ??= <String>{}).add(word);
        return <String>{};
      });
      ids.add(resource.url);
      _frequency[word] = ids.length;
    }
  }

  void applyChanges({Iterable<WebResource> upserts = const [],
    Iterable<String> removals = const []}) {
    var changed = false;
    for (final url in removals) {
      final old = _index.remove(url);
      if (old != null) { _unlink(old); changed = true; }
    }
    for (final resource in upserts) {
      if (_index[resource.url]?.resource.sameMetadata(resource) == true) continue;
      _upsert(resource);
      changed = true;
    }
    if (changed) {
      _snapshot = null;
      _queryCache.clear();
      _corrections.clear();
    }
  }

  Iterable<_IndexedResource> _candidates(Set<String> terms) {
    if (terms.isEmpty) return _index.values;
    final ids = <String>{};
    for (final term in terms) {
      ids.addAll(_postings[term] ?? const <String>{});
    }
    return ids.map((id) => _index[id]!);
  }

  List<String> completeQuery(String query, {int limit = 5}) {
    final match = RegExp(r'[a-zA-Z0-9]{2,32}$').firstMatch(query);
    if (match == null || (match.start > 0 &&
        RegExp(r'[a-zA-Z0-9]').hasMatch(query[match.start - 1]))) return const [];
    final prefix = match.group(0)!.toLowerCase();
    final context = _tokens(query.substring(0, match.start));
    final words = _trie.complete(prefix).where((w) => w != prefix &&
      !{'verifiedbook','generalnotes','collegearchive','notesnav','firstyear'}.contains(w) &&
      !w.startsWith('isbn') && !RegExp(r'^\d+
    int score(String word) {
      final ids = _postings[word]!;
      var related = 0;
      for (final term in context) {
        final other = _postings[term];
        if (other == null) continue;
        final smaller = ids.length <= other.length ? ids : other;
        final larger = identical(smaller, ids) ? other : ids;
        related += smaller.where(larger.contains).length;
      }
      return related * 4 + ids.length;
    }
    final scores = {for (final word in words) word: score(word)};
    words.sort((a,b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
    return words.take(limit).map((word) =>
      query.substring(0, match.start) + word).toList(growable: false);
  }

  String _correct(String term) {
    if (_frequency.containsKey(term) || _bookAuthors.contains(term) || _domains.contains(term) || _categories.contains(term) ||
        _branches.contains(term) || term == 'official' || term == 'pdf' ||
        term.length < 5 || term.length > 32 ||
        RegExp(r'\d').hasMatch(term)) return term;
    if (_corrections.length >= 256) _corrections.clear();
    return _corrections.putIfAbsent(term, () {
      var best = term, distance = term.length >= 8 ? 3 : 2, tied = false;
      final words = [
        for (var n = math.max(5, term.length - distance); n <= term.length + distance; n++)
          ...?_byLength[n],
      ];
      for (final word in words) {
        if ((word.length-term.length).abs() > distance || RegExp(r'\d').hasMatch(word)) continue;
        final next = _distance(term, word);
        if (next < distance) { best = word; distance = next; tied = false; }
        else if (next == distance && best != term && word != best) { tied = true; }
      }
      return tied ? term : best;
    });
  }

  Set<String> _queryTerms(String query, WebFilter filter) =>
    WebSearchQuery.parse(query).termsFor(filter, correct: _correct);

  double _weight(String term) {
    final idf = math.log(1 + (_index.length - (_frequency[term] ?? 0) + .5) /
        ((_frequency[term] ?? 0) + .5));
    return ((1 + idf.clamp(0, 3)) * (term == 'aptitude' ? 2.8 : 1)).toDouble();
  }

  // Relax only an explicit year, and include GATE's common aptitude syllabus.
  // Related PDFs are never counted as exact matches.
  List<WebResource> relatedPdfs(String query, WebFilter filter, {
    String preference = '', required List<WebResource> matches,
  }) {
    final terms = _queryTerms(query, filter);
    if (terms.any(_bookAuthors.contains)) return const [];
    final seen = matches.map((row) => row.identity).toSet();
    final candidates = <WebResource>[];
    void add(List<WebResource> rows) {
      for (final row in rows) {
        if (row.isPdf && seen.add(row.identity)) candidates.add(row);
      }
    }
    final years = terms.where(_year).toSet();
    final domain = terms.intersection(_domains);
    final subject = terms.intersection(_branches);
    if (domain.isEmpty || terms.length < 2) return const [];
    // General reference books are related resources, not official university publications.
    if ((terms.contains('book') || filter == WebFilter.book) && !terms.contains('official')) {
      final general = terms.difference({..._domains, ..._branches}).where((t) => !_semester(t) && !_year(t)).toSet();
      if (general.any((t) => !{'book','pdf','btech','engineering'}.contains(t))) {
        add(search(general.join(' '), WebFilter.book));
      }
    }
    if (years.isNotEmpty && (subject.isNotEmpty || terms.contains('aptitude') ||
        terms.any(_semester))) {
      final relaxed = terms.difference(years);
      // Keep university, branch, semester, type and official/PDF filters.
      add(search(relaxed.join(' '), filter, preference: preference));
    }
    if (domain.contains('gate') && subject.isNotEmpty &&
        (terms.contains('syllabus') || filter == WebFilter.syllabus) &&
        !terms.contains('aptitude')) {
      final aptitude = terms.difference(_branches)..add('aptitude');
      add(search(aptitude.join(' '), filter, preference: preference)
          .where((row) => _tokens(row.title + ' ' + row.tags).contains('aptitude')).toList());
    }
    final targetYear = years.map(int.parse).fold<int>(0, math.max);
    int yearOf(WebResource row) => _tokens(row.title).where(_year)
        .map(int.parse).fold<int>(0, math.max);
    candidates.sort((a,b) {
      final ay = yearOf(a), by = yearOf(b);
      if (targetYear != 0) {
        final distance = (ay-targetYear).abs().compareTo((by-targetYear).abs());
        if (distance != 0) return distance;
      }
      final sameBranch = subject.intersection(_tokens(b.title + ' ' + b.tags)).length
          .compareTo(subject.intersection(_tokens(a.title + ' ' + a.tags)).length);
      if (sameBranch != 0) return sameBranch;
      return by.compareTo(ay);
    });
    return candidates.take(20).toList(growable: false);
  }

  bool needsLive(String query, WebFilter filter, {String preference = '', List<WebResource>? ranked}) {
    final matches = ranked ?? search(query, filter, preference: preference);
    final terms = _queryTerms(query, filter)..removeAll({'pdf','official'});
    final specific = terms.any(_domains.contains) || WebSearchQuery.topicsOf(terms).isNotEmpty;
    final threshold = specific ? 3 : 5;
    final exactSyllabus = terms.contains('syllabus') && terms.any(_domains.contains) &&
        terms.any(_branches.contains) && (terms.any(_year) || terms.any(_semester));
    var exact = 0;
    for (final row in matches) {
      if (!row.isPdf) continue;
      final words = _IndexedResource(row).words;
      if (!terms.every(words.contains)) continue;
      if (exactSyllabus && row.official) return false;
      if (++exact >= threshold) return false;
    }
    return true;
  }

  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) {
    final key = (query, filter, preference);
    final cached = _queryCache.remove(key);
    if (cached != null) { _queryCache[key] = cached; return cached; }
    final result = List<WebResource>.unmodifiable(_search(query, filter, preference: preference));
    _queryCache[key] = result;
    if (_queryCache.length > 64) _queryCache.remove(_queryCache.keys.first);
    return result;
  }

  List<WebResource> _search(String query, WebFilter filter, {required String preference}) {
    final terms = _queryTerms(query, filter);
    if (terms.isEmpty) return const [];
    final pdf = terms.remove('pdf') || filter == WebFilter.pdf;
    final authors = terms.intersection(_bookAuthors);
    final bookIntent = authors.isNotEmpty || terms.contains('book') || filter == WebFilter.book;
    if (authors.isNotEmpty && !WebSearchQuery.isCategory(filter) && !terms.any(_categories.contains)) terms.add('book');
    final official = terms.remove('official') || filter == WebFilter.official;
    final preferred = _tokens(preference);
    final subjectTerms = WebSearchQuery.topicsOf(terms);
    final requestedCategories = terms.intersection(_categories);
    final requiredContext = terms.where((term) => _domains.contains(term) || _year(term) || _semester(term)).toList();
    final results = <({WebResource resource, double score})>[];
    final avgLength = _index.isEmpty ? 1.0 : _totalTerms / _index.length;
    final weights = {for (final term in terms) term: _weight(term)};
    for (final row in _candidates(terms)) {
      final resource = row.resource;
      final authorMatch = authors.isNotEmpty && authors.every(row.words.contains);
      // On All/Books an exact author catalogue is useful even if no free PDF exists.
      if ((pdf && !resource.isPdf && !(authorMatch && filter != WebFilter.pdf && resource.type == 'book')) ||
          (official && !resource.official)) continue;
      if (authors.isNotEmpty && !authorMatch) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book].contains(filter) &&
          resource.type != filter.name) continue;
      final referenceBook = bookIntent && resource.type == 'book';
      final topicalBook = referenceBook && subjectTerms.isNotEmpty;
      final topicalNotes = resource.generalNotes && subjectTerms.isNotEmpty && !official;
      final generalReference = topicalBook || topicalNotes;
      // With only a semester, do not claim unrelated textbooks match it.
      // General subject references can ignore institution/semester, but still
      // need a real topical or author match.
      if (requiredContext.any((term) => !row.words.contains(term) &&
          !(generalReference && (_domains.contains(term) || _semester(term))) &&
          !(referenceBook && term == 'gate' && terms.any(_branches.contains) && !terms.any(_semester)))) continue;
      if (requestedCategories.isNotEmpty && !requestedCategories.contains(resource.type)) continue;
      final sharedAptitude = terms.contains('gate') && terms.contains('aptitude') &&
          row.words.contains('gate') && row.words.contains('aptitude');
      final commonFirstYear = resource.publisher == 'NotesNav' &&
          row.words.contains('firstyear') && (terms.contains('semester1') || terms.contains('semester2'));
      if (!generalReference && !sharedAptitude && !commonFirstYear && terms.any((term) => _branches.contains(term) &&
          !row.words.contains(term))) continue;
      final matched = terms.where(row.words.contains).toList();
      final sameGateBranchSyllabus = terms.contains('gate') && terms.contains('aptitude') &&
          resource.type == 'syllabus' && terms.any(_branches.contains) &&
          terms.where(_branches.contains).every(row.words.contains);
      // A source's branch-wide tags (e.g. IoT) cannot turn a DBMS paper into an IoT paper.
      final topicalWords = resource.generalNotes && resource.url.endsWith('/notes') ? row.words :
        resource.type == 'pyq' || resource.type == 'notes' ? row.subjectWords :
        resource.type == 'book' && !resource.verifiedBook
          ? {...row.subjectWords, ..._tokens(resource.publisher),
            if (row.subjectWords.any({'calculus','algebra','trigonometry','geometry','statistics'}.contains)) 'mathematics',
            if (row.subjectWords.contains('algorithms') || row.subjectWords.contains('dsa')) 'dsa',
            if (row.subjectWords.contains('database')) 'dbms'}
          : row.words;
      if (resource.type == 'book' && subjectTerms.isNotEmpty) {
        // Source-wide tags alone cannot make an exam, chapter or unrelated page a textbook.
        final topics = subjectTerms.where((term) => !_bookAuthors.contains(term)).toSet();
        if (topics.isNotEmpty && !topics.every(topicalWords.contains)) continue;
      }
      if (resource.generalNotes && requiredContext.isNotEmpty && subjectTerms.isEmpty) continue;
      if (topicalNotes && !subjectTerms.every((term) => topicalWords.contains(term) || row.words.contains(term))) continue;
      if (subjectTerms.isNotEmpty && !subjectTerms.any((term) => topicalWords.contains(term) ||
          (RegExp(r'^\d{5,}$').hasMatch(term) && row.words.contains(term))) && !sameGateBranchSyllabus) continue;
      if (referenceBook && subjectTerms.isEmpty && terms.any(_semester) &&
          !terms.where(_semester).every(row.words.contains)) continue;
      final requiredTerms = generalReference ? terms.where((t) => !_domains.contains(t) && !_branches.contains(t) && !_semester(t)).toSet() : terms;
      if (requiredTerms.isNotEmpty && (matched.isEmpty || matched.where(requiredTerms.contains).length * 2 < requiredTerms.length)) continue;
      var score = matched.fold<double>(0, (sum, term) => sum +
          weights[term]! * (row.title.contains(term) ? 3 : 1.5));
      // BM25-style length normalization, using the metadata's binary terms.
      final lengthNorm = 1.2 * (.25 + .75 * row.words.length / math.max(1.0, avgLength));
      for (final term in matched) {
        final df = _frequency[term] ?? 0;
        final idf = math.log(1 + (_index.length - df + .5) / (df + .5));
        final tf = row.title.contains(term) ? 2.0 : 1.0;
        score += .35 * idf * tf * 2.2 / (tf + lengthNorm);
      }
      score += terms.isEmpty ? 0.0 : 6 * matched.length / terms.length;
      if (resource.isPdf) score += 1.2;
      if (resource.verifiedBook) score += 12;
      if (resource.official) score += 1;
      if (topicalNotes && requiredContext.any((term) => !row.words.contains(term))) score -= 8;
      for (final term in preferred) {
        if ((_domains.contains(term) || _branches.contains(term) || _semester(term)) &&
            row.words.contains(term)) score += 0.6;
      }
      results.add((resource: resource, score: score));
    }
    results.sort((a,b) {
      if (bookIntent || authors.isNotEmpty) {
        final verified = (b.resource.verifiedBook ? 1 : 0).compareTo(a.resource.verifiedBook ? 1 : 0);
        if (verified != 0) return verified;
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
      }
      if (a.resource.isPdf != b.resource.isPdf) return a.resource.isPdf ? -1 : 1;
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      final title = a.resource.title.compareTo(b.resource.title);
      return title != 0 ? title : a.resource.url.compareTo(b.resource.url);
    });
    final pdfSources = {for (final row in results) if (row.resource.isPdf) row.resource.sourceUrl};
    final seen = <String>{};
    final seenBooks = <String>{};
    return results.where((row) {
      final resource = row.resource;
      if (!resource.isPdf && pdfSources.contains(resource.url)) return false;
      if (!seen.add(resource.identity)) return false;
      if (resource.type != 'book') return true;
      final isbn = RegExp(r'\b(?:isbn)?(97[89]\d{10})\b').firstMatch(resource.tags);
      final bookKey = isbn == null
          ? normalizeWebQuery(resource.title)
          : isbn.group(1)!;
      return seenBooks.add(bookKey);
    })
      .map((row) => row.resource).toList(growable: false);
  }
}

WebResourceIndex decodeWebIndex(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map || raw['version'] != 1 || raw['resources'] is! List) {
    throw const FormatException('Invalid resource index');
  }
  final seen = <String>{};
  final items = <WebResource>[];
  for (final value in (raw['resources'] as List).take(40000)) {
    final item = WebResource.fromJson(value);
    if (item != null && seen.add(item.url)) items.add(item);
  }
  if (items.isEmpty) throw const FormatException('Empty resource index');
  return WebResourceIndex(items);
}

class WebResourceService {
  static final instance = WebResourceService();
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v2';
  static const _stampKey = 'public_education_index_stamp_v2';
  static const _maxBytes = 24 * 1024 * 1024;
  static const _liveKey = 'public_education_discovered_v1';
  static const liveLimit = 10000;
  static const _liveLimit = liveLimit;
  WebResourceIndex? _bookCatalog;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;
  final _live = _LiveWebLookup();
  final _discovered = <String, WebResource>{};
  Future<void>? _discoveryLoad;
  bool _discoveryDirty = false;
  Future<void> _writeTail = Future<void>.value();
  WebResourceIndex? _merged, _mergedBase;
  int _discoveryRevision = 0, _mergedRevision = -1;
  static const _liveStampKey = 'public_education_live_refresh_v1';
  static const _liveRefreshInterval = Duration(hours: 24);

  String _refreshKey(String query, WebFilter filter) =>
    sha256.convert(utf8.encode('${filter.name}|${normalizeWebQuery(query)}')).toString();

  Future<bool> liveRefreshDue(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map;
      final stamp = stamps[_refreshKey(query, filter)];
      if (stamp is! int) return true;
      final age = DateTime.now().millisecondsSinceEpoch - stamp;
      return age < 0 || age >= _liveRefreshInterval.inMilliseconds;
    } catch (_) { return true; }
  }

  Future<void> _markLiveRefresh(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} :
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now().millisecondsSinceEpoch;
      stamps.removeWhere((_, value) => value is! int || now - value >= _liveRefreshInterval.inMilliseconds);
      final key = _refreshKey(query, filter);
      stamps.remove(key);
      stamps[key] = now;
      while (stamps.length > 256) { stamps.remove(stamps.keys.first); }
      await prefs.setString(_liveStampKey, jsonEncode(stamps));
    } catch (_) {}
  }

  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    await _loadDiscovered();
    var found = false;
    await for (final batch in _live.searchBatches(query, filter)) {
      if (batch.isEmpty) continue;
      found = true;
      await cacheLiveResources(batch);
      yield batch;
    }
    if (found) await _markLiveRefresh(query, filter);
  }

  /// Persist changed public resource metadata before publishing each batch.
  Future<void> cacheLiveResources(List<WebResource> batch) async {
    await _loadDiscovered();
    var changed = false;
    for (final row in batch) {
      if (!row.indexable || !WebResource.validUrl(row.url) || !WebResource.validUrl(row.sourceUrl)) continue;
      final old = _discovered[row.url];
      final next = old == null ? row : WebResource.newer(old, row);
      if (old != null && old.sameMetadata(next)) continue;
      _discovered.remove(row.url);
      _discovered[row.url] = next;
      changed = true;
    }
    while (_discovered.length > _liveLimit) {
      _discovered.remove(_discovered.keys.first);
      changed = true;
    }
    if (changed) {
      _discoveryRevision++;
      _discoveryDirty = true;
    }
    if (!_discoveryDirty) return;
    final write = _writeTail.then((_) => _writeDiscovered());
    _writeTail = write;
    await write;
  }

  Future<void> _loadDiscovered() => _discoveryLoad ??= _readDiscovered();

  Future<void> _readDiscovered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveKey);
      if (raw != null && raw.length <= _maxBytes) {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final value in rows.take(_liveLimit)) {
            final row = WebResource.fromJson(value);
            if (row != null) _discovered[row.url] = row;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _writeDiscovered() async {
    if (!_discoveryDirty) return;
    final revision = _discoveryRevision;
    final rows = _discovered.values.toList();
    try {
      final text = await compute(_encodeDiscovered, rows);
      final prefs = await SharedPreferences.getInstance();
      if (text.length <= _maxBytes && await prefs.setString(_liveKey, text)) {
        if (revision == _discoveryRevision) _discoveryDirty = false;
      }
    } catch (_) {
      // Keep the in-memory discoveries and retry on a subsequent batch.
    }
  }

  Future<WebResourceIndex> _withDiscovered(WebResourceIndex base) async {
    await _loadDiscovered();
    if (_discovered.isEmpty) return base;
    if (identical(_mergedBase, base) && _mergedRevision == _discoveryRevision && _merged != null) {
      return _merged!;
    }
    final revision = _discoveryRevision;
    final combined = <String, WebResource>{for (final row in base.resources) row.url: row};
    for (final row in _discovered.values) {
      final old = combined[row.url];
      combined[row.url] = old == null ? row : WebResource.newer(old, row);
    }
    final merged = await compute(_mergePublicResources, combined.values.toList());
    if (revision == _discoveryRevision) {
      _mergedBase = base;
      _mergedRevision = revision;
      _merged = merged;
    }
    return merged;
  }

  Future<List<WebResource>> liveSearch(String query, WebFilter filter) async {
    final found = <String, WebResource>{};
    await for (final batch in liveSearchBatches(query, filter)) {
      for (final row in batch) { found[row.url] = row; }
    }
    return found.values.toList();
  }

  Future<WebResourceIndex> load() async {
    final base = _memory ?? await (_loading ??= _read().whenComplete(() => _loading = null));
    return _withDiscovered(base);
  }

  Future<WebResourceIndex> _read() async {
    final seed = await rootBundle.loadString(_asset);
    final base = await compute(decodeWebIndex, seed);
    final catalog = _bookCatalog ??= await compute(decodeWebIndex,
      await rootBundle.loadString('assets/education_search/books.json'));
    final bundled = await compute(_mergePublicResources, [...base.resources, ...catalog.resources]);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        final combined = <String, WebResource>{
          for (final row in bundled.resources) row.url: row,
          for (final row in index.resources) row.url: row,
          for (final row in catalog.resources) row.url: row,
        };
        final merged = await compute(_mergePublicResources, combined.values.toList());
        _memory = merged;
        return merged;
      }
    } catch (_) {
      // Use the bundled index when the downloaded copy is unavailable.
    }
    _memory = bundled;
    return bundled;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(minutes: 5)) return null;
    _attempted = now;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stamp = prefs.getInt(_stampKey) ?? 0;
      if (now.millisecondsSinceEpoch - stamp < const Duration(hours: 24).inMilliseconds) return null;
      final response = await client.send(http.Request('GET', _endpoint)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || (response.contentLength ?? 0) > _maxBytes) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _maxBytes) throw const FormatException('Index too large');
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final index = await compute(decodeWebIndex, text);
      await prefs.setString(_cacheKey, text);
      await prefs.setInt(_stampKey, now.millisecondsSinceEpoch);
      final combined = <String, WebResource>{
        for (final row in index.resources) row.url: row,
        for (final row in _bookCatalog?.resources ?? const <WebResource>[]) row.url: row,
      };
      final merged = await compute(_mergePublicResources, combined.values.toList());
      _memory = merged;
      return await _withDiscovered(merged);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

WebResourceIndex _mergePublicResources(List<WebResource> rows) => WebResourceIndex(rows);

String _encodeDiscovered(List<WebResource> rows) => jsonEncode([
  for (final row in rows) {
    'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
    'publisher': row.publisher, 'official': row.official, 'type': row.type,
    'format': row.format, 'tags': row.tags, if (row.checkedAt != null) 'checkedAt': row.checkedAt,
  }
]);
).hasMatch(titleText.trim())) return false;
    return true;
  }
  WebResource withCheckedAt(String stamp) => WebResource(
    title: title, url: url, sourceUrl: sourceUrl, publisher: publisher,
    official: official, type: type, format: format, tags: tags, checkedAt: stamp);

  bool sameMetadata(WebResource other) => title == other.title && url == other.url &&
    sourceUrl == other.sourceUrl && publisher == other.publisher && official == other.official &&
    type == other.type && format == other.format && tags == other.tags && checkedAt == other.checkedAt;

  static WebResource newer(WebResource old, WebResource next) {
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
        !['pdf', 'page'].contains(format) ||
        !['syllabus', 'pyq', 'notes', 'book', 'notification', 'other'].contains(type)) return null;
    return WebResource(title: title, url: url, sourceUrl: source,
      publisher: publisher, official: raw['official'] == true, type: type,
      format: format, tags: field('tags'), checkedAt: field('checkedAt').isEmpty ? null : field('checkedAt'));
  }

  PdfNote asNote() {
    if (!isPdf) throw StateError('Not a PDF');
    return PdfNote(id: 'web-' + sha256.convert(utf8.encode(url)).toString(), title: title,
      filePath: url, isPyq: type == 'pyq', subjectId: 'external-web',
      subjectName: 'Web resources', semesterId: 'external', semesterName: 'External');
  }
}

final _stopWords = {'a','an','the','for','of','in','on','from','and','please','find','get','give','me',
  'download','view','show','latest','free','original','actual','paper','papers','resource','resources','all'};

String normalizeWebQuery(String value) => value.toLowerCase()
  .replaceAll(RegExp(r'\bn\s*\.?\s*p\s*\.?\s*bali\b|\bnpbali\b'), 'npbali')
  .replaceAll(RegExp(r'\bmanish\s+goyal\b'), 'manishgoyal')
  .replaceAll(RegExp(r'\br\s*\.?\s*s\s*\.?\s*(?:khurmi|kurmi|krumi)\b'), 'rskhurmi')
  .replaceAll(RegExp(r'\bb\s*\.?\s*s\s*\.?\s*grewal\b'), 'bsgrewal')
  .replaceAll(RegExp(r'\bv\s*\.?\s*k\s*\.?\s*mehta\b'), 'vkmehta')
  .replaceAll(RegExp(r'\bb\s*\.?\s*l\s*\.?\s*theraja\b'), 'bltheraja')
  .replaceAll(RegExp(r'\br\s*\.?\s*k\s*\.?\s*bansal\b'), 'rkbansal')
  .replaceAll(RegExp(r'\bj\s*\.?\s*k\s*\.?\s*gupta\b'), 'jkgupta')
  .replaceAll(RegExp(r'\ba\s*\.?\s*k\s*\.?\s*theraja\b'), 'aktheraja')
  .replaceAll(RegExp(r'\bmath(?:s)?\b'), 'mathematics')
  .replaceAll(RegExp(r'\bmech\b'), 'mechanical')
  .replaceAll(RegExp(r'\bc\+\+|\bcplusplus\b'), 'cpp')
  .replaceAll(RegExp(r'\bc#'), 'csharp')
  .replaceAll(RegExp(r'\bnext[. ]?js\b'), 'nextjs')
  .replaceAll(RegExp(r'\bnode[. ]?js\b'), 'nodejs')
  .replaceAll(RegExp(r'\btextbooks?\b|\bbooks\b'), 'book')
  .replaceAllMapped(RegExp(r'\b(engineering\s+)?(math(?:s|ematics)?|physics)\s*(?:[- ]\s*)?(iii|ii|i)\b'), (m) => (m[1] ?? '') + m[2]! + ' ' + (m[3] == 'iii' ? '3' : m[3] == 'ii' ? '2' : '1'))
  .replaceAll(RegExp(r'\bmaths?\b'), 'mathematics')
  .replaceAll(RegExp(r'\boperating systems?\b'), 'os')
  .replaceAll(RegExp(r'\bcomputer organization\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\bcomputer organisation\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\binternet\s+of\s+things\b|\bi\s*\.\s*o\s*\.\s*t\b'), 'iot')
  .replaceAll(RegExp(r'\bdatabase management systems?\b'), 'dbms')
  .replaceAll(RegExp(r'[_-]+'), ' ')
  .replaceAll(RegExp(r'\b(pd|pdfs)\b'), 'pdf')
  .replaceAll(RegExp(r'\b(appitude|aptitute|aptiude|aptitud|apptitude)\b'), 'aptitude')
  .replaceAll(RegExp(r'\b(sllabus|syllbus|syllbas|sylabus|syllubus|syllabuss)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(artifical|artficial)\b'), 'artificial')
  .replaceAll(RegExp(r'\b(inteligence|intelligance)\b'), 'intelligence')
  .replaceAll(RegExp(r'\b(previous paper|old question papers?)\b'), 'pyq')
  .replaceAll(RegExp(r'\b(general aptitude|ga)\b'), 'aptitude')
  .replaceAll(RegExp(r'\bartificial neural networks?\b'), 'ann')
  .replaceAllMapped(RegExp(r'\bgate(\d{4})\b'), (m) => 'gate ' + m[1]!)
  .replaceAll(RegExp(r'\bbihar\s+engineering\s+university\b'), 'beu')
  .replaceAll(RegExp(r'\bstate\s+board\s+of\s+technical\s+education(?:\s*,?\s+bihar)?\b'), 'sbte')
  .replaceAll(RegExp(r'\baryabhat{1,2}a\s+knowledge\s+university\b'), 'aku')
  .replaceAll(RegExp(r'\bgraduate\s+aptitude\s+test\s+in\s+engineering\b'), 'gate')
  .replaceAllMapped(RegExp(r'\b(beu|aku|sbte)\s+bihar\b'), (m) => m[1]!)
  .replaceAll(RegExp(r'computer science(?:\s*(?:and|&)\s*(?:engineering|information technology))?'), 'cse')
  .replaceAll(RegExp(r'\bcs\b'), 'cse')
  .replaceAll(RegExp(r'\belectrical and electronics engineering\b'), 'eee')
  .replaceAll(RegExp(r'\belectronics and communication engineering\b'), 'ece')
  .replaceAll(RegExp(r'\bce\b'), 'civil')
  .replaceAll(RegExp(r'\bee\b'), 'electrical')
  .replaceAllMapped(RegExp(r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth)\s+sem(?:ester)?\b'), (m) =>
    'semester' + (const ['first','second','third','fourth','fifth','sixth','seventh','eighth'].indexOf(m[1]!) + 1).toString())
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s+(viii|vii|vi|iv|iii|ii|v|i)\b'), (m) =>
    'semester' + (const ['i','ii','iii','iv','v','vi','vii','viii'].indexOf(m[1]!) + 1).toString())
  .replaceAll(RegExp(r'\b1st and 2nd semester\b'), 'semester1 semester2')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml')
  .replaceAll(RegExp(r'\bartificial intelligence\b'), 'ai')
  .replaceAll(RegExp(r'previous year(?:s)?(?: question)?(?: papers?)?|question papers?|pyqs?'), 'pyq')
  .replaceAll(RegExp(r'\b(?:curriculum|syllabi|syllabuses)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(?:study\s+materials?|lecture\s+notes?|notes?)\b'), 'notes')
  .replaceAll(RegExp(r'\b(?:artificial intelligence and machine learning|ai\s*[/&]\s*ml|ai\s+ml)\b'), 'aiml')
  .replaceAll(RegExp(r'\binformation technology\b'), 'it')
  .replaceAll(RegExp(r'\bb[. ]?tech\b'), 'btech')
  .replaceAllMapped(RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*sem(?:ester)?\b'), (m) => 'semester' + m[1]!)
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s*([1-8])(?:st|nd|rd|th)?\b'), (m) => 'semester' + m[1]!)
  .replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

Set<String> _tokens(String text) => normalizeWebQuery(text).split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word)).toSet();

const _domains = {'gate','beu','sbte','aku'};
const _categories = {'syllabus','pyq','notes','book','notification'};
const _branches = {'cse','ece','eee','civil','mechanical','electrical','aiml','it'};
const _bookAuthors = {'npbali','manishgoyal','rskhurmi','bsgrewal','vkmehta','bltheraja','rkbansal','jkgupta','aktheraja'};
bool _year(String word) => RegExp(r'^(19|20)\d{2}$').hasMatch(word);
bool _semester(String word) => RegExp(r'^semester[1-8]$').hasMatch(word);

int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  List<int>? before;
  for (var i = 1; i <= a.length; i++) {
    final current = <int>[i];
    for (var j = 1; j <= b.length; j++) {
      var cost = math.min(math.min(current[j-1]+1, previous[j]+1),
        previous[j-1] + (a[i-1] == b[j-1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i-1] == b[j-2] && a[i-2] == b[j-1]) {
        cost = math.min(cost, before![j-2]+1);
      }
      current.add(cost);
    }
    before = previous;
    previous = current;
  }
  return previous.last;
}

class _IndexedResource {
  _IndexedResource(this.resource) : title = _tokens(resource.title),
    words = _tokens([resource.title, resource.publisher, resource.tags, resource.type, resource.format].join(' ')),
    subjectWords = _tokens(resource.title + ' ' + (Uri.tryParse(resource.url)?.path ?? ''));
  final WebResource resource;
  final Set<String> title, words, subjectWords;
}

class _PrefixNode {
  final children = <int, _PrefixNode>{};
  String? word;
}

class _PrefixTrie {
  final root = _PrefixNode();

  void add(String word) {
    var node = root;
    for (final unit in word.codeUnits) {
      node = node.children.putIfAbsent(unit, _PrefixNode.new);
    }
    node.word = word;
  }

  void remove(String word) {
    var node = root;
    final path = <_PrefixNode>[root];
    for (final unit in word.codeUnits) {
      final child = node.children[unit];
      if (child == null) return;
      node = child;
      path.add(node);
    }
    node.word = null;
    for (var i = word.length; i > 0; i--) {
      if (path[i].word != null || path[i].children.isNotEmpty) break;
      path[i - 1].children.remove(word.codeUnitAt(i - 1));
    }
  }

  List<String> complete(String prefix) {
    var node = root;
    for (final unit in prefix.codeUnits) {
      final child = node.children[unit];
      if (child == null) return const [];
      node = child;
    }
    final out = <String>[];
    final pending = <_PrefixNode>[node];
    while (pending.isNotEmpty && out.length < 128) {
      final current = pending.removeLast();
      if (current.word != null) out.add(current.word!);
      pending.addAll(current.children.values);
    }
    return out;
  }
}

class WebResourceIndex {
  WebResourceIndex(List<WebResource> resources) {
    for (final resource in resources) { _upsert(resource); }
  }

  final _index = <String, _IndexedResource>{};
  final _postings = <String, Set<String>>{};
  final _frequency = <String, int>{};
  final _byLength = <int, Set<String>>{};
  final _trie = _PrefixTrie();
  final _corrections = <String, String>{};
  final _queryCache = <(String, WebFilter, String), List<WebResource>>{};
  List<WebResource>? _snapshot;
  int _totalTerms = 0;

  List<WebResource> get resources => _snapshot ??=
    List<WebResource>.unmodifiable(_index.values.map((row) => row.resource));

  void _unlink(_IndexedResource row) {
    _totalTerms -= row.words.length;
    for (final word in row.words) {
      final ids = _postings[word]!;
      ids.remove(row.resource.url);
      if (ids.isEmpty) {
        _postings.remove(word);
        _frequency.remove(word);
        _byLength[word.length]?.remove(word);
        _trie.remove(word);
      } else {
        _frequency[word] = ids.length;
      }
    }
  }

  void _upsert(WebResource resource) {
    final old = _index[resource.url];
    if (old != null) _unlink(old);
    final row = _IndexedResource(resource);
    _index[resource.url] = row;
    _totalTerms += row.words.length;
    for (final word in row.words) {
      final ids = _postings.putIfAbsent(word, () {
        _trie.add(word);
        (_byLength[word.length] ??= <String>{}).add(word);
        return <String>{};
      });
      ids.add(resource.url);
      _frequency[word] = ids.length;
    }
  }

  void applyChanges({Iterable<WebResource> upserts = const [],
    Iterable<String> removals = const []}) {
    var changed = false;
    for (final url in removals) {
      final old = _index.remove(url);
      if (old != null) { _unlink(old); changed = true; }
    }
    for (final resource in upserts) {
      if (_index[resource.url]?.resource.sameMetadata(resource) == true) continue;
      _upsert(resource);
      changed = true;
    }
    if (changed) {
      _snapshot = null;
      _queryCache.clear();
      _corrections.clear();
    }
  }

  Iterable<_IndexedResource> _candidates(Set<String> terms) {
    if (terms.isEmpty) return _index.values;
    final ids = <String>{};
    for (final term in terms) {
      ids.addAll(_postings[term] ?? const <String>{});
    }
    return ids.map((id) => _index[id]!);
  }

  List<String> completeQuery(String query, {int limit = 5}) {
    final match = RegExp(r'[a-zA-Z0-9]{2,32}$').firstMatch(query);
    if (match == null || (match.start > 0 &&
        RegExp(r'[a-zA-Z0-9]').hasMatch(query[match.start - 1]))) return const [];
    final prefix = match.group(0)!.toLowerCase();
    final context = _tokens(query.substring(0, match.start));
    final words = _trie.complete(prefix).where((w) => w != prefix &&
      !RegExp(r'^\d+$').hasMatch(w)).toList();
    int score(String word) {
      final ids = _postings[word]!;
      var related = 0;
      for (final term in context) {
        final other = _postings[term];
        if (other == null) continue;
        final smaller = ids.length <= other.length ? ids : other;
        final larger = identical(smaller, ids) ? other : ids;
        related += smaller.where(larger.contains).length;
      }
      return related * 4 + ids.length;
    }
    final scores = {for (final word in words) word: score(word)};
    words.sort((a,b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
    return words.take(limit).map((word) =>
      query.substring(0, match.start) + word).toList(growable: false);
  }

  String _correct(String term) {
    if (_frequency.containsKey(term) || _bookAuthors.contains(term) || _domains.contains(term) || _categories.contains(term) ||
        _branches.contains(term) || term == 'official' || term == 'pdf' ||
        term.length < 5 || term.length > 32 ||
        RegExp(r'\d').hasMatch(term)) return term;
    if (_corrections.length >= 256) _corrections.clear();
    return _corrections.putIfAbsent(term, () {
      var best = term, distance = term.length >= 8 ? 3 : 2, tied = false;
      final words = [
        for (var n = math.max(5, term.length - distance); n <= term.length + distance; n++)
          ...?_byLength[n],
      ];
      for (final word in words) {
        if ((word.length-term.length).abs() > distance || RegExp(r'\d').hasMatch(word)) continue;
        final next = _distance(term, word);
        if (next < distance) { best = word; distance = next; tied = false; }
        else if (next == distance && best != term && word != best) { tied = true; }
      }
      return tied ? term : best;
    });
  }

  Set<String> _queryTerms(String query, WebFilter filter) =>
    WebSearchQuery.parse(query).termsFor(filter, correct: _correct);

  double _weight(String term) {
    final idf = math.log(1 + (_index.length - (_frequency[term] ?? 0) + .5) /
        ((_frequency[term] ?? 0) + .5));
    return ((1 + idf.clamp(0, 3)) * (term == 'aptitude' ? 2.8 : 1)).toDouble();
  }

  // Relax only an explicit year, and include GATE's common aptitude syllabus.
  // Related PDFs are never counted as exact matches.
  List<WebResource> relatedPdfs(String query, WebFilter filter, {
    String preference = '', required List<WebResource> matches,
  }) {
    final terms = _queryTerms(query, filter);
    if (terms.any(_bookAuthors.contains)) return const [];
    final seen = matches.map((row) => row.identity).toSet();
    final candidates = <WebResource>[];
    void add(List<WebResource> rows) {
      for (final row in rows) {
        if (row.isPdf && seen.add(row.identity)) candidates.add(row);
      }
    }
    final years = terms.where(_year).toSet();
    final domain = terms.intersection(_domains);
    final subject = terms.intersection(_branches);
    if (domain.isEmpty || terms.length < 2) return const [];
    // General reference books are related resources, not official university publications.
    if ((terms.contains('book') || filter == WebFilter.book) && !terms.contains('official')) {
      final general = terms.difference({..._domains, ..._branches}).where((t) => !_semester(t) && !_year(t)).toSet();
      if (general.any((t) => !{'book','pdf','btech','engineering'}.contains(t))) {
        add(search(general.join(' '), WebFilter.book));
      }
    }
    if (years.isNotEmpty && (subject.isNotEmpty || terms.contains('aptitude') ||
        terms.any(_semester))) {
      final relaxed = terms.difference(years);
      // Keep university, branch, semester, type and official/PDF filters.
      add(search(relaxed.join(' '), filter, preference: preference));
    }
    if (domain.contains('gate') && subject.isNotEmpty &&
        (terms.contains('syllabus') || filter == WebFilter.syllabus) &&
        !terms.contains('aptitude')) {
      final aptitude = terms.difference(_branches)..add('aptitude');
      add(search(aptitude.join(' '), filter, preference: preference)
          .where((row) => _tokens(row.title + ' ' + row.tags).contains('aptitude')).toList());
    }
    final targetYear = years.map(int.parse).fold<int>(0, math.max);
    int yearOf(WebResource row) => _tokens(row.title).where(_year)
        .map(int.parse).fold<int>(0, math.max);
    candidates.sort((a,b) {
      final ay = yearOf(a), by = yearOf(b);
      if (targetYear != 0) {
        final distance = (ay-targetYear).abs().compareTo((by-targetYear).abs());
        if (distance != 0) return distance;
      }
      final sameBranch = subject.intersection(_tokens(b.title + ' ' + b.tags)).length
          .compareTo(subject.intersection(_tokens(a.title + ' ' + a.tags)).length);
      if (sameBranch != 0) return sameBranch;
      return by.compareTo(ay);
    });
    return candidates.take(20).toList(growable: false);
  }

  bool needsLive(String query, WebFilter filter, {String preference = '', List<WebResource>? ranked}) {
    final matches = ranked ?? search(query, filter, preference: preference);
    final terms = _queryTerms(query, filter)..removeAll({'pdf','official'});
    final specific = terms.any(_domains.contains) || WebSearchQuery.topicsOf(terms).isNotEmpty;
    final threshold = specific ? 3 : 5;
    final exactSyllabus = terms.contains('syllabus') && terms.any(_domains.contains) &&
        terms.any(_branches.contains) && (terms.any(_year) || terms.any(_semester));
    var exact = 0;
    for (final row in matches) {
      if (!row.isPdf) continue;
      final words = _IndexedResource(row).words;
      if (!terms.every(words.contains)) continue;
      if (exactSyllabus && row.official) return false;
      if (++exact >= threshold) return false;
    }
    return true;
  }

  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) {
    final key = (query, filter, preference);
    final cached = _queryCache.remove(key);
    if (cached != null) { _queryCache[key] = cached; return cached; }
    final result = List<WebResource>.unmodifiable(_search(query, filter, preference: preference));
    _queryCache[key] = result;
    if (_queryCache.length > 64) _queryCache.remove(_queryCache.keys.first);
    return result;
  }

  List<WebResource> _search(String query, WebFilter filter, {required String preference}) {
    final terms = _queryTerms(query, filter);
    if (terms.isEmpty) return const [];
    final pdf = terms.remove('pdf') || filter == WebFilter.pdf;
    final authors = terms.intersection(_bookAuthors);
    final bookIntent = authors.isNotEmpty || terms.contains('book') || filter == WebFilter.book;
    if (authors.isNotEmpty && !WebSearchQuery.isCategory(filter) && !terms.any(_categories.contains)) terms.add('book');
    final official = terms.remove('official') || filter == WebFilter.official;
    final preferred = _tokens(preference);
    final subjectTerms = WebSearchQuery.topicsOf(terms);
    final requestedCategories = terms.intersection(_categories);
    final requiredContext = terms.where((term) => _domains.contains(term) || _year(term) || _semester(term)).toList();
    final results = <({WebResource resource, double score})>[];
    final avgLength = _index.isEmpty ? 1.0 : _totalTerms / _index.length;
    final weights = {for (final term in terms) term: _weight(term)};
    for (final row in _candidates(terms)) {
      final resource = row.resource;
      final authorMatch = authors.isNotEmpty && authors.every(row.words.contains);
      // On All/Books an exact author catalogue is useful even if no free PDF exists.
      if ((pdf && !resource.isPdf && !(authorMatch && filter != WebFilter.pdf && resource.type == 'book')) ||
          (official && !resource.official)) continue;
      if (authors.isNotEmpty && !authorMatch) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book].contains(filter) &&
          resource.type != filter.name) continue;
      final referenceBook = bookIntent && resource.type == 'book';
      final topicalBook = referenceBook && subjectTerms.isNotEmpty;
      final topicalNotes = resource.generalNotes && subjectTerms.isNotEmpty && !official;
      final generalReference = topicalBook || topicalNotes;
      // With only a semester, do not claim unrelated textbooks match it.
      // General subject references can ignore institution/semester, but still
      // need a real topical or author match.
      if (requiredContext.any((term) => !row.words.contains(term) &&
          !(generalReference && (_domains.contains(term) || _semester(term))) &&
          !(referenceBook && term == 'gate' && terms.any(_branches.contains) && !terms.any(_semester)))) continue;
      if (requestedCategories.isNotEmpty && !requestedCategories.contains(resource.type)) continue;
      final sharedAptitude = terms.contains('gate') && terms.contains('aptitude') &&
          row.words.contains('gate') && row.words.contains('aptitude');
      final commonFirstYear = resource.publisher == 'NotesNav' &&
          row.words.contains('firstyear') && (terms.contains('semester1') || terms.contains('semester2'));
      if (!generalReference && !sharedAptitude && !commonFirstYear && terms.any((term) => _branches.contains(term) &&
          !row.words.contains(term))) continue;
      final matched = terms.where(row.words.contains).toList();
      final sameGateBranchSyllabus = terms.contains('gate') && terms.contains('aptitude') &&
          resource.type == 'syllabus' && terms.any(_branches.contains) &&
          terms.where(_branches.contains).every(row.words.contains);
      // A source's branch-wide tags (e.g. IoT) cannot turn a DBMS paper into an IoT paper.
      final topicalWords = resource.generalNotes && resource.url.endsWith('/notes') ? row.words :
        resource.type == 'pyq' || resource.type == 'notes' ? row.subjectWords : row.words;
      if (resource.generalNotes && requiredContext.isNotEmpty && subjectTerms.isEmpty) continue;
      if (topicalNotes && !subjectTerms.every((term) => topicalWords.contains(term) || row.words.contains(term))) continue;
      if (subjectTerms.isNotEmpty && !subjectTerms.any((term) => topicalWords.contains(term) ||
          (RegExp(r'^\d{5,}$').hasMatch(term) && row.words.contains(term))) && !sameGateBranchSyllabus) continue;
      if (referenceBook && subjectTerms.isEmpty && terms.any(_semester) &&
          !terms.where(_semester).every(row.words.contains)) continue;
      final requiredTerms = generalReference ? terms.where((t) => !_domains.contains(t) && !_branches.contains(t) && !_semester(t)).toSet() : terms;
      if (requiredTerms.isNotEmpty && (matched.isEmpty || matched.where(requiredTerms.contains).length * 2 < requiredTerms.length)) continue;
      var score = matched.fold<double>(0, (sum, term) => sum +
          weights[term]! * (row.title.contains(term) ? 3 : 1.5));
      // BM25-style length normalization, using the metadata's binary terms.
      final lengthNorm = 1.2 * (.25 + .75 * row.words.length / math.max(1.0, avgLength));
      for (final term in matched) {
        final df = _frequency[term] ?? 0;
        final idf = math.log(1 + (_index.length - df + .5) / (df + .5));
        final tf = row.title.contains(term) ? 2.0 : 1.0;
        score += .35 * idf * tf * 2.2 / (tf + lengthNorm);
      }
      score += terms.isEmpty ? 0.0 : 6 * matched.length / terms.length;
      if (resource.isPdf) score += 1.2;
      if (resource.official) score += 1;
      if (topicalNotes && requiredContext.any((term) => !row.words.contains(term))) score -= 8;
      for (final term in preferred) {
        if ((_domains.contains(term) || _branches.contains(term) || _semester(term)) &&
            row.words.contains(term)) score += 0.6;
      }
      results.add((resource: resource, score: score));
    }
    results.sort((a,b) {
      if (authors.isNotEmpty) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
      }
      if (a.resource.isPdf != b.resource.isPdf) return a.resource.isPdf ? -1 : 1;
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      final title = a.resource.title.compareTo(b.resource.title);
      return title != 0 ? title : a.resource.url.compareTo(b.resource.url);
    });
    final pdfSources = {for (final row in results) if (row.resource.isPdf) row.resource.sourceUrl};
    final seen = <String>{};
    return results.where((row) => (row.resource.isPdf || !pdfSources.contains(row.resource.url)) &&
        seen.add(row.resource.identity))
      .map((row) => row.resource).toList(growable: false);
  }
}

WebResourceIndex decodeWebIndex(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map || raw['version'] != 1 || raw['resources'] is! List) {
    throw const FormatException('Invalid resource index');
  }
  final seen = <String>{};
  final items = <WebResource>[];
  for (final value in (raw['resources'] as List).take(8000)) {
    final item = WebResource.fromJson(value);
    if (item != null && seen.add(item.url)) items.add(item);
  }
  if (items.isEmpty) throw const FormatException('Empty resource index');
  return WebResourceIndex(items);
}

class WebResourceService {
  static final instance = WebResourceService();
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v2';
  static const _stampKey = 'public_education_index_stamp_v2';
  static const _maxBytes = 6 * 1024 * 1024;
  static const _liveKey = 'public_education_discovered_v1';
  static const _liveLimit = 1500;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;
  final _live = _LiveWebLookup();
  final _discovered = <String, WebResource>{};
  Future<void>? _discoveryLoad;
  bool _discoveryDirty = false;
  Future<void> _writeTail = Future<void>.value();
  WebResourceIndex? _merged, _mergedBase;
  int _discoveryRevision = 0, _mergedRevision = -1;
  static const _liveStampKey = 'public_education_live_refresh_v1';
  static const _liveRefreshInterval = Duration(hours: 24);

  String _refreshKey(String query, WebFilter filter) =>
    sha256.convert(utf8.encode('${filter.name}|${normalizeWebQuery(query)}')).toString();

  Future<bool> liveRefreshDue(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map;
      final stamp = stamps[_refreshKey(query, filter)];
      if (stamp is! int) return true;
      final age = DateTime.now().millisecondsSinceEpoch - stamp;
      return age < 0 || age >= _liveRefreshInterval.inMilliseconds;
    } catch (_) { return true; }
  }

  Future<void> _markLiveRefresh(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} :
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now().millisecondsSinceEpoch;
      stamps.removeWhere((_, value) => value is! int || now - value >= _liveRefreshInterval.inMilliseconds);
      final key = _refreshKey(query, filter);
      stamps.remove(key);
      stamps[key] = now;
      while (stamps.length > 256) { stamps.remove(stamps.keys.first); }
      await prefs.setString(_liveStampKey, jsonEncode(stamps));
    } catch (_) {}
  }

  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    await _loadDiscovered();
    var found = false;
    await for (final batch in _live.searchBatches(query, filter)) {
      if (batch.isEmpty) continue;
      found = true;
      await cacheLiveResources(batch);
      yield batch;
    }
    if (found) await _markLiveRefresh(query, filter);
  }

  /// Persist changed public resource metadata before publishing each batch.
  Future<void> cacheLiveResources(List<WebResource> batch) async {
    await _loadDiscovered();
    var changed = false;
    for (final row in batch) {
      if (!WebResource.validUrl(row.url) || !WebResource.validUrl(row.sourceUrl)) continue;
      final old = _discovered[row.url];
      final next = old == null ? row : WebResource.newer(old, row);
      if (old != null && old.sameMetadata(next)) continue;
      _discovered.remove(row.url);
      _discovered[row.url] = next;
      changed = true;
    }
    while (_discovered.length > _liveLimit) {
      _discovered.remove(_discovered.keys.first);
      changed = true;
    }
    if (changed) {
      _discoveryRevision++;
      _discoveryDirty = true;
    }
    if (!_discoveryDirty) return;
    final write = _writeTail.then((_) => _writeDiscovered());
    _writeTail = write;
    await write;
  }

  Future<void> _loadDiscovered() => _discoveryLoad ??= _readDiscovered();

  Future<void> _readDiscovered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveKey);
      if (raw != null && raw.length <= _maxBytes) {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final value in rows.take(_liveLimit)) {
            final row = WebResource.fromJson(value);
            if (row != null) _discovered[row.url] = row;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _writeDiscovered() async {
    if (!_discoveryDirty) return;
    final revision = _discoveryRevision;
    final rows = _discovered.values.toList();
    try {
      final text = await compute(_encodeDiscovered, rows);
      final prefs = await SharedPreferences.getInstance();
      if (text.length <= _maxBytes && await prefs.setString(_liveKey, text)) {
        if (revision == _discoveryRevision) _discoveryDirty = false;
      }
    } catch (_) {
      // Keep the in-memory discoveries and retry on a subsequent batch.
    }
  }

  Future<WebResourceIndex> _withDiscovered(WebResourceIndex base) async {
    await _loadDiscovered();
    if (_discovered.isEmpty) return base;
    if (identical(_mergedBase, base) && _mergedRevision == _discoveryRevision && _merged != null) {
      return _merged!;
    }
    final revision = _discoveryRevision;
    final combined = <String, WebResource>{for (final row in base.resources) row.url: row};
    for (final row in _discovered.values) {
      final old = combined[row.url];
      combined[row.url] = old == null ? row : WebResource.newer(old, row);
    }
    final merged = await compute(_mergePublicResources, combined.values.toList());
    if (revision == _discoveryRevision) {
      _mergedBase = base;
      _mergedRevision = revision;
      _merged = merged;
    }
    return merged;
  }

  Future<List<WebResource>> liveSearch(String query, WebFilter filter) async {
    final found = <String, WebResource>{};
    await for (final batch in liveSearchBatches(query, filter)) {
      for (final row in batch) { found[row.url] = row; }
    }
    return found.values.toList();
  }

  Future<WebResourceIndex> load() async {
    final base = _memory ?? await (_loading ??= _read().whenComplete(() => _loading = null));
    return _withDiscovered(base);
  }

  Future<WebResourceIndex> _read() async {
    final seed = await rootBundle.loadString(_asset);
    final bundled = await compute(decodeWebIndex, seed);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        final combined = <String, WebResource>{
          for (final row in bundled.resources) row.url: row,
          for (final row in index.resources) row.url: row,
        };
        final merged = await compute(_mergePublicResources, combined.values.toList());
        _memory = merged;
        return merged;
      }
    } catch (_) {
      // Use the bundled index when the downloaded copy is unavailable.
    }
    _memory = bundled;
    return bundled;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(minutes: 5)) return null;
    _attempted = now;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stamp = prefs.getInt(_stampKey) ?? 0;
      if (now.millisecondsSinceEpoch - stamp < const Duration(hours: 24).inMilliseconds) return null;
      final response = await client.send(http.Request('GET', _endpoint)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || (response.contentLength ?? 0) > _maxBytes) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _maxBytes) throw const FormatException('Index too large');
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final index = await compute(decodeWebIndex, text);
      await prefs.setString(_cacheKey, text);
      await prefs.setInt(_stampKey, now.millisecondsSinceEpoch);
      _memory = index;
      return await _withDiscovered(index);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

WebResourceIndex _mergePublicResources(List<WebResource> rows) => WebResourceIndex(rows);

String _encodeDiscovered(List<WebResource> rows) => jsonEncode([
  for (final row in rows) {
    'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
    'publisher': row.publisher, 'official': row.official, 'type': row.type,
    'format': row.format, 'tags': row.tags, if (row.checkedAt != null) 'checkedAt': row.checkedAt,
  }
]);
).hasMatch(w)).toList();
    int score(String word) {
      final ids = _postings[word]!;
      var related = 0;
      for (final term in context) {
        final other = _postings[term];
        if (other == null) continue;
        final smaller = ids.length <= other.length ? ids : other;
        final larger = identical(smaller, ids) ? other : ids;
        related += smaller.where(larger.contains).length;
      }
      return related * 4 + ids.length;
    }
    final scores = {for (final word in words) word: score(word)};
    words.sort((a,b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
    return words.take(limit).map((word) =>
      query.substring(0, match.start) + word).toList(growable: false);
  }

  String _correct(String term) {
    if (_frequency.containsKey(term) || _bookAuthors.contains(term) || _domains.contains(term) || _categories.contains(term) ||
        _branches.contains(term) || term == 'official' || term == 'pdf' ||
        term.length < 5 || term.length > 32 ||
        RegExp(r'\d').hasMatch(term)) return term;
    if (_corrections.length >= 256) _corrections.clear();
    return _corrections.putIfAbsent(term, () {
      var best = term, distance = term.length >= 8 ? 3 : 2, tied = false;
      final words = [
        for (var n = math.max(5, term.length - distance); n <= term.length + distance; n++)
          ...?_byLength[n],
      ];
      for (final word in words) {
        if ((word.length-term.length).abs() > distance || RegExp(r'\d').hasMatch(word)) continue;
        final next = _distance(term, word);
        if (next < distance) { best = word; distance = next; tied = false; }
        else if (next == distance && best != term && word != best) { tied = true; }
      }
      return tied ? term : best;
    });
  }

  Set<String> _queryTerms(String query, WebFilter filter) =>
    WebSearchQuery.parse(query).termsFor(filter, correct: _correct);

  double _weight(String term) {
    final idf = math.log(1 + (_index.length - (_frequency[term] ?? 0) + .5) /
        ((_frequency[term] ?? 0) + .5));
    return ((1 + idf.clamp(0, 3)) * (term == 'aptitude' ? 2.8 : 1)).toDouble();
  }

  // Relax only an explicit year, and include GATE's common aptitude syllabus.
  // Related PDFs are never counted as exact matches.
  List<WebResource> relatedPdfs(String query, WebFilter filter, {
    String preference = '', required List<WebResource> matches,
  }) {
    final terms = _queryTerms(query, filter);
    if (terms.any(_bookAuthors.contains)) return const [];
    final seen = matches.map((row) => row.identity).toSet();
    final candidates = <WebResource>[];
    void add(List<WebResource> rows) {
      for (final row in rows) {
        if (row.isPdf && seen.add(row.identity)) candidates.add(row);
      }
    }
    final years = terms.where(_year).toSet();
    final domain = terms.intersection(_domains);
    final subject = terms.intersection(_branches);
    if (domain.isEmpty || terms.length < 2) return const [];
    // General reference books are related resources, not official university publications.
    if ((terms.contains('book') || filter == WebFilter.book) && !terms.contains('official')) {
      final general = terms.difference({..._domains, ..._branches}).where((t) => !_semester(t) && !_year(t)).toSet();
      if (general.any((t) => !{'book','pdf','btech','engineering'}.contains(t))) {
        add(search(general.join(' '), WebFilter.book));
      }
    }
    if (years.isNotEmpty && (subject.isNotEmpty || terms.contains('aptitude') ||
        terms.any(_semester))) {
      final relaxed = terms.difference(years);
      // Keep university, branch, semester, type and official/PDF filters.
      add(search(relaxed.join(' '), filter, preference: preference));
    }
    if (domain.contains('gate') && subject.isNotEmpty &&
        (terms.contains('syllabus') || filter == WebFilter.syllabus) &&
        !terms.contains('aptitude')) {
      final aptitude = terms.difference(_branches)..add('aptitude');
      add(search(aptitude.join(' '), filter, preference: preference)
          .where((row) => _tokens(row.title + ' ' + row.tags).contains('aptitude')).toList());
    }
    final targetYear = years.map(int.parse).fold<int>(0, math.max);
    int yearOf(WebResource row) => _tokens(row.title).where(_year)
        .map(int.parse).fold<int>(0, math.max);
    candidates.sort((a,b) {
      final ay = yearOf(a), by = yearOf(b);
      if (targetYear != 0) {
        final distance = (ay-targetYear).abs().compareTo((by-targetYear).abs());
        if (distance != 0) return distance;
      }
      final sameBranch = subject.intersection(_tokens(b.title + ' ' + b.tags)).length
          .compareTo(subject.intersection(_tokens(a.title + ' ' + a.tags)).length);
      if (sameBranch != 0) return sameBranch;
      return by.compareTo(ay);
    });
    return candidates.take(20).toList(growable: false);
  }

  bool needsLive(String query, WebFilter filter, {String preference = '', List<WebResource>? ranked}) {
    final matches = ranked ?? search(query, filter, preference: preference);
    final terms = _queryTerms(query, filter)..removeAll({'pdf','official'});
    final specific = terms.any(_domains.contains) || WebSearchQuery.topicsOf(terms).isNotEmpty;
    final threshold = specific ? 3 : 5;
    final exactSyllabus = terms.contains('syllabus') && terms.any(_domains.contains) &&
        terms.any(_branches.contains) && (terms.any(_year) || terms.any(_semester));
    var exact = 0;
    for (final row in matches) {
      if (!row.isPdf) continue;
      final words = _IndexedResource(row).words;
      if (!terms.every(words.contains)) continue;
      if (exactSyllabus && row.official) return false;
      if (++exact >= threshold) return false;
    }
    return true;
  }

  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) {
    final key = (query, filter, preference);
    final cached = _queryCache.remove(key);
    if (cached != null) { _queryCache[key] = cached; return cached; }
    final result = List<WebResource>.unmodifiable(_search(query, filter, preference: preference));
    _queryCache[key] = result;
    if (_queryCache.length > 64) _queryCache.remove(_queryCache.keys.first);
    return result;
  }

  List<WebResource> _search(String query, WebFilter filter, {required String preference}) {
    final terms = _queryTerms(query, filter);
    if (terms.isEmpty) return const [];
    final pdf = terms.remove('pdf') || filter == WebFilter.pdf;
    final authors = terms.intersection(_bookAuthors);
    final bookIntent = authors.isNotEmpty || terms.contains('book') || filter == WebFilter.book;
    if (authors.isNotEmpty && !WebSearchQuery.isCategory(filter) && !terms.any(_categories.contains)) terms.add('book');
    final official = terms.remove('official') || filter == WebFilter.official;
    final preferred = _tokens(preference);
    final subjectTerms = WebSearchQuery.topicsOf(terms);
    final requestedCategories = terms.intersection(_categories);
    final requiredContext = terms.where((term) => _domains.contains(term) || _year(term) || _semester(term)).toList();
    final results = <({WebResource resource, double score})>[];
    final avgLength = _index.isEmpty ? 1.0 : _totalTerms / _index.length;
    final weights = {for (final term in terms) term: _weight(term)};
    for (final row in _candidates(terms)) {
      final resource = row.resource;
      final authorMatch = authors.isNotEmpty && authors.every(row.words.contains);
      // On All/Books an exact author catalogue is useful even if no free PDF exists.
      if ((pdf && !resource.isPdf && !(authorMatch && filter != WebFilter.pdf && resource.type == 'book')) ||
          (official && !resource.official)) continue;
      if (authors.isNotEmpty && !authorMatch) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book].contains(filter) &&
          resource.type != filter.name) continue;
      final referenceBook = bookIntent && resource.type == 'book';
      final topicalBook = referenceBook && subjectTerms.isNotEmpty;
      final topicalNotes = resource.generalNotes && subjectTerms.isNotEmpty && !official;
      final generalReference = topicalBook || topicalNotes;
      // With only a semester, do not claim unrelated textbooks match it.
      // General subject references can ignore institution/semester, but still
      // need a real topical or author match.
      if (requiredContext.any((term) => !row.words.contains(term) &&
          !(generalReference && (_domains.contains(term) || _semester(term))) &&
          !(referenceBook && term == 'gate' && terms.any(_branches.contains) && !terms.any(_semester)))) continue;
      if (requestedCategories.isNotEmpty && !requestedCategories.contains(resource.type)) continue;
      final sharedAptitude = terms.contains('gate') && terms.contains('aptitude') &&
          row.words.contains('gate') && row.words.contains('aptitude');
      final commonFirstYear = resource.publisher == 'NotesNav' &&
          row.words.contains('firstyear') && (terms.contains('semester1') || terms.contains('semester2'));
      if (!generalReference && !sharedAptitude && !commonFirstYear && terms.any((term) => _branches.contains(term) &&
          !row.words.contains(term))) continue;
      final matched = terms.where(row.words.contains).toList();
      final sameGateBranchSyllabus = terms.contains('gate') && terms.contains('aptitude') &&
          resource.type == 'syllabus' && terms.any(_branches.contains) &&
          terms.where(_branches.contains).every(row.words.contains);
      // A source's branch-wide tags (e.g. IoT) cannot turn a DBMS paper into an IoT paper.
      final topicalWords = resource.generalNotes && resource.url.endsWith('/notes') ? row.words :
        resource.type == 'pyq' || resource.type == 'notes' ? row.subjectWords :
        resource.type == 'book' && !resource.verifiedBook
          ? {...row.subjectWords, ..._tokens(resource.publisher),
            if (row.subjectWords.any({'calculus','algebra','trigonometry','geometry','statistics'}.contains)) 'mathematics',
            if (row.subjectWords.contains('algorithms') || row.subjectWords.contains('dsa')) 'dsa',
            if (row.subjectWords.contains('database')) 'dbms'}
          : row.words;
      if (resource.type == 'book' && subjectTerms.isNotEmpty) {
        // Source-wide tags alone cannot make an exam, chapter or unrelated page a textbook.
        final topics = subjectTerms.where((term) => !_bookAuthors.contains(term)).toSet();
        if (topics.isNotEmpty && !topics.every(topicalWords.contains)) continue;
      }
      if (resource.generalNotes && requiredContext.isNotEmpty && subjectTerms.isEmpty) continue;
      if (topicalNotes && !subjectTerms.every((term) => topicalWords.contains(term) || row.words.contains(term))) continue;
      if (subjectTerms.isNotEmpty && !subjectTerms.any((term) => topicalWords.contains(term) ||
          (RegExp(r'^\d{5,}$').hasMatch(term) && row.words.contains(term))) && !sameGateBranchSyllabus) continue;
      if (referenceBook && subjectTerms.isEmpty && terms.any(_semester) &&
          !terms.where(_semester).every(row.words.contains)) continue;
      final requiredTerms = generalReference ? terms.where((t) => !_domains.contains(t) && !_branches.contains(t) && !_semester(t)).toSet() : terms;
      if (requiredTerms.isNotEmpty && (matched.isEmpty || matched.where(requiredTerms.contains).length * 2 < requiredTerms.length)) continue;
      var score = matched.fold<double>(0, (sum, term) => sum +
          weights[term]! * (row.title.contains(term) ? 3 : 1.5));
      // BM25-style length normalization, using the metadata's binary terms.
      final lengthNorm = 1.2 * (.25 + .75 * row.words.length / math.max(1.0, avgLength));
      for (final term in matched) {
        final df = _frequency[term] ?? 0;
        final idf = math.log(1 + (_index.length - df + .5) / (df + .5));
        final tf = row.title.contains(term) ? 2.0 : 1.0;
        score += .35 * idf * tf * 2.2 / (tf + lengthNorm);
      }
      score += terms.isEmpty ? 0.0 : 6 * matched.length / terms.length;
      if (resource.isPdf) score += 1.2;
      if (resource.verifiedBook) score += 12;
      if (resource.official) score += 1;
      if (topicalNotes && requiredContext.any((term) => !row.words.contains(term))) score -= 8;
      for (final term in preferred) {
        if ((_domains.contains(term) || _branches.contains(term) || _semester(term)) &&
            row.words.contains(term)) score += 0.6;
      }
      results.add((resource: resource, score: score));
    }
    results.sort((a,b) {
      if (bookIntent || authors.isNotEmpty) {
        final verified = (b.resource.verifiedBook ? 1 : 0).compareTo(a.resource.verifiedBook ? 1 : 0);
        if (verified != 0) return verified;
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
      }
      if (a.resource.isPdf != b.resource.isPdf) return a.resource.isPdf ? -1 : 1;
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      final title = a.resource.title.compareTo(b.resource.title);
      return title != 0 ? title : a.resource.url.compareTo(b.resource.url);
    });
    final pdfSources = {for (final row in results) if (row.resource.isPdf) row.resource.sourceUrl};
    final seen = <String>{};
    return results.where((row) => (row.resource.isPdf || !pdfSources.contains(row.resource.url)) &&
        seen.add(row.resource.identity))
      .map((row) => row.resource).toList(growable: false);
  }
}

WebResourceIndex decodeWebIndex(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map || raw['version'] != 1 || raw['resources'] is! List) {
    throw const FormatException('Invalid resource index');
  }
  final seen = <String>{};
  final items = <WebResource>[];
  for (final value in (raw['resources'] as List).take(40000)) {
    final item = WebResource.fromJson(value);
    if (item != null && seen.add(item.url)) items.add(item);
  }
  if (items.isEmpty) throw const FormatException('Empty resource index');
  return WebResourceIndex(items);
}

class WebResourceService {
  static final instance = WebResourceService();
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v2';
  static const _stampKey = 'public_education_index_stamp_v2';
  static const _maxBytes = 24 * 1024 * 1024;
  static const _liveKey = 'public_education_discovered_v1';
  static const liveLimit = 10000;
  static const _liveLimit = liveLimit;
  WebResourceIndex? _bookCatalog;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;
  final _live = _LiveWebLookup();
  final _discovered = <String, WebResource>{};
  Future<void>? _discoveryLoad;
  bool _discoveryDirty = false;
  Future<void> _writeTail = Future<void>.value();
  WebResourceIndex? _merged, _mergedBase;
  int _discoveryRevision = 0, _mergedRevision = -1;
  static const _liveStampKey = 'public_education_live_refresh_v1';
  static const _liveRefreshInterval = Duration(hours: 24);

  String _refreshKey(String query, WebFilter filter) =>
    sha256.convert(utf8.encode('${filter.name}|${normalizeWebQuery(query)}')).toString();

  Future<bool> liveRefreshDue(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map;
      final stamp = stamps[_refreshKey(query, filter)];
      if (stamp is! int) return true;
      final age = DateTime.now().millisecondsSinceEpoch - stamp;
      return age < 0 || age >= _liveRefreshInterval.inMilliseconds;
    } catch (_) { return true; }
  }

  Future<void> _markLiveRefresh(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} :
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now().millisecondsSinceEpoch;
      stamps.removeWhere((_, value) => value is! int || now - value >= _liveRefreshInterval.inMilliseconds);
      final key = _refreshKey(query, filter);
      stamps.remove(key);
      stamps[key] = now;
      while (stamps.length > 256) { stamps.remove(stamps.keys.first); }
      await prefs.setString(_liveStampKey, jsonEncode(stamps));
    } catch (_) {}
  }

  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    await _loadDiscovered();
    var found = false;
    await for (final batch in _live.searchBatches(query, filter)) {
      if (batch.isEmpty) continue;
      found = true;
      await cacheLiveResources(batch);
      yield batch;
    }
    if (found) await _markLiveRefresh(query, filter);
  }

  /// Persist changed public resource metadata before publishing each batch.
  Future<void> cacheLiveResources(List<WebResource> batch) async {
    await _loadDiscovered();
    var changed = false;
    for (final row in batch) {
      if (!row.indexable || !WebResource.validUrl(row.url) || !WebResource.validUrl(row.sourceUrl)) continue;
      final old = _discovered[row.url];
      final next = old == null ? row : WebResource.newer(old, row);
      if (old != null && old.sameMetadata(next)) continue;
      _discovered.remove(row.url);
      _discovered[row.url] = next;
      changed = true;
    }
    while (_discovered.length > _liveLimit) {
      _discovered.remove(_discovered.keys.first);
      changed = true;
    }
    if (changed) {
      _discoveryRevision++;
      _discoveryDirty = true;
    }
    if (!_discoveryDirty) return;
    final write = _writeTail.then((_) => _writeDiscovered());
    _writeTail = write;
    await write;
  }

  Future<void> _loadDiscovered() => _discoveryLoad ??= _readDiscovered();

  Future<void> _readDiscovered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveKey);
      if (raw != null && raw.length <= _maxBytes) {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final value in rows.take(_liveLimit)) {
            final row = WebResource.fromJson(value);
            if (row != null) _discovered[row.url] = row;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _writeDiscovered() async {
    if (!_discoveryDirty) return;
    final revision = _discoveryRevision;
    final rows = _discovered.values.toList();
    try {
      final text = await compute(_encodeDiscovered, rows);
      final prefs = await SharedPreferences.getInstance();
      if (text.length <= _maxBytes && await prefs.setString(_liveKey, text)) {
        if (revision == _discoveryRevision) _discoveryDirty = false;
      }
    } catch (_) {
      // Keep the in-memory discoveries and retry on a subsequent batch.
    }
  }

  Future<WebResourceIndex> _withDiscovered(WebResourceIndex base) async {
    await _loadDiscovered();
    if (_discovered.isEmpty) return base;
    if (identical(_mergedBase, base) && _mergedRevision == _discoveryRevision && _merged != null) {
      return _merged!;
    }
    final revision = _discoveryRevision;
    final combined = <String, WebResource>{for (final row in base.resources) row.url: row};
    for (final row in _discovered.values) {
      final old = combined[row.url];
      combined[row.url] = old == null ? row : WebResource.newer(old, row);
    }
    final merged = await compute(_mergePublicResources, combined.values.toList());
    if (revision == _discoveryRevision) {
      _mergedBase = base;
      _mergedRevision = revision;
      _merged = merged;
    }
    return merged;
  }

  Future<List<WebResource>> liveSearch(String query, WebFilter filter) async {
    final found = <String, WebResource>{};
    await for (final batch in liveSearchBatches(query, filter)) {
      for (final row in batch) { found[row.url] = row; }
    }
    return found.values.toList();
  }

  Future<WebResourceIndex> load() async {
    final base = _memory ?? await (_loading ??= _read().whenComplete(() => _loading = null));
    return _withDiscovered(base);
  }

  Future<WebResourceIndex> _read() async {
    final seed = await rootBundle.loadString(_asset);
    final base = await compute(decodeWebIndex, seed);
    final catalog = _bookCatalog ??= await compute(decodeWebIndex,
      await rootBundle.loadString('assets/education_search/books.json'));
    final bundled = await compute(_mergePublicResources, [...base.resources, ...catalog.resources]);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        final combined = <String, WebResource>{
          for (final row in bundled.resources) row.url: row,
          for (final row in index.resources) row.url: row,
          for (final row in catalog.resources) row.url: row,
        };
        final merged = await compute(_mergePublicResources, combined.values.toList());
        _memory = merged;
        return merged;
      }
    } catch (_) {
      // Use the bundled index when the downloaded copy is unavailable.
    }
    _memory = bundled;
    return bundled;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(minutes: 5)) return null;
    _attempted = now;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stamp = prefs.getInt(_stampKey) ?? 0;
      if (now.millisecondsSinceEpoch - stamp < const Duration(hours: 24).inMilliseconds) return null;
      final response = await client.send(http.Request('GET', _endpoint)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || (response.contentLength ?? 0) > _maxBytes) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _maxBytes) throw const FormatException('Index too large');
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final index = await compute(decodeWebIndex, text);
      await prefs.setString(_cacheKey, text);
      await prefs.setInt(_stampKey, now.millisecondsSinceEpoch);
      final combined = <String, WebResource>{
        for (final row in index.resources) row.url: row,
        for (final row in _bookCatalog?.resources ?? const <WebResource>[]) row.url: row,
      };
      final merged = await compute(_mergePublicResources, combined.values.toList());
      _memory = merged;
      return await _withDiscovered(merged);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

WebResourceIndex _mergePublicResources(List<WebResource> rows) => WebResourceIndex(rows);

String _encodeDiscovered(List<WebResource> rows) => jsonEncode([
  for (final row in rows) {
    'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
    'publisher': row.publisher, 'official': row.official, 'type': row.type,
    'format': row.format, 'tags': row.tags, if (row.checkedAt != null) 'checkedAt': row.checkedAt,
  }
]);
).hasMatch(titleText.trim())) return false;
    return true;
  }
  WebResource withCheckedAt(String stamp) => WebResource(
    title: title, url: url, sourceUrl: sourceUrl, publisher: publisher,
    official: official, type: type, format: format, tags: tags, checkedAt: stamp);

  bool sameMetadata(WebResource other) => title == other.title && url == other.url &&
    sourceUrl == other.sourceUrl && publisher == other.publisher && official == other.official &&
    type == other.type && format == other.format && tags == other.tags && checkedAt == other.checkedAt;

  static WebResource newer(WebResource old, WebResource next) {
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
        !['pdf', 'page'].contains(format) ||
        !['syllabus', 'pyq', 'notes', 'book', 'notification', 'other'].contains(type)) return null;
    return WebResource(title: title, url: url, sourceUrl: source,
      publisher: publisher, official: raw['official'] == true, type: type,
      format: format, tags: field('tags'), checkedAt: field('checkedAt').isEmpty ? null : field('checkedAt'));
  }

  PdfNote asNote() {
    if (!isPdf) throw StateError('Not a PDF');
    return PdfNote(id: 'web-' + sha256.convert(utf8.encode(url)).toString(), title: title,
      filePath: url, isPyq: type == 'pyq', subjectId: 'external-web',
      subjectName: 'Web resources', semesterId: 'external', semesterName: 'External');
  }
}

final _stopWords = {'a','an','the','for','of','in','on','from','and','please','find','get','give','me',
  'download','view','show','latest','free','original','actual','paper','papers','resource','resources','all'};

String normalizeWebQuery(String value) => value.toLowerCase()
  .replaceAll(RegExp(r'\bn\s*\.?\s*p\s*\.?\s*bali\b|\bnpbali\b'), 'npbali')
  .replaceAll(RegExp(r'\bmanish\s+goyal\b'), 'manishgoyal')
  .replaceAll(RegExp(r'\br\s*\.?\s*s\s*\.?\s*(?:khurmi|kurmi|krumi)\b'), 'rskhurmi')
  .replaceAll(RegExp(r'\bb\s*\.?\s*s\s*\.?\s*grewal\b'), 'bsgrewal')
  .replaceAll(RegExp(r'\bv\s*\.?\s*k\s*\.?\s*mehta\b'), 'vkmehta')
  .replaceAll(RegExp(r'\bb\s*\.?\s*l\s*\.?\s*theraja\b'), 'bltheraja')
  .replaceAll(RegExp(r'\br\s*\.?\s*k\s*\.?\s*bansal\b'), 'rkbansal')
  .replaceAll(RegExp(r'\bj\s*\.?\s*k\s*\.?\s*gupta\b'), 'jkgupta')
  .replaceAll(RegExp(r'\ba\s*\.?\s*k\s*\.?\s*theraja\b'), 'aktheraja')
  .replaceAll(RegExp(r'\bmath(?:s)?\b'), 'mathematics')
  .replaceAll(RegExp(r'\bmech\b'), 'mechanical')
  .replaceAll(RegExp(r'\bc\+\+|\bcplusplus\b'), 'cpp')
  .replaceAll(RegExp(r'\bc#'), 'csharp')
  .replaceAll(RegExp(r'\bnext[. ]?js\b'), 'nextjs')
  .replaceAll(RegExp(r'\bnode[. ]?js\b'), 'nodejs')
  .replaceAll(RegExp(r'\btextbooks?\b|\bbooks\b'), 'book')
  .replaceAllMapped(RegExp(r'\b(engineering\s+)?(math(?:s|ematics)?|physics)\s*(?:[- ]\s*)?(iii|ii|i)\b'), (m) => (m[1] ?? '') + m[2]! + ' ' + (m[3] == 'iii' ? '3' : m[3] == 'ii' ? '2' : '1'))
  .replaceAll(RegExp(r'\bmaths?\b'), 'mathematics')
  .replaceAll(RegExp(r'\boperating systems?\b'), 'os')
  .replaceAll(RegExp(r'\bcomputer organization\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\bcomputer organisation\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\binternet\s+of\s+things\b|\bi\s*\.\s*o\s*\.\s*t\b'), 'iot')
  .replaceAll(RegExp(r'\bdatabase management systems?\b'), 'dbms')
  .replaceAll(RegExp(r'[_-]+'), ' ')
  .replaceAll(RegExp(r'\b(pd|pdfs)\b'), 'pdf')
  .replaceAll(RegExp(r'\b(appitude|aptitute|aptiude|aptitud|apptitude)\b'), 'aptitude')
  .replaceAll(RegExp(r'\b(sllabus|syllbus|syllbas|sylabus|syllubus|syllabuss)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(artifical|artficial)\b'), 'artificial')
  .replaceAll(RegExp(r'\b(inteligence|intelligance)\b'), 'intelligence')
  .replaceAll(RegExp(r'\b(previous paper|old question papers?)\b'), 'pyq')
  .replaceAll(RegExp(r'\b(general aptitude|ga)\b'), 'aptitude')
  .replaceAll(RegExp(r'\bartificial neural networks?\b'), 'ann')
  .replaceAllMapped(RegExp(r'\bgate(\d{4})\b'), (m) => 'gate ' + m[1]!)
  .replaceAll(RegExp(r'\bbihar\s+engineering\s+university\b'), 'beu')
  .replaceAll(RegExp(r'\bstate\s+board\s+of\s+technical\s+education(?:\s*,?\s+bihar)?\b'), 'sbte')
  .replaceAll(RegExp(r'\baryabhat{1,2}a\s+knowledge\s+university\b'), 'aku')
  .replaceAll(RegExp(r'\bgraduate\s+aptitude\s+test\s+in\s+engineering\b'), 'gate')
  .replaceAllMapped(RegExp(r'\b(beu|aku|sbte)\s+bihar\b'), (m) => m[1]!)
  .replaceAll(RegExp(r'computer science(?:\s*(?:and|&)\s*(?:engineering|information technology))?'), 'cse')
  .replaceAll(RegExp(r'\bcs\b'), 'cse')
  .replaceAll(RegExp(r'\belectrical and electronics engineering\b'), 'eee')
  .replaceAll(RegExp(r'\belectronics and communication engineering\b'), 'ece')
  .replaceAll(RegExp(r'\bce\b'), 'civil')
  .replaceAll(RegExp(r'\bee\b'), 'electrical')
  .replaceAllMapped(RegExp(r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth)\s+sem(?:ester)?\b'), (m) =>
    'semester' + (const ['first','second','third','fourth','fifth','sixth','seventh','eighth'].indexOf(m[1]!) + 1).toString())
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s+(viii|vii|vi|iv|iii|ii|v|i)\b'), (m) =>
    'semester' + (const ['i','ii','iii','iv','v','vi','vii','viii'].indexOf(m[1]!) + 1).toString())
  .replaceAll(RegExp(r'\b1st and 2nd semester\b'), 'semester1 semester2')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml')
  .replaceAll(RegExp(r'\bartificial intelligence\b'), 'ai')
  .replaceAll(RegExp(r'previous year(?:s)?(?: question)?(?: papers?)?|question papers?|pyqs?'), 'pyq')
  .replaceAll(RegExp(r'\b(?:curriculum|syllabi|syllabuses)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(?:study\s+materials?|lecture\s+notes?|notes?)\b'), 'notes')
  .replaceAll(RegExp(r'\b(?:artificial intelligence and machine learning|ai\s*[/&]\s*ml|ai\s+ml)\b'), 'aiml')
  .replaceAll(RegExp(r'\binformation technology\b'), 'it')
  .replaceAll(RegExp(r'\bb[. ]?tech\b'), 'btech')
  .replaceAllMapped(RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*sem(?:ester)?\b'), (m) => 'semester' + m[1]!)
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s*([1-8])(?:st|nd|rd|th)?\b'), (m) => 'semester' + m[1]!)
  .replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

Set<String> _tokens(String text) => normalizeWebQuery(text).split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word)).toSet();

const _domains = {'gate','beu','sbte','aku'};
const _categories = {'syllabus','pyq','notes','book','notification'};
const _branches = {'cse','ece','eee','civil','mechanical','electrical','aiml','it'};
const _bookAuthors = {'npbali','manishgoyal','rskhurmi','bsgrewal','vkmehta','bltheraja','rkbansal','jkgupta','aktheraja'};
bool _year(String word) => RegExp(r'^(19|20)\d{2}$').hasMatch(word);
bool _semester(String word) => RegExp(r'^semester[1-8]$').hasMatch(word);

int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  List<int>? before;
  for (var i = 1; i <= a.length; i++) {
    final current = <int>[i];
    for (var j = 1; j <= b.length; j++) {
      var cost = math.min(math.min(current[j-1]+1, previous[j]+1),
        previous[j-1] + (a[i-1] == b[j-1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i-1] == b[j-2] && a[i-2] == b[j-1]) {
        cost = math.min(cost, before![j-2]+1);
      }
      current.add(cost);
    }
    before = previous;
    previous = current;
  }
  return previous.last;
}

class _IndexedResource {
  _IndexedResource(this.resource) : title = _tokens(resource.title),
    words = _tokens([resource.title, resource.publisher, resource.tags, resource.type, resource.format].join(' ')),
    subjectWords = _tokens(resource.title + ' ' + (Uri.tryParse(resource.url)?.path ?? ''));
  final WebResource resource;
  final Set<String> title, words, subjectWords;
}

class _PrefixNode {
  final children = <int, _PrefixNode>{};
  String? word;
}

class _PrefixTrie {
  final root = _PrefixNode();

  void add(String word) {
    var node = root;
    for (final unit in word.codeUnits) {
      node = node.children.putIfAbsent(unit, _PrefixNode.new);
    }
    node.word = word;
  }

  void remove(String word) {
    var node = root;
    final path = <_PrefixNode>[root];
    for (final unit in word.codeUnits) {
      final child = node.children[unit];
      if (child == null) return;
      node = child;
      path.add(node);
    }
    node.word = null;
    for (var i = word.length; i > 0; i--) {
      if (path[i].word != null || path[i].children.isNotEmpty) break;
      path[i - 1].children.remove(word.codeUnitAt(i - 1));
    }
  }

  List<String> complete(String prefix) {
    var node = root;
    for (final unit in prefix.codeUnits) {
      final child = node.children[unit];
      if (child == null) return const [];
      node = child;
    }
    final out = <String>[];
    final pending = <_PrefixNode>[node];
    while (pending.isNotEmpty && out.length < 128) {
      final current = pending.removeLast();
      if (current.word != null) out.add(current.word!);
      pending.addAll(current.children.values);
    }
    return out;
  }
}

class WebResourceIndex {
  WebResourceIndex(List<WebResource> resources) {
    for (final resource in resources) { _upsert(resource); }
  }

  final _index = <String, _IndexedResource>{};
  final _postings = <String, Set<String>>{};
  final _frequency = <String, int>{};
  final _byLength = <int, Set<String>>{};
  final _trie = _PrefixTrie();
  final _corrections = <String, String>{};
  final _queryCache = <(String, WebFilter, String), List<WebResource>>{};
  List<WebResource>? _snapshot;
  int _totalTerms = 0;

  List<WebResource> get resources => _snapshot ??=
    List<WebResource>.unmodifiable(_index.values.map((row) => row.resource));

  void _unlink(_IndexedResource row) {
    _totalTerms -= row.words.length;
    for (final word in row.words) {
      final ids = _postings[word]!;
      ids.remove(row.resource.url);
      if (ids.isEmpty) {
        _postings.remove(word);
        _frequency.remove(word);
        _byLength[word.length]?.remove(word);
        _trie.remove(word);
      } else {
        _frequency[word] = ids.length;
      }
    }
  }

  void _upsert(WebResource resource) {
    final old = _index[resource.url];
    if (old != null) _unlink(old);
    final row = _IndexedResource(resource);
    _index[resource.url] = row;
    _totalTerms += row.words.length;
    for (final word in row.words) {
      final ids = _postings.putIfAbsent(word, () {
        _trie.add(word);
        (_byLength[word.length] ??= <String>{}).add(word);
        return <String>{};
      });
      ids.add(resource.url);
      _frequency[word] = ids.length;
    }
  }

  void applyChanges({Iterable<WebResource> upserts = const [],
    Iterable<String> removals = const []}) {
    var changed = false;
    for (final url in removals) {
      final old = _index.remove(url);
      if (old != null) { _unlink(old); changed = true; }
    }
    for (final resource in upserts) {
      if (_index[resource.url]?.resource.sameMetadata(resource) == true) continue;
      _upsert(resource);
      changed = true;
    }
    if (changed) {
      _snapshot = null;
      _queryCache.clear();
      _corrections.clear();
    }
  }

  Iterable<_IndexedResource> _candidates(Set<String> terms) {
    if (terms.isEmpty) return _index.values;
    final ids = <String>{};
    for (final term in terms) {
      ids.addAll(_postings[term] ?? const <String>{});
    }
    return ids.map((id) => _index[id]!);
  }

  List<String> completeQuery(String query, {int limit = 5}) {
    final match = RegExp(r'[a-zA-Z0-9]{2,32}$').firstMatch(query);
    if (match == null || (match.start > 0 &&
        RegExp(r'[a-zA-Z0-9]').hasMatch(query[match.start - 1]))) return const [];
    final prefix = match.group(0)!.toLowerCase();
    final context = _tokens(query.substring(0, match.start));
    final words = _trie.complete(prefix).where((w) => w != prefix &&
      !RegExp(r'^\d+$').hasMatch(w)).toList();
    int score(String word) {
      final ids = _postings[word]!;
      var related = 0;
      for (final term in context) {
        final other = _postings[term];
        if (other == null) continue;
        final smaller = ids.length <= other.length ? ids : other;
        final larger = identical(smaller, ids) ? other : ids;
        related += smaller.where(larger.contains).length;
      }
      return related * 4 + ids.length;
    }
    final scores = {for (final word in words) word: score(word)};
    words.sort((a,b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
    return words.take(limit).map((word) =>
      query.substring(0, match.start) + word).toList(growable: false);
  }

  String _correct(String term) {
    if (_frequency.containsKey(term) || _bookAuthors.contains(term) || _domains.contains(term) || _categories.contains(term) ||
        _branches.contains(term) || term == 'official' || term == 'pdf' ||
        term.length < 5 || term.length > 32 ||
        RegExp(r'\d').hasMatch(term)) return term;
    if (_corrections.length >= 256) _corrections.clear();
    return _corrections.putIfAbsent(term, () {
      var best = term, distance = term.length >= 8 ? 3 : 2, tied = false;
      final words = [
        for (var n = math.max(5, term.length - distance); n <= term.length + distance; n++)
          ...?_byLength[n],
      ];
      for (final word in words) {
        if ((word.length-term.length).abs() > distance || RegExp(r'\d').hasMatch(word)) continue;
        final next = _distance(term, word);
        if (next < distance) { best = word; distance = next; tied = false; }
        else if (next == distance && best != term && word != best) { tied = true; }
      }
      return tied ? term : best;
    });
  }

  Set<String> _queryTerms(String query, WebFilter filter) =>
    WebSearchQuery.parse(query).termsFor(filter, correct: _correct);

  double _weight(String term) {
    final idf = math.log(1 + (_index.length - (_frequency[term] ?? 0) + .5) /
        ((_frequency[term] ?? 0) + .5));
    return ((1 + idf.clamp(0, 3)) * (term == 'aptitude' ? 2.8 : 1)).toDouble();
  }

  // Relax only an explicit year, and include GATE's common aptitude syllabus.
  // Related PDFs are never counted as exact matches.
  List<WebResource> relatedPdfs(String query, WebFilter filter, {
    String preference = '', required List<WebResource> matches,
  }) {
    final terms = _queryTerms(query, filter);
    if (terms.any(_bookAuthors.contains)) return const [];
    final seen = matches.map((row) => row.identity).toSet();
    final candidates = <WebResource>[];
    void add(List<WebResource> rows) {
      for (final row in rows) {
        if (row.isPdf && seen.add(row.identity)) candidates.add(row);
      }
    }
    final years = terms.where(_year).toSet();
    final domain = terms.intersection(_domains);
    final subject = terms.intersection(_branches);
    if (domain.isEmpty || terms.length < 2) return const [];
    // General reference books are related resources, not official university publications.
    if ((terms.contains('book') || filter == WebFilter.book) && !terms.contains('official')) {
      final general = terms.difference({..._domains, ..._branches}).where((t) => !_semester(t) && !_year(t)).toSet();
      if (general.any((t) => !{'book','pdf','btech','engineering'}.contains(t))) {
        add(search(general.join(' '), WebFilter.book));
      }
    }
    if (years.isNotEmpty && (subject.isNotEmpty || terms.contains('aptitude') ||
        terms.any(_semester))) {
      final relaxed = terms.difference(years);
      // Keep university, branch, semester, type and official/PDF filters.
      add(search(relaxed.join(' '), filter, preference: preference));
    }
    if (domain.contains('gate') && subject.isNotEmpty &&
        (terms.contains('syllabus') || filter == WebFilter.syllabus) &&
        !terms.contains('aptitude')) {
      final aptitude = terms.difference(_branches)..add('aptitude');
      add(search(aptitude.join(' '), filter, preference: preference)
          .where((row) => _tokens(row.title + ' ' + row.tags).contains('aptitude')).toList());
    }
    final targetYear = years.map(int.parse).fold<int>(0, math.max);
    int yearOf(WebResource row) => _tokens(row.title).where(_year)
        .map(int.parse).fold<int>(0, math.max);
    candidates.sort((a,b) {
      final ay = yearOf(a), by = yearOf(b);
      if (targetYear != 0) {
        final distance = (ay-targetYear).abs().compareTo((by-targetYear).abs());
        if (distance != 0) return distance;
      }
      final sameBranch = subject.intersection(_tokens(b.title + ' ' + b.tags)).length
          .compareTo(subject.intersection(_tokens(a.title + ' ' + a.tags)).length);
      if (sameBranch != 0) return sameBranch;
      return by.compareTo(ay);
    });
    return candidates.take(20).toList(growable: false);
  }

  bool needsLive(String query, WebFilter filter, {String preference = '', List<WebResource>? ranked}) {
    final matches = ranked ?? search(query, filter, preference: preference);
    final terms = _queryTerms(query, filter)..removeAll({'pdf','official'});
    final specific = terms.any(_domains.contains) || WebSearchQuery.topicsOf(terms).isNotEmpty;
    final threshold = specific ? 3 : 5;
    final exactSyllabus = terms.contains('syllabus') && terms.any(_domains.contains) &&
        terms.any(_branches.contains) && (terms.any(_year) || terms.any(_semester));
    var exact = 0;
    for (final row in matches) {
      if (!row.isPdf) continue;
      final words = _IndexedResource(row).words;
      if (!terms.every(words.contains)) continue;
      if (exactSyllabus && row.official) return false;
      if (++exact >= threshold) return false;
    }
    return true;
  }

  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) {
    final key = (query, filter, preference);
    final cached = _queryCache.remove(key);
    if (cached != null) { _queryCache[key] = cached; return cached; }
    final result = List<WebResource>.unmodifiable(_search(query, filter, preference: preference));
    _queryCache[key] = result;
    if (_queryCache.length > 64) _queryCache.remove(_queryCache.keys.first);
    return result;
  }

  List<WebResource> _search(String query, WebFilter filter, {required String preference}) {
    final terms = _queryTerms(query, filter);
    if (terms.isEmpty) return const [];
    final pdf = terms.remove('pdf') || filter == WebFilter.pdf;
    final authors = terms.intersection(_bookAuthors);
    final bookIntent = authors.isNotEmpty || terms.contains('book') || filter == WebFilter.book;
    if (authors.isNotEmpty && !WebSearchQuery.isCategory(filter) && !terms.any(_categories.contains)) terms.add('book');
    final official = terms.remove('official') || filter == WebFilter.official;
    final preferred = _tokens(preference);
    final subjectTerms = WebSearchQuery.topicsOf(terms);
    final requestedCategories = terms.intersection(_categories);
    final requiredContext = terms.where((term) => _domains.contains(term) || _year(term) || _semester(term)).toList();
    final results = <({WebResource resource, double score})>[];
    final avgLength = _index.isEmpty ? 1.0 : _totalTerms / _index.length;
    final weights = {for (final term in terms) term: _weight(term)};
    for (final row in _candidates(terms)) {
      final resource = row.resource;
      final authorMatch = authors.isNotEmpty && authors.every(row.words.contains);
      // On All/Books an exact author catalogue is useful even if no free PDF exists.
      if ((pdf && !resource.isPdf && !(authorMatch && filter != WebFilter.pdf && resource.type == 'book')) ||
          (official && !resource.official)) continue;
      if (authors.isNotEmpty && !authorMatch) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book].contains(filter) &&
          resource.type != filter.name) continue;
      final referenceBook = bookIntent && resource.type == 'book';
      final topicalBook = referenceBook && subjectTerms.isNotEmpty;
      final topicalNotes = resource.generalNotes && subjectTerms.isNotEmpty && !official;
      final generalReference = topicalBook || topicalNotes;
      // With only a semester, do not claim unrelated textbooks match it.
      // General subject references can ignore institution/semester, but still
      // need a real topical or author match.
      if (requiredContext.any((term) => !row.words.contains(term) &&
          !(generalReference && (_domains.contains(term) || _semester(term))) &&
          !(referenceBook && term == 'gate' && terms.any(_branches.contains) && !terms.any(_semester)))) continue;
      if (requestedCategories.isNotEmpty && !requestedCategories.contains(resource.type)) continue;
      final sharedAptitude = terms.contains('gate') && terms.contains('aptitude') &&
          row.words.contains('gate') && row.words.contains('aptitude');
      final commonFirstYear = resource.publisher == 'NotesNav' &&
          row.words.contains('firstyear') && (terms.contains('semester1') || terms.contains('semester2'));
      if (!generalReference && !sharedAptitude && !commonFirstYear && terms.any((term) => _branches.contains(term) &&
          !row.words.contains(term))) continue;
      final matched = terms.where(row.words.contains).toList();
      final sameGateBranchSyllabus = terms.contains('gate') && terms.contains('aptitude') &&
          resource.type == 'syllabus' && terms.any(_branches.contains) &&
          terms.where(_branches.contains).every(row.words.contains);
      // A source's branch-wide tags (e.g. IoT) cannot turn a DBMS paper into an IoT paper.
      final topicalWords = resource.generalNotes && resource.url.endsWith('/notes') ? row.words :
        resource.type == 'pyq' || resource.type == 'notes' ? row.subjectWords : row.words;
      if (resource.generalNotes && requiredContext.isNotEmpty && subjectTerms.isEmpty) continue;
      if (topicalNotes && !subjectTerms.every((term) => topicalWords.contains(term) || row.words.contains(term))) continue;
      if (subjectTerms.isNotEmpty && !subjectTerms.any((term) => topicalWords.contains(term) ||
          (RegExp(r'^\d{5,}$').hasMatch(term) && row.words.contains(term))) && !sameGateBranchSyllabus) continue;
      if (referenceBook && subjectTerms.isEmpty && terms.any(_semester) &&
          !terms.where(_semester).every(row.words.contains)) continue;
      final requiredTerms = generalReference ? terms.where((t) => !_domains.contains(t) && !_branches.contains(t) && !_semester(t)).toSet() : terms;
      if (requiredTerms.isNotEmpty && (matched.isEmpty || matched.where(requiredTerms.contains).length * 2 < requiredTerms.length)) continue;
      var score = matched.fold<double>(0, (sum, term) => sum +
          weights[term]! * (row.title.contains(term) ? 3 : 1.5));
      // BM25-style length normalization, using the metadata's binary terms.
      final lengthNorm = 1.2 * (.25 + .75 * row.words.length / math.max(1.0, avgLength));
      for (final term in matched) {
        final df = _frequency[term] ?? 0;
        final idf = math.log(1 + (_index.length - df + .5) / (df + .5));
        final tf = row.title.contains(term) ? 2.0 : 1.0;
        score += .35 * idf * tf * 2.2 / (tf + lengthNorm);
      }
      score += terms.isEmpty ? 0.0 : 6 * matched.length / terms.length;
      if (resource.isPdf) score += 1.2;
      if (resource.official) score += 1;
      if (topicalNotes && requiredContext.any((term) => !row.words.contains(term))) score -= 8;
      for (final term in preferred) {
        if ((_domains.contains(term) || _branches.contains(term) || _semester(term)) &&
            row.words.contains(term)) score += 0.6;
      }
      results.add((resource: resource, score: score));
    }
    results.sort((a,b) {
      if (authors.isNotEmpty) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
      }
      if (a.resource.isPdf != b.resource.isPdf) return a.resource.isPdf ? -1 : 1;
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      final title = a.resource.title.compareTo(b.resource.title);
      return title != 0 ? title : a.resource.url.compareTo(b.resource.url);
    });
    final pdfSources = {for (final row in results) if (row.resource.isPdf) row.resource.sourceUrl};
    final seen = <String>{};
    return results.where((row) => (row.resource.isPdf || !pdfSources.contains(row.resource.url)) &&
        seen.add(row.resource.identity))
      .map((row) => row.resource).toList(growable: false);
  }
}

WebResourceIndex decodeWebIndex(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map || raw['version'] != 1 || raw['resources'] is! List) {
    throw const FormatException('Invalid resource index');
  }
  final seen = <String>{};
  final items = <WebResource>[];
  for (final value in (raw['resources'] as List).take(8000)) {
    final item = WebResource.fromJson(value);
    if (item != null && seen.add(item.url)) items.add(item);
  }
  if (items.isEmpty) throw const FormatException('Empty resource index');
  return WebResourceIndex(items);
}

class WebResourceService {
  static final instance = WebResourceService();
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v2';
  static const _stampKey = 'public_education_index_stamp_v2';
  static const _maxBytes = 6 * 1024 * 1024;
  static const _liveKey = 'public_education_discovered_v1';
  static const _liveLimit = 1500;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;
  final _live = _LiveWebLookup();
  final _discovered = <String, WebResource>{};
  Future<void>? _discoveryLoad;
  bool _discoveryDirty = false;
  Future<void> _writeTail = Future<void>.value();
  WebResourceIndex? _merged, _mergedBase;
  int _discoveryRevision = 0, _mergedRevision = -1;
  static const _liveStampKey = 'public_education_live_refresh_v1';
  static const _liveRefreshInterval = Duration(hours: 24);

  String _refreshKey(String query, WebFilter filter) =>
    sha256.convert(utf8.encode('${filter.name}|${normalizeWebQuery(query)}')).toString();

  Future<bool> liveRefreshDue(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map;
      final stamp = stamps[_refreshKey(query, filter)];
      if (stamp is! int) return true;
      final age = DateTime.now().millisecondsSinceEpoch - stamp;
      return age < 0 || age >= _liveRefreshInterval.inMilliseconds;
    } catch (_) { return true; }
  }

  Future<void> _markLiveRefresh(String query, WebFilter filter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveStampKey);
      final stamps = raw == null ? <String, dynamic>{} :
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now().millisecondsSinceEpoch;
      stamps.removeWhere((_, value) => value is! int || now - value >= _liveRefreshInterval.inMilliseconds);
      final key = _refreshKey(query, filter);
      stamps.remove(key);
      stamps[key] = now;
      while (stamps.length > 256) { stamps.remove(stamps.keys.first); }
      await prefs.setString(_liveStampKey, jsonEncode(stamps));
    } catch (_) {}
  }

  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    await _loadDiscovered();
    var found = false;
    await for (final batch in _live.searchBatches(query, filter)) {
      if (batch.isEmpty) continue;
      found = true;
      await cacheLiveResources(batch);
      yield batch;
    }
    if (found) await _markLiveRefresh(query, filter);
  }

  /// Persist changed public resource metadata before publishing each batch.
  Future<void> cacheLiveResources(List<WebResource> batch) async {
    await _loadDiscovered();
    var changed = false;
    for (final row in batch) {
      if (!WebResource.validUrl(row.url) || !WebResource.validUrl(row.sourceUrl)) continue;
      final old = _discovered[row.url];
      final next = old == null ? row : WebResource.newer(old, row);
      if (old != null && old.sameMetadata(next)) continue;
      _discovered.remove(row.url);
      _discovered[row.url] = next;
      changed = true;
    }
    while (_discovered.length > _liveLimit) {
      _discovered.remove(_discovered.keys.first);
      changed = true;
    }
    if (changed) {
      _discoveryRevision++;
      _discoveryDirty = true;
    }
    if (!_discoveryDirty) return;
    final write = _writeTail.then((_) => _writeDiscovered());
    _writeTail = write;
    await write;
  }

  Future<void> _loadDiscovered() => _discoveryLoad ??= _readDiscovered();

  Future<void> _readDiscovered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_liveKey);
      if (raw != null && raw.length <= _maxBytes) {
        final rows = jsonDecode(raw);
        if (rows is List) {
          for (final value in rows.take(_liveLimit)) {
            final row = WebResource.fromJson(value);
            if (row != null) _discovered[row.url] = row;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _writeDiscovered() async {
    if (!_discoveryDirty) return;
    final revision = _discoveryRevision;
    final rows = _discovered.values.toList();
    try {
      final text = await compute(_encodeDiscovered, rows);
      final prefs = await SharedPreferences.getInstance();
      if (text.length <= _maxBytes && await prefs.setString(_liveKey, text)) {
        if (revision == _discoveryRevision) _discoveryDirty = false;
      }
    } catch (_) {
      // Keep the in-memory discoveries and retry on a subsequent batch.
    }
  }

  Future<WebResourceIndex> _withDiscovered(WebResourceIndex base) async {
    await _loadDiscovered();
    if (_discovered.isEmpty) return base;
    if (identical(_mergedBase, base) && _mergedRevision == _discoveryRevision && _merged != null) {
      return _merged!;
    }
    final revision = _discoveryRevision;
    final combined = <String, WebResource>{for (final row in base.resources) row.url: row};
    for (final row in _discovered.values) {
      final old = combined[row.url];
      combined[row.url] = old == null ? row : WebResource.newer(old, row);
    }
    final merged = await compute(_mergePublicResources, combined.values.toList());
    if (revision == _discoveryRevision) {
      _mergedBase = base;
      _mergedRevision = revision;
      _merged = merged;
    }
    return merged;
  }

  Future<List<WebResource>> liveSearch(String query, WebFilter filter) async {
    final found = <String, WebResource>{};
    await for (final batch in liveSearchBatches(query, filter)) {
      for (final row in batch) { found[row.url] = row; }
    }
    return found.values.toList();
  }

  Future<WebResourceIndex> load() async {
    final base = _memory ?? await (_loading ??= _read().whenComplete(() => _loading = null));
    return _withDiscovered(base);
  }

  Future<WebResourceIndex> _read() async {
    final seed = await rootBundle.loadString(_asset);
    final bundled = await compute(decodeWebIndex, seed);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        final combined = <String, WebResource>{
          for (final row in bundled.resources) row.url: row,
          for (final row in index.resources) row.url: row,
        };
        final merged = await compute(_mergePublicResources, combined.values.toList());
        _memory = merged;
        return merged;
      }
    } catch (_) {
      // Use the bundled index when the downloaded copy is unavailable.
    }
    _memory = bundled;
    return bundled;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(minutes: 5)) return null;
    _attempted = now;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stamp = prefs.getInt(_stampKey) ?? 0;
      if (now.millisecondsSinceEpoch - stamp < const Duration(hours: 24).inMilliseconds) return null;
      final response = await client.send(http.Request('GET', _endpoint)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || (response.contentLength ?? 0) > _maxBytes) return null;
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _maxBytes) throw const FormatException('Index too large');
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final index = await compute(decodeWebIndex, text);
      await prefs.setString(_cacheKey, text);
      await prefs.setInt(_stampKey, now.millisecondsSinceEpoch);
      _memory = index;
      return await _withDiscovered(index);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

WebResourceIndex _mergePublicResources(List<WebResource> rows) => WebResourceIndex(rows);

String _encodeDiscovered(List<WebResource> rows) => jsonEncode([
  for (final row in rows) {
    'title': row.title, 'url': row.url, 'sourceUrl': row.sourceUrl,
    'publisher': row.publisher, 'official': row.official, 'type': row.type,
    'format': row.format, 'tags': row.tags, if (row.checkedAt != null) 'checkedAt': row.checkedAt,
  }
]);
