part of 'web_resource_search.dart';

const _liveAgent = 'NotesNavResourceIndex/1.0 (+https://github.com/Sonucs12/NotesNav-app)';

class _LiveSource {
  _LiveSource(Map<String, dynamic> json)
    : uri = Uri.parse(json['url'] as String), publisher = json['publisher'] as String,
      official = json['official'] == true, type = json['type'] as String,
      tags = json['tags'] as String, paths = (json['paths'] as List).cast<String>(),
      study = json['study'] == true,
      generalNotes = json['generalNotes'] == true,
      pageOnly = json['pageOnly'] == true,
      scheduledOnly = json['archiveOnly'] == true || json['collegePapers'] != null,
      title = json['title'] as String? ?? '',
      sourceUrl = json['sourceUrl'] as String? ?? json['url'] as String,
      branches = (json['branches'] as Map?)?.map((k,v) => MapEntry(k.toString(), v.toString())) ?? const <String,String>{};
  final Uri uri;
  final String publisher, type, tags, title, sourceUrl;
  final bool official, study, generalNotes, pageOnly, scheduledOnly;
  final Map<String, String> branches;
  final List<String> paths;

  bool allows(Uri link) => WebResource.validUrl(link.toString()) &&
      link.host == uri.host && !link.hasQuery &&
      !(pageOnly && link.path.toLowerCase().endsWith('.pdf')) &&
      !(generalNotes && RegExp(r'(?:^|/)(?:login|sign-in|signup|register|checkout|payment|purchase|buy|premium|paid|shop|admin|account|cart|download)(?:[./_-]|$)', caseSensitive: false).hasMatch(link.path)) &&
      paths.any((p) => link.path == p || link.path.startsWith(p.endsWith('/') ? p : '$p/'));
}

class _RobotsRules {
  _RobotsRules(String text) {
    // Conservatively honor every disallow.
    for (final raw in text.split('\n')) {
      final line = raw.split('#').first.trim();
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      final key = line.substring(0, colon).trim().toLowerCase();
      final value = line.substring(colon+1).trim();
      if (key == 'disallow' && value.isNotEmpty) {
        final end = value.endsWith(r'$');
        final pattern = end ? value.substring(0, value.length-1) : value;
        denied.add(RegExp('^' + pattern.split('*').map(RegExp.escape).join('.*') + (end ? r'$' : '')));
      }
      if (key == 'crawl-delay') delay = math.max(delay, double.tryParse(value) ?? 0);
    }
  }
  final denied = <RegExp>[];
  double delay = 1.2;
  bool allows(Uri uri) => !denied.any((rule) => rule.hasMatch(uri.path));
}

List<WebResource> _extractStudyLinks(_LiveSource source, String body) {
  final document = html.parse(body);
  final found = <String, WebResource>{};
  var semester = '', subject = '';
  for (final node in document.querySelectorAll('h2, h3, a[href]')) {
    final label = node.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (node.localName == 'h2') {
      final match = RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*semester\b', caseSensitive: false).firstMatch(label);
      semester = match == null ? '' : 'semester' + match[1]!;
      subject = '';
      continue;
    }
    if (node.localName == 'h3') { subject = label; continue; }
    if (!RegExp(r'^(PDF|PYQ)', caseSensitive: false).hasMatch(label) ||
        RegExp(r'₹|\b(?:premium|locked|purchase)\b', caseSensitive: false).hasMatch(label)) continue;
    final uri = Uri.tryParse(node.attributes['href'] ?? '');
    if (uri == null || !WebResource.validUrl(uri.toString())) continue;
    String url;
    if (uri.host == 'drive.google.com') {
      final match = RegExp(r'^/file/d/([A-Za-z0-9_-]+)/view/?$').firstMatch(uri.path);
      if (match == null) continue;
      url = Uri.https('drive.google.com', '/uc', {'export':'download', 'id':match[1]!}).toString();
    } else if (uri.host == 'res.cloudinary.com' && uri.path.startsWith('/dyyagvui1/') &&
        uri.path.contains('/upload/') && uri.path.toLowerCase().endsWith('.pdf') && !uri.hasQuery) {
      url = uri.toString();
    } else { continue; }
    final title = label.replaceFirst(RegExp(r'^(PDF|PYQ)\s*', caseSensitive: false), '').trim();
    if (title.isEmpty) continue;
    found[url] = WebResource(title: title.length > 300 ? title.substring(0,300) : title,
      url: url, sourceUrl: source.uri.toString(), publisher: source.publisher, official: false,
      type: label.toUpperCase().startsWith('PYQ') ? 'pyq' : 'notes', format: 'pdf',
      tags: [source.tags,semester,subject].join(' '));
  }
  return found.values.toList();
}

List<WebResource> _extractLiveLinks(({_LiveSource source, Uri page, String body, _RobotsRules robots, String hint, String tags}) input) {
  final source = input.source;
  if (source.study) return _extractStudyLinks(source, input.body);
  final document = html.parse(input.body);
  final found = <String, WebResource>{};
  final pageTitle = document.querySelector('title')?.text.trim() ?? '';
  if (source.generalNotes && source.title.isNotEmpty && input.page == source.uri) {
    final url = input.page.toString();
    found[url] = WebResource(title: source.title, url: url, sourceUrl: source.sourceUrl,
      publisher: source.publisher, official: false, type: 'notes', format: 'page', tags: source.tags);
  }
  for (final node in document.querySelectorAll('a[href], iframe[src], embed[src], object[data]').take(6000)) {
    final href = node.attributes['href'] ?? node.attributes['src'] ?? node.attributes['data'];
    if (href == null) continue;
    final Uri uri;
    try { uri = input.page.resolve(href).removeFragment(); } on FormatException { continue; }
    if (!source.allows(uri) || !input.robots.allows(uri) || uri == input.page) continue;
    final path = uri.path.toLowerCase();
    final pdf = path.endsWith('.pdf');
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    if (!pdf && name.contains('.') && !path.endsWith('.html') && !path.endsWith('.htm') &&
        !(source.pageOnly && path.endsWith('.php'))) continue;
    final filename = name.replaceFirst(RegExp(r'\.(pdf|html?)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[_-]+'), ' ');
    final label = node.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final generic = label.isEmpty || RegExp(r'^(download|view|open|pdf|click here)( pdf)?$', caseSensitive: false).hasMatch(label);
    var title = (pdf && generic && input.hint.isNotEmpty
        ? input.hint : pdf && generic && pageTitle.isNotEmpty && input.page != source.uri
        ? '$pageTitle $filename' : '$label $filename').trim();
    final ownTerms = _tokens('$title ${uri.path}');
    final inherited = _tokens('${input.hint} ${input.tags}');
    // Inherit the semester of a subject listing, but never overwrite an explicit one.
    final ownSemesters = ownTerms.where(_semester).toSet();
    final semesters = ownSemesters.isNotEmpty ? ownSemesters : inherited.where(_semester).toSet();
    final archiveYear = RegExp(r'/doc/download/(20\d{2})/').firstMatch(uri.path)?.group(1);
    var tags = [source.tags, ...semesters, ...ownTerms.where(_year),
      if (archiveYear != null) archiveYear].join(' ');
    if (source.tags.contains('gate') && RegExp(r'^cs(?:\d|_|-|$)', caseSensitive: false).hasMatch(filename)) {
      tags += ' cse';
    }
    if (source.branches.isNotEmpty) {
      final route = RegExp(r'/pyq/download/(\d+)/sem-([1-8])(?:/|$)').firstMatch(uri.path) ??
        RegExp(r'/pyq/download/(\d+)/sem-([1-8])(?:/|$)').firstMatch(input.page.path);
      if (route != null && source.branches.containsKey(route[1])) {
        tags += ' ' + source.branches[route[1]]! + ' semester' + route[2]!;
      }
    }
    if (source.type == 'syllabus' && source.tags.contains('beu') &&
        RegExp(r'/Group [AB]/', caseSensitive: false).hasMatch(uri.path)) {
      tags += ' semester1 semester2 firstyear';
    }
    if (source.uri.host == 'www.akubihar.com' && (ownTerms.contains('cse') ||
        RegExp(r'\b(?:105|051)\d{3}\b').hasMatch(title))) {
      tags += ' cse';
    }
    if (archiveYear != null && pdf && !title.contains(archiveYear)) title = 'GATE $archiveYear $title';
    if (title.isEmpty) continue;
    final url = uri.toString();
    found[url] = WebResource(title: title.length > 300 ? title.substring(0, 300) : title,
      url: url, sourceUrl: input.page.toString(), publisher: source.publisher,
      official: source.official, type: source.type, format: pdf ? 'pdf' : 'page',
      tags: tags);
    if (found.length >= 1500) break;
  }
  return found.values.where((row) => row.indexable).toList();
}

class _LiveWebLookup {
  Future<List<_LiveSource>>? _sources;
  final _blockedUntil = <String, DateTime>{};
  Future<void>? _cooldownLoad;
  static const _cooldownKey = 'public_education_host_cooldown_v1';

  Future<void> _loadCooldowns() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cooldownKey);
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final now = DateTime.now();
      for (final entry in data.entries.take(200)) {
        if (entry.key is! String || entry.value is! int) continue;
        final until = DateTime.fromMillisecondsSinceEpoch(entry.value as int);
        if (until.isAfter(now)) _blockedUntil[entry.key as String] = until;
      }
    } catch (_) {}
  }

  Future<void> _saveCooldowns() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      _blockedUntil.removeWhere((_, until) => !until.isAfter(now));
      await prefs.setString(_cooldownKey, jsonEncode({
        for (final entry in _blockedUntil.entries) entry.key: entry.value.millisecondsSinceEpoch,
      }));
    } catch (_) {}
  }
  final _rules = <String, ({DateTime at, _RobotsRules rules})>{};
  final _nextRequest = <String, DateTime>{};
  final _cache = <String, ({DateTime at, Future<List<WebResource>> result})>{};
  Future<List<_LiveSource>> _loadSources() async {
    final raw = jsonDecode(await rootBundle.loadString('tool/education_search_sources.json')) as List;
    return raw.map((row) => _LiveSource(row as Map<String, dynamic>)).toList();
  }

  Stream<List<WebResource>> searchBatches(String query, WebFilter filter) async* {
    final terms = WebSearchQuery.parse(query).termsFor(filter);
    if (terms.isEmpty) return;
    await (_cooldownLoad ??= _loadCooldowns());
    final sources = await (_sources ??= _loadSources());
    final ranked = <({_LiveSource source, int score})>[];
    for (final source in sources) {
      if (source.scheduledOnly) continue;
      if (_blockedUntil[source.uri.host]?.isAfter(DateTime.now()) == true) continue;
      final words = _tokens([source.tags, source.publisher, source.type].join(' '));
      if ((filter == WebFilter.official || terms.contains('official')) && !source.official) continue;
      final topics = WebSearchQuery.topicsOf(terms);
      final reference = source.type == 'book' &&
          (terms.contains('book') || filter == WebFilter.book);
      final topicalNotes = source.generalNotes && topics.isNotEmpty && topics.any(words.contains);
      if (source.generalNotes && !topicalNotes) continue;
      if (terms.any((term) => _domains.contains(term) && !words.contains(term)) &&
          !topicalNotes && !(reference && (topics.isNotEmpty ||
            (terms.contains('gate') && terms.any(_branches.contains) && !terms.any(_semester))))) continue;
      if (terms.any((term) => _categories.contains(term) && term != source.type &&
          !(source.study && term == 'pyq'))) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes, WebFilter.book].contains(filter) &&
          source.type != filter.name && !(source.study && filter == WebFilter.pyq)) continue;
      if (source.study && terms.any((term) => _branches.contains(term) && !words.contains(term)) &&
          !(words.contains('firstyear') && (terms.contains('semester1') || terms.contains('semester2')))) continue;
      if (source.type == 'book') {
        final topical = topics;
        if (topical.isNotEmpty && !topical.any(words.contains)) continue;
        if (topical.isEmpty && terms.any(_semester) && !terms.where(_semester).every(words.contains)) continue;
        if (topical.isEmpty && terms.any(_branches.contains) && !terms.where(_branches.contains).every(words.contains)) continue;
        if (!terms.contains('book') && filter != WebFilter.book && topical.isEmpty) continue;
      }
      ranked.add((source: source, score: terms.where(words.contains).length * 3 + (source.official ? 1 : 0)));
    }
    ranked.sort((a,b) => b.score.compareTo(a.score));
    final hosts = <String, List<_LiveSource>>{};
    for (final row in ranked) {
      final host = row.source.uri.host;
      if (!hosts.containsKey(host) && hosts.length >= 6) continue;
      final group = hosts.putIfAbsent(host, () => []);
      if (group.length < 2) group.add(row.source);
    }
    final controller = StreamController<List<WebResource>>();
    var cancelled = false;
    controller.onCancel = () { cancelled = true; };
    // Different sites run in parallel; pages on the same host stay sequential.
    unawaited(Future.wait<void>(hosts.values.map((group) async {
      for (var i = 0; i < group.length; i++) {
        if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (cancelled) break;
        try {
          final source = group[i];
          if (source.branches.isNotEmpty) {
            final requested = terms.where(_semester).map((s) => int.parse(s.substring(8))).toSet();
            final sems = requested.isEmpty ? [1,2,3,4,5,6,7,8] : requested.toList();
            final branchTerms = terms.intersection(_branches);
            for (final branch in source.branches.entries) {
              if (branchTerms.isNotEmpty && !_tokens(branch.value).containsAll(branchTerms)) continue;
              for (final sem in sems) {
                if (cancelled) break;
                final uri = source.uri.replace(path: source.uri.path + '/' + branch.key + '/sem-' + sem.toString());
                final batch = await _cached(source, uri, tags: branch.value + ' semester' + sem.toString());
                if (batch.isNotEmpty && !controller.isClosed && !cancelled) controller.add(batch);
              }
            }
            continue;
          }
          // Direct public PDF seeds are indexed by the scheduled crawler.
          // Never download entire PDFs merely to search for them.
          if (source.uri.path.toLowerCase().endsWith('.pdf')) continue;
          final first = await _cached(source, source.uri);
          if (first.isNotEmpty && !controller.isClosed && !cancelled) controller.add(first);
          final visited = <String>{source.uri.toString()};
          final queue = <({WebResource row, int depth})>[];
          void enqueue(List<WebResource> rows, int depth) {
            if (depth > 3) return;
            final queryTerms = terms.where((term) => !_domains.contains(term) &&
              !_categories.contains(term) && !{'pdf','official','btech'}.contains(term)).toSet();
            final candidates = <({WebResource row, int score})>[];
            for (final row in rows) {
              if (row.isPdf || visited.contains(row.url)) continue;
              final words = _tokens('${row.title} ${row.tags} ${Uri.parse(row.url).path}');
              if (queryTerms.any((term) => (_semester(term) || _year(term)) &&
                  words.any((word) => _semester(term) ? _semester(word) : _year(word)) &&
                  !words.contains(term))) continue;
              final score = queryTerms.where(words.contains).length;
              if (score == 0 && queryTerms.isNotEmpty && depth > 1) continue;
              candidates.add((row: row, score: score));
            }
            candidates.sort((a,b) => b.score.compareTo(a.score));
            queue.addAll(candidates.take(24).map((item) => (row: item.row, depth: depth)));
          }
          enqueue(first, 1);
          var budget = source.generalNotes ? 4 : 12;
          while (queue.isNotEmpty && budget > 0 && !cancelled) {
            final next = queue.removeAt(0);
            if (!visited.add(next.row.url)) continue;
            budget--;
            final batch = await _cached(source, Uri.parse(next.row.url),
              hint: next.row.title, tags: next.row.tags);
            if (batch.isNotEmpty && !controller.isClosed && !cancelled) controller.add(batch);
            enqueue(batch, next.depth+1);
          }
        } catch (_) {
          // One unavailable source must not stop other sources.
        }
      }
    })).then<void>((_) { unawaited(controller.close()); }));
    yield* controller.stream;
  }

  Future<List<WebResource>> _cached(_LiveSource source, Uri page, {String hint = '', String tags = ''}) {
    final key = '${source.uri}|$page';
    if (_cache.length > 160) _cache.remove(_cache.keys.first);
    final cached = _cache[key];
    final now = DateTime.now();
    if (cached != null && now.difference(cached.at) < const Duration(minutes: 5)) return cached.result;
    final result = _fetch(source, page, hint: hint, tags: tags);
    _cache[key] = (at: now, result: result);
    return result;
  }

  Future<({int status, String text, String type})> _get(http.Client client, Uri uri) async {
    final blocked = _blockedUntil[uri.host];
    if (blocked != null && DateTime.now().isBefore(blocked)) {
      return (status: 429, text: '', type: '');
    }
    final request = http.Request('GET', uri)..followRedirects = false;
    request.headers['User-Agent'] = _liveAgent;
    final response = await client.send(request).timeout(const Duration(seconds: 5));
    if (response.statusCode == 429 || response.statusCode == 403) {
      final now = DateTime.now();
      final retry = response.headers['retry-after'] ?? '';
      var seconds = int.tryParse(retry) ?? 0;
      if (seconds == 0 && retry.isNotEmpty) {
        try { seconds = HttpDate.parse(retry).difference(now).inSeconds; } catch (_) {}
      }
      final minimum = response.statusCode == 403 ? 7 * 86400 : 86400;
      _blockedUntil[uri.host] = now.add(Duration(seconds: math.max(minimum, seconds)));
      unawaited(_saveCooldowns());
    }
    if (response.statusCode != 200) return (status: response.statusCode, text: '', type: '');
    const cap = 2 * 1024 * 1024;
    if ((response.contentLength ?? 0) > cap) throw const FormatException('Page too large');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 4))) {
      if (bytes.length + chunk.length > cap) throw const FormatException('Page too large');
      bytes.addAll(chunk);
    }
    return (status: 200, text: utf8.decode(bytes, allowMalformed: true),
      type: response.headers['content-type'] ?? '');
  }

  Future<List<WebResource>> _fetch(_LiveSource source, Uri uri, {required String hint, required String tags}) async {
    final client = http.Client();
    try {
      return await (() async {
        final host = uri.host;
        final cachedRules = _rules[host];
        final _RobotsRules robots;
        if (cachedRules != null && DateTime.now().difference(cachedRules.at) < const Duration(minutes: 5)) {
          robots = cachedRules.rules;
        } else {
          final rules = await _get(client, source.uri.resolve('/robots.txt'));
          if (![200,404,410].contains(rules.status)) return <WebResource>[];
          robots = _RobotsRules(rules.text);
          _rules[host] = (at: DateTime.now(), rules: robots);
        }
        if (!source.allows(uri) || !robots.allows(uri) || robots.delay > 2) return <WebResource>[];
        final now = DateTime.now();
        final next = _nextRequest[host] ?? now;
        final start = next.isAfter(now) ? next : now;
        _nextRequest[host] = start.add(Duration(milliseconds: (robots.delay*1000).ceil()));
        final delay = start.difference(now);
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        final page = await _get(client, uri);
        if (page.status != 200 || !page.type.toLowerCase().contains('html')) return <WebResource>[];
        final rows = await compute(_extractLiveLinks,
          (source: source, page: uri, body: page.text, robots: robots, hint: hint, tags: tags));
        final stamp = DateTime.now().toUtc().toIso8601String();
        return rows.map((row) => row.withCheckedAt(stamp)).toList(growable: false);
      })().timeout(const Duration(seconds: 15));
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }
}
