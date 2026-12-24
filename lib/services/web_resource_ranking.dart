part of 'web_resource_search.dart';

/// Ranking is read-only; mutation, postings and the query cache belong to the index.
class _WebResourceRanker {
  _WebResourceRanker(this.index);
  final WebResourceIndex index;
  Map<String, _IndexedResource> get _index => index._index;
  Map<String, int> get _frequency => index._frequency;
  int get _totalTerms => index._totalTerms;
  Set<String> _queryTerms(String query, WebFilter filter) => index._queryTerms(query, filter);
  Iterable<_IndexedResource> _candidates(Set<String> terms) => index._candidates(terms);
  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) =>
    index.search(query, filter, preference: preference);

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
      if (terms.contains('drivesite') && !resource.isDrive) continue;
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
      if (terms.any(_competitiveDomains.contains) && generalReference &&
          terms.any((term) => _branches.contains(term) && !row.words.contains(term))) continue;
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
      if (terms.contains('electrical') && terms.contains('machine') &&
          terms.any((term) => const {'1','2','3'}.contains(term) && !row.subjectWords.contains(term))) continue;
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
        final topics = subjectTerms.where((term) => !_bookAuthors.contains(term)).toSet();
        if (topics.isNotEmpty && !topics.every(topicalWords.contains)) continue;
      }
      if (resource.generalNotes && requiredContext.isNotEmpty && subjectTerms.isEmpty) continue;
      if (topicalNotes && !subjectTerms.every((term) => topicalWords.contains(term) || row.words.contains(term))) continue;
      // A bare number such as the 1 in "mathematics 1" only narrows a subject;
      // it must not make an unrelated paper that contains "1" match.
      final namedSubjects = subjectTerms.where((term) => !RegExp(r'^\d{1,2}$').hasMatch(term)).toSet();
      final requiredSubjects = namedSubjects.isNotEmpty ? namedSubjects : subjectTerms;
      if (requiredSubjects.isNotEmpty && !requiredSubjects.any((term) => topicalWords.contains(term) ||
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
      if (resource.isImage) score += 0.9;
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
      if (a.resource.isImage != b.resource.isImage) return a.resource.isImage ? -1 : 1;
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      final title = a.resource.title.compareTo(b.resource.title);
      return title != 0 ? title : a.resource.url.compareTo(b.resource.url);
    });
    final pdfSources = {for (final row in results) if (row.resource.isPdf) row.resource.sourceUrl};
    final pdfBookTitles = {for (final row in results) if (row.resource.isPdf && row.resource.type == 'book')
      normalizeWebQuery(row.resource.title)};
    final seen = <String>{};
    final seenBooks = <String>{};
    String bookKey(WebResource resource) {
      final isbn = RegExp(r'\b(?:isbn)?(97[89]\d{10})\b').firstMatch(resource.tags);
      return isbn == null ? normalizeWebQuery(resource.title) : isbn.group(1)!;
    }
    final directBooks = {for (final row in results)
      if (row.resource.type == 'book' && row.resource.isPdf) bookKey(row.resource)};
    return results.where((row) {
      final resource = row.resource;
      if (!resource.isPdf && (pdfSources.contains(resource.url) ||
          (resource.type == 'book' && pdfBookTitles.contains(normalizeWebQuery(resource.title))))) return false;
      if (!seen.add(resource.identity)) return false;
      if (resource.type != 'book') return true;
      final key = bookKey(resource);
      if (!resource.isPdf && directBooks.contains(key)) return false;
      return seenBooks.add(key);
    })
      .map((row) => row.resource).toList(growable: false);
  }
}
