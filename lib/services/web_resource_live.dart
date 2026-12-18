part of 'web_resource_search.dart';

const _liveAgent = 'NotesNavResourceIndex/1.0 (+https://github.com/Sonucs12/NotesNav-app)';

class _LiveSource {
  _LiveSource(Map<String, dynamic> json)
    : uri = Uri.parse(json['url'] as String), publisher = json['publisher'] as String,
      official = json['official'] == true, type = json['type'] as String,
      tags = json['tags'] as String, paths = (json['paths'] as List).cast<String>();
  final Uri uri;
  final String publisher, type, tags;
  final bool official;
  final List<String> paths;

  bool allows(Uri link) => WebResource.validUrl(link.toString()) &&
      link.host == uri.host && !link.hasQuery &&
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
        final end = value.endsWith(r';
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

List<WebResource> _extractLiveLinks(({_LiveSource source, String body, _RobotsRules robots}) input) {
  final source = input.source;
  final document = html.parse(input.body);
  final found = <String, WebResource>{};
  for (final node in document.querySelectorAll('a[href], iframe[src], embed[src], object[data]').take(1500)) {
    final href = node.attributes['href'] ?? node.attributes['src'] ?? node.attributes['data'];
    if (href == null) continue;
    final Uri uri;
    try { uri = source.uri.resolve(href).removeFragment(); } on FormatException { continue; }
    if (!source.allows(uri) || !input.robots.allows(uri) || uri == source.uri) continue;
    final path = uri.path.toLowerCase();
    final pdf = path.endsWith('.pdf');
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    if (!pdf && name.contains('.') && !path.endsWith('.html') && !path.endsWith('.htm')) continue;
    final filename = name.replaceFirst(RegExp(r'\.(pdf|html?)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[_-]+'), ' ');
    final label = node.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final title = ('$label $filename').trim();
    if (title.isEmpty) continue;
    final url = uri.toString();
    found[url] = WebResource(title: title.length > 300 ? title.substring(0, 300) : title,
      url: url, sourceUrl: source.uri.toString(), publisher: source.publisher,
      official: source.official, type: source.type, format: pdf ? 'pdf' : 'page',
      tags: source.tags);
    if (found.length >= 300) break;
  }
  return found.values.toList();
}

class _LiveWebLookup {
  Future<List<_LiveSource>>? _sources;
  final _blockedUntil = <String, DateTime>{};
  final _cache = <String, ({DateTime at, Future<List<WebResource>> result})>{};
  Future<List<_LiveSource>> _loadSources() async {
    final raw = jsonDecode(await rootBundle.loadString('tool/education_search_sources.json')) as List;
    return raw.map((row) => _LiveSource(row as Map<String, dynamic>)).toList();
  }

  Stream<List<WebResource>> searchBatches(String query, WebFilter filter) async* {
    final terms = _tokens(query);
    final sources = await (_sources ??= _loadSources());
    final ranked = <({_LiveSource source, int score})>[];
    for (final source in sources) {
      final words = _tokens([source.tags, source.publisher, source.type].join(' '));
      if ((filter == WebFilter.official || terms.contains('official')) && !source.official) continue;
      if (terms.any((term) => _domains.contains(term) && !words.contains(term))) continue;
      if (terms.any((term) => _categories.contains(term) && term != source.type)) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes].contains(filter) &&
          source.type != filter.name) continue;
      ranked.add((source: source, score: terms.where(words.contains).length * 3 + (source.official ? 1 : 0)));
    }
    ranked.sort((a,b) => b.score.compareTo(a.score));
    final hosts = <String, List<_LiveSource>>{};
    for (final row in ranked) {
      hosts.putIfAbsent(row.source.uri.host, () => []).add(row.source);
    }
    final controller = StreamController<List<WebResource>>();
    // Different sites run in parallel; pages on the same host stay sequential.
    unawaited(Future.wait<void>(hosts.values.map((group) async {
      for (var i = 0; i < group.length; i++) {
        if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 1200));
        try {
          final batch = await _cached(group[i]);
          if (batch.isNotEmpty && !controller.isClosed) controller.add(batch);
        } catch (_) {
          // One unavailable source must not stop other sources.
        }
      }
    })).then<void>((_) { unawaited(controller.close()); }));
    yield* controller.stream;
  }

  Future<List<WebResource>> _cached(_LiveSource source) {
    final key = source.uri.toString();
    final cached = _cache[key];
    final now = DateTime.now();
    if (cached != null && now.difference(cached.at) < const Duration(minutes: 5)) return cached.result;
    final result = _fetch(source);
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
      final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 300;
      _blockedUntil[uri.host] = DateTime.now().add(Duration(seconds: math.max(300, seconds)));
    }
    if (response.statusCode != 200) return (status: response.statusCode, text: '', type: '');
    const cap = 512 * 1024;
    if ((response.contentLength ?? 0) > cap) throw const FormatException('Page too large');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 4))) {
      if (bytes.length + chunk.length > cap) throw const FormatException('Page too large');
      bytes.addAll(chunk);
    }
    return (status: 200, text: utf8.decode(bytes, allowMalformed: true),
      type: response.headers['content-type'] ?? '');
  }

  Future<List<WebResource>> _fetch(_LiveSource source) async {
    final client = http.Client();
    try {
      return await (() async {
        final rules = await _get(client, source.uri.resolve('/robots.txt'));
        if (![200,404,410].contains(rules.status)) return <WebResource>[];
        final robots = _RobotsRules(rules.text);
        if (!source.allows(source.uri) || !robots.allows(source.uri) || robots.delay > 2) return <WebResource>[];
        await Future<void>.delayed(Duration(milliseconds: (robots.delay*1000).ceil()));
        final page = await _get(client, source.uri);
        if (page.status != 200 || !page.type.toLowerCase().contains('html')) return <WebResource>[];
        return compute(_extractLiveLinks, (source: source, body: page.text, robots: robots));
      })().timeout(const Duration(seconds: 15));
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }
}
);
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

List<WebResource> _extractLiveLinks(({_LiveSource source, String body, _RobotsRules robots}) input) {
  final source = input.source;
  final document = html.parse(input.body);
  final found = <String, WebResource>{};
  for (final node in document.querySelectorAll('a[href], iframe[src], embed[src], object[data]').take(1500)) {
    final href = node.attributes['href'] ?? node.attributes['src'] ?? node.attributes['data'];
    if (href == null) continue;
    final Uri uri;
    try { uri = source.uri.resolve(href).removeFragment(); } on FormatException { continue; }
    if (!source.allows(uri) || !input.robots.allows(uri) || uri == source.uri) continue;
    final path = uri.path.toLowerCase();
    final pdf = path.endsWith('.pdf');
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    if (!pdf && name.contains('.') && !path.endsWith('.html') && !path.endsWith('.htm')) continue;
    final filename = name.replaceFirst(RegExp(r'\.(pdf|html?)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[_-]+'), ' ');
    final label = node.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final title = ('$label $filename').trim();
    if (title.isEmpty) continue;
    final url = uri.toString();
    found[url] = WebResource(title: title.length > 300 ? title.substring(0, 300) : title,
      url: url, sourceUrl: source.uri.toString(), publisher: source.publisher,
      official: source.official, type: source.type, format: pdf ? 'pdf' : 'page',
      tags: source.tags);
    if (found.length >= 300) break;
  }
  return found.values.toList();
}

class _LiveWebLookup {
  Future<List<_LiveSource>>? _sources;
  final _cache = <String, ({DateTime at, Future<List<WebResource>> result})>{};
  Future<List<_LiveSource>> _loadSources() async {
    final raw = jsonDecode(await rootBundle.loadString('tool/education_search_sources.json')) as List;
    return raw.map((row) => _LiveSource(row as Map<String, dynamic>)).toList();
  }

  Future<List<WebResource>> search(String query, WebFilter filter) async {
    final terms = _tokens(query);
    final sources = await (_sources ??= _loadSources());
    final ranked = <({_LiveSource source, int score})>[];
    for (final source in sources) {
      final words = _tokens([source.tags, source.publisher, source.type].join(' '));
      if ((filter == WebFilter.official || terms.contains('official')) && !source.official) continue;
      if (terms.any((term) => _domains.contains(term) && !words.contains(term))) continue;
      if (terms.any((term) => _categories.contains(term) && term != source.type)) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes].contains(filter) &&
          source.type != filter.name) continue;
      ranked.add((source: source, score: terms.where(words.contains).length * 3 + (source.official ? 1 : 0)));
    }
    ranked.sort((a,b) => b.score.compareTo(a.score));
    final hosts = <String>{};
    final selected = ranked.where((row) => hosts.add(row.source.uri.host)).take(3);
    final batches = await Future.wait(selected.map((row) => _cached(row.source)));
    return {for (final row in batches.expand((rows) => rows)) row.url: row}.values.toList();
  }

  Future<List<WebResource>> _cached(_LiveSource source) {
    final key = source.uri.toString();
    final cached = _cache[key];
    final now = DateTime.now();
    if (cached != null && now.difference(cached.at) < const Duration(minutes: 5)) return cached.result;
    final result = _fetch(source);
    _cache[key] = (at: now, result: result);
    return result;
  }

  Future<({int status, String text, String type})> _get(http.Client client, Uri uri) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    request.headers['User-Agent'] = _liveAgent;
    final response = await client.send(request).timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return (status: response.statusCode, text: '', type: '');
    const cap = 512 * 1024;
    if ((response.contentLength ?? 0) > cap) throw const FormatException('Page too large');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 4))) {
      if (bytes.length + chunk.length > cap) throw const FormatException('Page too large');
      bytes.addAll(chunk);
    }
    return (status: 200, text: utf8.decode(bytes, allowMalformed: true),
      type: response.headers['content-type'] ?? '');
  }

  Future<List<WebResource>> _fetch(_LiveSource source) async {
    final client = http.Client();
    try {
      return await (() async {
        final rules = await _get(client, source.uri.resolve('/robots.txt'));
        if (![200,404,410].contains(rules.status)) return <WebResource>[];
        final robots = _RobotsRules(rules.text);
        if (!source.allows(source.uri) || !robots.allows(source.uri) || robots.delay > 2) return <WebResource>[];
        await Future<void>.delayed(Duration(milliseconds: (robots.delay*1000).ceil()));
        final page = await _get(client, source.uri);
        if (page.status != 200 || !page.type.toLowerCase().contains('html')) return <WebResource>[];
        return compute(_extractLiveLinks, (source: source, body: page.text, robots: robots));
      })().timeout(const Duration(seconds: 15));
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }
}
