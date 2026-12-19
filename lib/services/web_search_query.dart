part of 'web_resource_search.dart';

/// Order-independent query intent. Phrase normalization runs before tokenization,
/// so semester 3 is distinct from Mathematics III, Unit 3 and a four-digit year.
class WebSearchQuery {
  WebSearchQuery._(this.original, Set<String> terms) : terms = Set.unmodifiable(terms);

  factory WebSearchQuery.parse(String query) =>
      WebSearchQuery._(query, _tokens(query.length > 200 ? query.substring(0, 200) : query));

  final String original;
  final Set<String> terms;
  Set<String> get universities => terms.intersection(_domains);
  Set<String> get branches => terms.intersection(_branches);
  Set<int> get semesters => terms.where(_semester).map((s) => int.parse(s.substring(8))).toSet();
  Set<String> get categories => terms.intersection(_categories);
  Set<String> get authors => terms.intersection(_bookAuthors);
  Set<String> get topics => topicsOf(terms);

  static bool isCategory(WebFilter filter) => const {
    WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book,
  }.contains(filter);

  static Set<String> topicsOf(Set<String> terms) => terms.difference({
    ..._categories, ..._domains, ..._branches, 'pdf','official','btech','engineering','bihar','drivesite',
  }).where((t) => !_semester(t) && !_year(t)).toSet();

  Set<String> termsFor(WebFilter filter, {String Function(String)? correct}) {
    if (terms.isEmpty) return {};
    final next = terms.map(correct ?? (term) => term).toSet();
    if (isCategory(filter)) {
      next.removeAll(_categories);
      next.add(filter.name);
    } else if (filter == WebFilter.pdf) {
      next.add('pdf');
    } else if (filter == WebFilter.official) {
      next.add('official');
    }
    return next;
  }

  String queryFor(WebFilter filter) => termsFor(filter).join(' ');

  // Discover across categories once, while respecting explicit institution and topic.
  String get discoveryQuery {
    final base = terms.difference(_categories);
    final meaningful = base.difference({'pdf', 'official'});
    return (meaningful.isEmpty ? terms : base).join(' ');
  }
}
