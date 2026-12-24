part of 'web_resource_search.dart';

class _IndexedResource {
  _IndexedResource(this.resource) : title = _tokens(resource.title),
    words = {..._tokens([resource.title, resource.publisher, resource.tags, resource.type, resource.format].join(' ')),
      if (resource.isDrive) 'drivesite'},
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
      !{'verifiedbook','generalnotes','collegearchive','notesnav','firstyear','drivesite','drivefolder','verifieddrive'}.contains(w) &&
      !w.startsWith('isbn') && !RegExp(r'^\d+$').hasMatch(w)).toList();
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
        _branches.contains(term) || term == 'official' || term == 'pdf' || term == 'drivesite' ||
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
        else if (next == distance && best != term && word != best) {
          // Two equally close words: the one found in more resources is the likelier typo target.
          final more = (_frequency[word] ?? 0) - (_frequency[best] ?? 0);
          if (more > 0) { best = word; } else if (more == 0) { tied = true; }
        }
      }
      return tied ? term : best;
    });
  }

  Set<String> _queryTerms(String query, WebFilter filter) =>
    WebSearchQuery.parse(query).termsFor(filter, correct: _correct);

  List<WebResource> relatedPdfs(String query, WebFilter filter, {
    String preference = '', required List<WebResource> matches,
  }) => _WebResourceRanker(this).relatedPdfs(query, filter,
    preference: preference, matches: matches);

  bool needsLive(String query, WebFilter filter, {String preference = '',
    List<WebResource>? ranked}) => _WebResourceRanker(this).needsLive(
      query, filter, preference: preference, ranked: ranked);

  List<WebResource> search(String query, WebFilter filter, {String preference = ''}) {
    final key = (query, filter, preference);
    final cached = _queryCache.remove(key);
    if (cached != null) { _queryCache[key] = cached; return cached; }
    final result = List<WebResource>.unmodifiable(_WebResourceRanker(this)._search(query, filter, preference: preference));
    _queryCache[key] = result;
    if (_queryCache.length > 64) _queryCache.remove(_queryCache.keys.first);
    return result;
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
