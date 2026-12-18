import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';

enum WebFilter { all, pdf, pyq, syllabus, notes, official }

class WebResource {
  const WebResource({required this.title, required this.url, required this.sourceUrl,
    required this.publisher, required this.official, required this.type,
    required this.format, required this.tags, this.checkedAt});
  final String title, url, sourceUrl, publisher, type, format, tags;
  final bool official;
  final String? checkedAt;
  bool get isPdf => format == 'pdf';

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
        !['syllabus', 'pyq', 'notes', 'notification', 'other'].contains(type)) return null;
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
  'download','view','show','latest','free','original','actual','paper','papers'};

String normalizeWebQuery(String value) => value.toLowerCase()
  .replaceAll(RegExp(r'[_-]+'), ' ')
  .replaceAllMapped(RegExp(r'\bgate(\d{4})\b'), (m) => 'gate ' + m[1]!)
  .replaceAll(RegExp(r'bihar engineering university'), 'beu')
  .replaceAll(RegExp(r'state board of technical education(?: bihar)?'), 'sbte')
  .replaceAll(RegExp(r'computer science(?:\s*(?:and|&)\s*(?:engineering|information technology))?'), 'cse')
  .replaceAll(RegExp(r'\bcs\b'), 'cse')
  .replaceAll(RegExp(r'artificial intelligence'), 'ai')
  .replaceAll(RegExp(r'previous year(?:s)?(?: question)?(?: papers?)?|question papers?|pyqs?'), 'pyq')
  .replaceAll(RegExp(r'curriculum|syllabi'), 'syllabus')
  .replaceAll(RegExp(r'\bb[. ]?tech\b'), 'btech')
  .replaceAllMapped(RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*sem(?:ester)?\b'), (m) => 'semester' + m[1]!)
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s*([1-8])\b'), (m) => 'semester' + m[1]!)
  .replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

Set<String> _tokens(String text) => normalizeWebQuery(text).split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word)).toSet();

class _IndexedResource {
  _IndexedResource(this.resource) : title = _tokens(resource.title),
    words = _tokens([resource.title, resource.publisher, resource.tags, resource.type, resource.format].join(' '));
  final WebResource resource;
  final Set<String> title, words;
}

class WebResourceIndex {
  WebResourceIndex(List<WebResource> resources)
    : resources = List.unmodifiable(resources), _index = resources.map(_IndexedResource.new).toList();
  final List<WebResource> resources;
  final List<_IndexedResource> _index;

  List<WebResource> search(String query, WebFilter filter) {
    final terms = _tokens(query.length > 200 ? query.substring(0, 200) : query);
    if (terms.isEmpty) return const [];
    final pdf = terms.remove('pdf') || filter == WebFilter.pdf;
    final official = terms.remove('official') || filter == WebFilter.official;
    final results = <({WebResource resource, int score})>[];
    for (final row in _index) {
      final resource = row.resource;
      if ((pdf && !resource.isPdf) || (official && !resource.official)) continue;
      if ([WebFilter.pyq, WebFilter.syllabus, WebFilter.notes].contains(filter) &&
          resource.type != filter.name) continue;
      if (!terms.every(row.words.contains)) continue;
      final score = terms.fold<int>(0, (sum, word) => sum + (row.title.contains(word) ? 5 : 2))
        + (resource.isPdf ? 4 : 0) + (resource.official ? 2 : 0);
      results.add((resource: resource, score: score));
    }
    results.sort((a,b) {
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : b.resource.title.compareTo(a.resource.title);
    });
    return results.map((row) => row.resource).toList(growable: false);
  }
}

WebResourceIndex decodeWebIndex(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map || raw['version'] != 1 || raw['resources'] is! List) {
    throw const FormatException('Invalid resource index');
  }
  final seen = <String>{};
  final items = <WebResource>[];
  for (final value in (raw['resources'] as List).take(4000)) {
    final item = WebResource.fromJson(value);
    if (item != null && seen.add(item.url)) items.add(item);
  }
  if (items.isEmpty) throw const FormatException('Empty resource index');
  return WebResourceIndex(items);
}

class WebResourceService {
  static final instance = WebResourceService();
  static const _asset = 'assets/education_search/index.json';
  static const _cacheKey = 'public_education_index_v1';
  static const _stampKey = 'public_education_index_stamp_v1';
  static const _maxBytes = 2 * 1024 * 1024;
  static final _endpoint = Uri.parse('https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/index.json');
  WebResourceIndex? _memory;
  Future<WebResourceIndex>? _loading;
  Future<WebResourceIndex?>? _refreshing;
  DateTime? _attempted;

  Future<WebResourceIndex> load() async {
    if (_memory != null) return _memory!;
    return _loading ??= _read().whenComplete(() => _loading = null);
  }

  Future<WebResourceIndex> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.length <= _maxBytes) {
        final index = await compute(decodeWebIndex, cached);
        _memory = index;
        return index;
      }
    } catch (_) {}
    final seed = await rootBundle.loadString(_asset);
    final index = await compute(decodeWebIndex, seed);
    _memory = index;
    return index;
  }

  Future<WebResourceIndex?> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<WebResourceIndex?> _refresh() async {
    await load();
    final now = DateTime.now();
    if (_attempted != null && now.difference(_attempted!) < const Duration(hours: 24)) return null;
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
      return index;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}
