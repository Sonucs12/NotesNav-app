import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/web_resource_search.dart';
import 'package:notesnav_app/services/web_search_worker.dart';
import 'package:notesnav_app/services/global_search_history.dart';
import 'package:notesnav_app/services/web_search_session.dart';
import 'package:notesnav_app/ui/widgets/search_suggestions.dart';
import 'package:notesnav_app/ui/screens/web_search_screen.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:notesnav_app/ui/widgets/app_swipe_tab_pager.dart';
import 'package:notesnav_app/ui/widgets/skeleton.dart';
import 'package:notesnav_app/ui/widgets/web_search_illustration.dart';

class _LocalService extends WebResourceService {
  _LocalService(this.index);
  final WebResourceIndex index;
  int loads = 0, refreshes = 0;
  @override
  Future<WebResourceIndex> load() async { loads++; return index; }
  @override
  Future<WebResourceIndex?> refresh() async { refreshes++; return null; }
  @override
  Future<bool> liveRefreshDue(String query, WebFilter filter) async => false;
  @override
  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WebResourceIndex index;
  setUp(() {
    index = decodeWebIndex(_fixture);
  });

  test('Drive site query keeps scope through category filtering and discovery', () {
    const drive = WebResource(title: 'BEU electrical notes', url: 'https://drive.google.com/uc?id=abcdefghijk&export=download',
      sourceUrl: 'https://example.edu/notes', publisher: 'College', official: false,
      type: 'notes', format: 'pdf', tags: 'beu electrical');
    const other = WebResource(title: 'BEU electrical notes', url: 'https://example.edu/notes.pdf',
      sourceUrl: 'https://example.edu/notes', publisher: 'College', official: false,
      type: 'notes', format: 'pdf', tags: 'beu electrical');
    final engine = WebResourceIndex([drive, other]);
    expect(engine.search('site:drive.google.com BEU electrical notes', WebFilter.all), [drive]);
    expect(engine.search('BEU electrical Google Drive', WebFilter.notes), [drive]);
    expect(engine.search('BEU electrical notes', WebFilter.all), contains(other));
    expect(engine.search('site:drive.google.com', WebFilter.all), [drive]);
    final query = WebSearchQuery.parse('site:drive.google.com BEU electrical notes');
    expect(query.discoveryQuery, contains('drivesite'));
  });

  test('electrical machine singular plural Roman numeral and part matching', () async {
    final raw = await rootBundle.loadString('assets/education_search/competitive.json');
    final catalog = decodeWebIndex(raw);
    const other = WebResource(title: 'Electrical Machine-II BEU 2025',
      url: 'https://example.edu/part2.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'pyq', format: 'pdf',
      tags: 'beu electrical eee semester4 2025');
    final engine = WebResourceIndex([...catalog.resources, other]);
    final matches = engine.search('electrical machine 1 pyq beu', WebFilter.all);
    expect(matches.where((row) => row.isPdf && row.title.contains('2023')), isNotEmpty);
    expect(matches.where((row) => row.publisher == 'LNJPIT Chhapra'), isNotEmpty);
    expect(matches.where((row) => row.publisher == 'Scribd' && row.format == 'page'), isNotEmpty);
    expect(matches, isNot(contains(other)));
    expect(engine.search('Electrical Machines-I BEU PYQ', WebFilter.all).map((row) => row.url).toSet(),
      matches.map((row) => row.url).toSet());
  });

  test('only verified image metadata is admitted and it is not a PDF', () {
    final raw = <String, dynamic>{
      'title': 'BEU electrical scan', 'url': 'https://example.edu/paper.png',
      'sourceUrl': 'https://example.edu/papers', 'publisher': 'College',
      'official': false, 'type': 'pyq', 'format': 'image', 'tags': 'beu electrical'
    };
    expect(WebResource.fromJson(raw), isNull);
    raw['tags'] = 'beu electrical verifiedimage';
    final image = WebResource.fromJson(raw)!;
    expect(image.isImage, isTrue);
    expect(image.isPdf, isFalse);
    expect(WebResourceIndex([image]).search('beu electrical pyq', WebFilter.pyq), contains(image));
  });

  test('live metadata updates by URL and survives a new service instance', () async {
    SharedPreferences.setMockInitialValues({});
    const old = WebResource(title: 'Old syllabus', url: 'https://example.edu/test.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'syllabus', format: 'pdf', tags: 'cse', checkedAt: '2026-01-01');
    const updated = WebResource(title: 'Updated syllabus', url: 'https://example.edu/test.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'syllabus', format: 'pdf', tags: 'cse', checkedAt: '2026-02-01');
    const page = WebResource(title: 'CSE resource page', url: 'https://example.edu/cse',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'syllabus', format: 'page', tags: 'cse');
    final service = WebResourceService();
    await service.cacheLiveResources([old, page]);
    await service.cacheLiveResources([updated]);
    await service.cacheLiveResources([old]);
    final reloaded = await WebResourceService().load();
    expect(reloaded.resources.where((row) => row.url == old.url).single.title,
      'Updated syllabus');
    expect(reloaded.resources.any((row) => row.url == page.url), isTrue);
  });

  test('worker reuses the index and applies changed and removed resources', () async {
    final worker = WebSearchWorker();
    addTearDown(worker.dispose);
    const resource = WebResource(title: 'Quantum notes', url: 'https://example.edu/q.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'notes', format: 'pdf', tags: 'quantum');
    final first = await worker.rank(index, {resource.url: resource}, 'quantum', '');
    expect(first.tabs[WebFilter.all]!.matches.single.url, resource.url);
    final second = await worker.rank(index, {resource.url: resource}, 'quan', '');
    expect(second.suggestions, contains('quantum'));
    final third = await worker.rank(index, {}, 'quantum', '');
    expect(third.tabs[WebFilter.all]!.matches, isEmpty);
  });

  test('postings and trie update and invalidate cached searches by URL', () {
    const row = WebResource(title: 'Quantum computing notes',
      url: 'https://example.edu/q.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'notes', format: 'pdf', tags: 'quantum');
    const updated = WebResource(title: 'Robotics notes',
      url: 'https://example.edu/q.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'notes', format: 'pdf', tags: 'robotics');
    final engine = WebResourceIndex([row]);
    expect(engine.completeQuery('quan'), contains('quantum'));
    final first = engine.search('quantum', WebFilter.all);
    expect(first.single.url, row.url);
    expect(identical(first, engine.search('quantum', WebFilter.all)), isTrue);
    engine.applyChanges(upserts: [updated]);
    expect(engine.completeQuery('quan'), isEmpty);
    expect(engine.search('quantum', WebFilter.all), isEmpty);
    expect(engine.search('robotics', WebFilter.all).single.title, updated.title);
    engine.applyChanges(removals: [row.url]);
    expect(engine.search('robotics', WebFilter.all), isEmpty);
    expect(engine.resources, isEmpty);
  });

  test('saved public PDFs are reused when the app reloads the index', () async {
    SharedPreferences.setMockInitialValues({
      'public_education_discovered_v1': '[{"title":"Saved CSE paper","url":"https://example.edu/saved-paper.pdf","sourceUrl":"https://example.edu/","publisher":"Example","official":false,"type":"pyq","format":"pdf","tags":"cse"}]',
    });
    final loaded = await WebResourceService().load();
    expect(loaded.resources.any((r) => r.url == 'https://example.edu/saved-paper.pdf'), isTrue);
    expect(loaded.resources.any((r) => r.url.contains('CS_GATE2027_Syllabus.pdf')), isTrue);
  });

  test('web query history is separate, deduplicated and cleared on account change', () async {
    SharedPreferences.setMockInitialValues({});
    final web = GlobalSearchHistory(userId: 'alice', web: true);
    await web.remember('Python book', SearchSuggestionKind.subject);
    await web.remember('python  book', SearchSuggestionKind.subject);
    await web.remember('C++', SearchSuggestionKind.subject);
    expect(web.entries.value.length, 2);
    final reopened = GlobalSearchHistory(userId: 'alice', web: true);
    await reopened.load();
    expect(reopened.entries.value.first.title, 'C++');
    final global = GlobalSearchHistory(userId: 'alice');
    await global.load();
    expect(global.entries.value, isEmpty);
    await web.retire();
    await web.remember('ignored', SearchSuggestionKind.subject);
    final after = GlobalSearchHistory(userId: 'alice', web: true);
    await after.load();
    expect(after.entries.value, isEmpty);
  });

  testWidgets('web history saves the full input only on opening a result', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final history = GlobalSearchHistory(userId: 'click-history', web: true);
    const title = 'Python programming introduction with a deliberately long descriptive title for two-line truncation';
    const resource = WebResource(title: title, url: 'https://example.edu/python.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'notes', format: 'pdf', tags: 'python');
    PdfNote? opened;
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: _LocalService(WebResourceIndex([resource])), searchHistory: history,
      onOpenPdf: (note) => opened = note)));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'pyt');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'python');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(history.entries.value, isEmpty);
    final tabs = find.byType(AppSegmentedTabs<WebFilter>);
    tester.widget<AppSegmentedTabs<WebFilter>>(tabs).onChanged(WebFilter.notes);
    await tester.pumpAndSettle();
    expect(history.entries.value, isEmpty);
    final result = find.text(title);
    expect(tester.widget<Text>(result).maxLines, 2);
    expect(tester.widget<Text>(result).overflow, TextOverflow.ellipsis);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(opened?.title, title);
    expect(history.entries.value.map((entry) => entry.title), ['python']);
    await tester.pumpWidget(const SizedBox.shrink());
    final reopened = GlobalSearchHistory(userId: 'click-history', web: true);
    await reopened.load();
    expect(reopened.entries.value.map((entry) => entry.title), ['python']);
  });

  testWidgets('web search reuses history panel and fills or runs saved searches', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final history = GlobalSearchHistory(userId: 'alice', web: true);
    await history.remember('GATE 2027 CSE syllabus PDF', SearchSuggestionKind.subject);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: _LocalService(index), searchHistory: history, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    expect(find.byType(SearchSuggestions), findsOneWidget);
    expect(find.text('Recent searches'), findsOneWidget);
    await tester.tap(find.byTooltip('Use search text'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'GATE 2027 CSE syllabus PDF');
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(history.entries.value, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('web restores query, result counts and selected category without another fetch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final history = GlobalSearchHistory(userId: 'alice', web: true);
    final first = _LocalService(index);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: first, searchHistory: history, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'GATE 2027 CSE syllabus');
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pumpAndSettle();
    final tabs = find.byType(AppSegmentedTabs<WebFilter>);
    tester.widget<AppSegmentedTabs<WebFilter>>(tabs).onChanged(WebFilter.syllabus);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    final counts = tester.widget<AppSegmentedTabs<WebFilter>>(tabs).items.map((i) => i.count).toList();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final reopened = GlobalSearchHistory(userId: 'alice', web: true);
    final second = _LocalService(index);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: second, searchHistory: reopened, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'GATE 2027 CSE syllabus');
    expect(tester.widget<AppSegmentedTabs<WebFilter>>(tabs).selected, WebFilter.syllabus);
    expect(tester.widget<AppSegmentedTabs<WebFilter>>(tabs).items.map((i) => i.count).toList(), counts);
    expect(second.loads, 0);
    expect(second.refreshes, 0);
    // Restoring a ranked session must not create history without opening a result.
    expect(reopened.entries.value, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await reopened.retire();
    expect(await GlobalSearchHistory(userId: 'alice', web: true).readSession(), isNull);
  });

  test('web session serializes result identity, expanded tabs and scroll offsets', () {
    final rows = index.search('GATE 2027 CSE syllabus', WebFilter.all);
    final session = WebSearchSession(query: 'GATE 2027 CSE syllabus', preference: '',
      filter: WebFilter.syllabus, rankedAt: DateTime.now().millisecondsSinceEpoch,
      tabs: {for (final f in WebFilter.values) f: (matches: rows, related: <WebResource>[])},
      expanded: {WebFilter.syllabus}, offsets: {WebFilter.syllabus: 120.5});
    final decoded = WebSearchSession.decode(session.encode())!;
    expect(decoded.query, session.query);
    expect(decoded.ready, isTrue);
    expect(decoded.fresh, isTrue);
    expect(decoded.filter, WebFilter.syllabus);
    expect(decoded.tabs[WebFilter.all]!.matches.map((r) => r.url), rows.map((r) => r.url));
    expect(decoded.expanded, {WebFilter.syllabus});
    expect(decoded.offsets[WebFilter.syllabus], 120.5);
    String view(String query) => WebSearchSession(query: query, preference: session.preference,
      filter: WebFilter.all, rankedAt: session.rankedAt, tabs: const {}, expanded: const {},
      offsets: const {WebFilter.all: 77}).encodeView();
    final restored = WebSearchSession.decode(session.encode(), view: view(session.query))!;
    expect(restored.offsets[WebFilter.all], 77);
    expect(restored.filter, WebFilter.all);
    expect(restored.ready, isTrue);
    expect(WebSearchSession.decode(session.encode(), view: view('other'))!.filter, WebFilter.syllabus);
    expect(WebSearchSession.decode('invalid'), isNull);
  });

  test('general subject notes can match a university query without claiming affiliation', () {
    const dbms = WebResource(title: 'Database Management System notes',
      url: 'https://example.edu/dbms.pdf', sourceUrl: 'https://example.edu/notes',
      publisher: 'Example', official: false, type: 'notes', format: 'pdf', tags: 'generalnotes dbms');
    const os = WebResource(title: 'Operating System notes',
      url: 'https://example.edu/os.php', sourceUrl: 'https://example.edu/notes',
      publisher: 'Example', official: false, type: 'notes', format: 'page', tags: 'generalnotes os');
    final combined = WebResourceIndex([dbms, os]);
    expect(combined.search('BEU CSE 5th sem DBMS notes', WebFilter.notes), [dbms]);
    expect(combined.search('BEU CSE 5th sem notes', WebFilter.notes), isEmpty);
    expect(combined.search('BEU DBMS official notes', WebFilter.notes), isEmpty);
    expect(combined.search('BEU DBMS PYQ', WebFilter.pyq), isEmpty);
    expect(dbms.generalNotes, isTrue);
  });

  test('Drive link variants are one search result and display source attribution', () {
    const first = WebResource(title: 'Python notes', url: 'https://drive.google.com/uc?export=download&id=abcDEF123456',
      sourceUrl: 'https://example.edu/notes', publisher: 'Example', official: false,
      type: 'notes', format: 'pdf', tags: 'generalnotes python');
    const second = WebResource(title: 'Python notes', url: 'https://drive.google.com/uc?id=abcDEF123456&export=download',
      sourceUrl: 'https://example.edu/other', publisher: 'Example', official: false,
      type: 'notes', format: 'pdf', tags: 'generalnotes python');
    expect(first.identity, second.identity);
    expect(first.sourceLabel, 'Example · Google Drive');
    expect(WebResourceIndex([first, second]).search('Python notes', WebFilter.notes), hasLength(1));
  });

  test('bundled index can be decoded', () async {
    final bundled = decodeWebIndex(await rootBundle.loadString('assets/education_search/index.json'));
    expect(bundled.resources, isNotEmpty);
  });

  test('official GATE syllabus query returns the direct PDF', () {
    final matches = index.search('GATE 2027 CSE official syllabus PDF', WebFilter.all);
    expect(matches, hasLength(1));
    final result = matches.single;
    expect(result.official && result.isPdf, isTrue);
    expect(result.url, endsWith('CS_GATE2027_Syllabus.pdf'));
    expect(index.search('GATE 2025 CSE syllabus PDF', WebFilter.all), isEmpty);
    final note = result.asNote();
    expect(note.id, startsWith('web-'));
    expect(note.resolvedPdfUrl, result.url);
    expect(note.isPremium, isFalse);
    expect(note.subjectName, 'Web resources');
    expect(note.semesterName, 'External');
  });

  test('related PDFs include shared GATE aptitude and older CSE without changing exact results', () {
    const older = WebResource(title: 'GATE 2026 CSE syllabus',
      url: 'https://example.edu/cs2026.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: true, type: 'syllabus', format: 'pdf', tags: 'gate cse 2026');
    final combined = WebResourceIndex([...index.resources, older]);
    const query = 'GATE 2027 CSE syllabus PD';
    final matches = combined.search(query, WebFilter.all);
    expect(matches, hasLength(1));
    expect(matches.single.title, contains('2027'));
    final related = combined.relatedPdfs(query, WebFilter.all, matches: matches);
    expect(related.map((r) => r.url), containsAll([older.url,
      'https://gate2027.iitm.ac.in/static/doc/GATE2027_Syllabus/GA_GATE2027_Syllabus.pdf']));
    expect(related.every((r) => r.isPdf && r.tags.contains('gate')), isTrue);
  });

  test('misspelled aptitude search ranks general aptitude first', () {
    final matches = index.search('gate cse appitude sllabus', WebFilter.all);
    expect(matches.first.url, endsWith('GA_GATE2027_Syllabus.pdf'));
    expect(matches.any((r) => r.url.endsWith('CS_GATE2027_Syllabus.pdf')), isTrue);
    expect(index.search('syllabus', WebFilter.all), hasLength(4));
    expect(index.search('syllabus', WebFilter.all, preference: 'BEU CSE semester2').first.publisher,
      'Bihar Engineering University');
  });

  test('semester and source filters do not mislabel archive pages', () {
    final matches = index.search('BEU CSE 5th sem PYQ', WebFilter.all);
    expect(matches, isNotEmpty);
    expect(matches.every((r) => r.type == 'pyq'), isTrue);
    expect(matches.where((r) => r.format == 'page').every((r) => !r.official), isTrue);
    expect(index.search('BEU CSE 5th sem PYQ official', WebFilter.all), isEmpty);
    final sbte = index.search('SBTE CSE semester 5 syllabus', WebFilter.pdf);
    expect(sbte, isNotEmpty);
    expect(sbte.every((r) => r.type == 'syllabus' && r.isPdf), isTrue);
  });

  test('direct PDFs outrank matching pages and replace their source page', () {
    final page = index.resources.firstWhere((r) => r.type == 'pyq');
    final direct = WebResource(title: page.title, url: 'https://example.edu/paper.pdf',
      sourceUrl: page.url, publisher: page.publisher, official: false,
      type: 'pyq', format: 'pdf', tags: page.tags);
    final matches = WebResourceIndex([...index.resources, direct])
      .search('BEU CSE 5th sem PYQ', WebFilter.all);
    expect(matches.first.url, direct.url);
    expect(matches.any((r) => r.url == page.url), isFalse);
    expect(matches.where((r) => !r.isPdf), isNotEmpty);
  });

  test('competitive aliases keep exam documents separate and support EEE books', () {
    const isro = WebResource(title: 'ISRO Civil PYQ 2023', url: 'https://www.isro.gov.in/civil.pdf',
      sourceUrl: 'https://www.isro.gov.in/', publisher: 'ISRO', official: true,
      type: 'pyq', format: 'pdf', tags: 'isro civil 2023');
    const rrb = WebResource(title: 'RRB JE Civil syllabus', url: 'https://www.rrbajmer.gov.in/je.pdf',
      sourceUrl: 'https://www.rrbajmer.gov.in/', publisher: 'RRB', official: true,
      type: 'syllabus', format: 'pdf', tags: 'rrbje civil');
    const book = WebResource(title: 'Electrical Machinery — P.S. Bimbhra', url: 'https://example.edu/book',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'book', format: 'page', tags: 'electrical eee electrical machines psbimbhra verifiedbook');
    final search = WebResourceIndex([isro, rrb, book]);
    expect(search.search('issro civil 2023 pyq', WebFilter.pyq), [isro]);
    expect(search.search('rrb je civil syllabus', WebFilter.syllabus), [rrb]);
    expect(search.search('ssc je civil syllabus', WebFilter.syllabus), isEmpty);
    expect(search.search('p s bimbhra books', WebFilter.book), [book]);
    expect(search.search('eee books', WebFilter.book), [book]);
  });

  test('book search excludes inherited exam titles and ranks curated textbooks', () {
    const exam = WebResource(title: 'final final', url: 'https://jeffe.cs.illinois.edu/teaching/algorithms/exams/final.pdf',
      sourceUrl: 'https://jeffe.cs.illinois.edu/teaching/algorithms/', publisher: 'University of Illinois',
      official: false, type: 'book', format: 'pdf', tags: 'dsa algorithms');
    const book = WebResource(title: 'Introduction to Algorithms — Cormen',
      url: 'https://mitpress.mit.edu/9780262046305/introduction-to-algorithms/',
      sourceUrl: 'https://mitpress.mit.edu/', publisher: 'MIT Press',
      official: true, type: 'book', format: 'page', tags: 'dsa algorithms cormen verifiedbook');
    final search = WebResourceIndex([exam, book]);
    expect(search.search('dsa books', WebFilter.book), [book]);
    expect(search.search('beu dsa 3rd sem notes', WebFilter.book), [book]);
    expect(search.search('cormen book', WebFilter.book), [book]);
    expect(search.resources, [book]);
    expect(search.search('eng math 1', WebFilter.book), isEmpty);
  });

  test('author-specific textbook queries do not return unrelated PDFs', () {
    const bali = WebResource(title: 'Engineering Mathematics — N. P. Bali',
      url: 'https://example.edu/bali', sourceUrl: 'https://example.edu/bali',
      publisher: 'Publisher catalogue', official: false, type: 'book', format: 'page',
      tags: 'npbali mathematics semester3');
    const calculus = WebResource(title: 'Calculus',
      url: 'https://example.edu/calculus.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'book', format: 'pdf',
      tags: 'engineering mathematics');
    final books = WebResourceIndex([bali, calculus]);
    expect(books.search('np bali math 3rd sem pdf', WebFilter.all), [bali]);
    expect(books.search('N.P. Bali book', WebFilter.pdf), isEmpty);
    expect(books.search('BEU CSE 3rd sem mathematics book', WebFilter.book), contains(calculus));
  });

  test('query parser understands aliases, optional fields and different word order', () {
    for (final query in ['Bihar Engineering University CSE 3rd sem PYQ',
      'pyq semester 3 CSE BEU', 'CSE third semester question papers BEU']) {
      final parsed = WebSearchQuery.parse(query);
      expect(parsed.universities, {'beu'});
      expect(parsed.branches, {'cse'});
      expect(parsed.semesters, {3});
      expect(parsed.categories, {'pyq'});
      expect(parsed.termsFor(WebFilter.syllabus), {'beu','cse','semester3','syllabus'});
    }
    expect(WebSearchQuery.parse('Aryabhatta Knowledge University semester III').universities, {'aku'});
    expect(WebSearchQuery.parse('State Board of Technical Education Bihar').universities, {'sbte'});
    expect(WebSearchQuery.parse('pyq 3rd sem').universities, isEmpty);
    expect(WebSearchQuery.parse('pyq 3rd sem').branches, isEmpty);
    expect(WebSearchQuery.parse('Mathematics III unit 3 2025').semesters, isEmpty);
    expect(WebSearchQuery.parse('NP Bali maths 3rd sem PDF').authors, {'npbali'});
    expect(WebSearchQuery.parse('give me python book').topics, {'python'});
  });

  test('category tabs replace category terms, keep other constraints and avoid unrelated books', () {
    const paper = WebResource(title: 'BEU CSE 5th semester question paper',
      url: 'https://example.edu/5.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'pyq', format: 'pdf',
      tags: 'beu cse semester5');
    const notes = WebResource(title: 'BEU CSE 5th semester notes',
      url: 'https://example.edu/notes.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'notes', format: 'pdf',
      tags: 'beu cse semester5');
    const book = WebResource(title: 'Python textbook',
      url: 'https://example.edu/python.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'book', format: 'pdf', tags: 'python cse');
    final all = WebResourceIndex([...index.resources, paper, notes, book]);
    const query = 'BEU CSE 5th sem syllabus';
    expect(all.search(query, WebFilter.pyq), contains(paper));
    expect(all.search(query, WebFilter.notes), [notes]);
    expect(all.search(query, WebFilter.book), isEmpty);
    expect(all.search(query, WebFilter.all).every((r) => r.type == 'syllabus'), isTrue);
    expect(all.search('5th sem pyq', WebFilter.all), contains(paper));
    expect(all.search('BEU Python notes', WebFilter.book), [book]);
    expect(all.search('unknown subject notes', WebFilter.book), isEmpty);
    expect(all.search('GATE 2027 CSE syllabus', WebFilter.pdf).every((r) => r.type == 'syllabus' && r.isPdf), isTrue);
  });

  testWidgets('switching tabs keeps typed query and reuses completed live results', (tester) async {
    final service = _CountingTabService(index);
    const query = 'BEU CSE 5th sem syllabus';
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(initialQuery: query,
      service: service, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(service.calls[WebFilter.all], 1);
    final field = tester.widget<AppSearchField>(find.byType(AppSearchField));
    final tabs = find.byType(AppSegmentedTabs<WebFilter>);
    tester.widget<AppSegmentedTabs<WebFilter>>(tabs).onChanged(WebFilter.pyq);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(service.calls[WebFilter.pyq], isNull);
    expect(service.queries[WebFilter.all], isNot(contains('syllabus')));
    expect(service.calls.values.fold<int>(0, (a, b) => a + b), 1);
    expect(find.text('BEU CSE 5th semester question paper collection'), findsOneWidget);
    tester.widget<AppSegmentedTabs<WebFilter>>(tabs).onChanged(WebFilter.all);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(service.calls[WebFilter.all], 1);
    expect(tester.widget<AppSearchField>(find.byType(AppSearchField)), same(field));
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, query);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('IoT search cannot match unrelated DBMS papers through collection tags', () {
    const dbms = WebResource(title: 'Database Management Systems question paper',
      url: 'https://example.edu/dbms.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'pyq', format: 'pdf',
      tags: 'beu cse iot semester5');
    const iot = WebResource(title: 'Internet of Things question paper',
      url: 'https://example.edu/iot.pdf', sourceUrl: 'https://example.edu/',
      publisher: 'Example', official: false, type: 'pyq', format: 'pdf',
      tags: 'beu cse semester5');
    final combined = WebResourceIndex([dbms, iot]);
    expect(combined.search('iot beu', WebFilter.pyq), [iot]);
    expect(combined.search('beu Internet of Things', WebFilter.pyq), [iot]);
  });

  testWidgets('large result lists build only visible rows and do not refetch on tab switch', (tester) async {
    final pages = [
      for (var i = 0; i < 145; i++) WebResource(title: 'IoT question paper page ${i.toString().padLeft(3, '0')}',
        url: 'https://example.edu/iot/$i', sourceUrl: 'https://example.edu/',
        publisher: 'Example', official: false, type: 'pyq', format: 'page', tags: 'beu iot'),
    ];
    final service = _CountingTabService(WebResourceIndex(pages));
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(initialQuery: 'iot beu',
      service: service, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('145 matching resources'), findsOneWidget);
    final counted = tester.widget<AppSegmentedTabs<WebFilter>>(find.byType(AppSegmentedTabs<WebFilter>));
    expect(counted.items.firstWhere((item) => item.value == WebFilter.all).count, 145);
    expect(counted.items.firstWhere((item) => item.value == WebFilter.pyq).count, 145);
    expect(counted.items.map((item) => item.value), [WebFilter.all, WebFilter.notes,
      WebFilter.pyq, WebFilter.syllabus, WebFilter.book, WebFilter.official]);
    expect(find.text('IoT question paper page 000'), findsOneWidget);
    expect(find.text('IoT question paper page 144'), findsNothing);
    final tabs = find.byType(AppSegmentedTabs<WebFilter>);
    tester.widget<AppSegmentedTabs<WebFilter>>(tabs).onChanged(WebFilter.pyq);
    await tester.pumpAndSettle();
    expect(service.calls.values.fold<int>(0, (a, b) => a + b), 1);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Search websites'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('web search uses debounce, shared skeleton and swipe tabs', (tester) async {
    final service = _CountingTabService(index);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(service: service, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Explore the educational web'), findsOneWidget);
    expect(tester.widget<AppSegmentedTabs<WebFilter>>(find.byType(AppSegmentedTabs<WebFilter>))
      .items.every((item) => item.count == null), isTrue);
    expect(find.byType(SkeletonSectionList), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(service.loads, 0);
    expect(service.refreshes, 0);
    final field = find.byType(TextField);
    await tester.enterText(field, 'G');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, 'GATE');
    await tester.pump();
    expect(find.byType(SkeletonSectionList), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 40));
    expect(service.calls, isEmpty);
    expect(service.loads, 0);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();
    expect(service.calls[WebFilter.all], 1);
    expect(service.loads, 1);
    await tester.drag(find.byType(AppSwipeTabPager), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedTabs<WebFilter>>(find.byType(AppSegmentedTabs<WebFilter>)).selected,
      WebFilter.notes);
    expect(service.calls.values.fold<int>(0, (a,b) => a+b), 1);
    tester.widget<AppSegmentedTabs<WebFilter>>(find.byType(AppSegmentedTabs<WebFilter>)).onChanged(WebFilter.notes);
    await tester.pumpAndSettle();
    expect(find.text('No notes resources available.'), findsOneWidget);
    expect(find.byType(WebSearchIllustration), findsOneWidget);
    expect(find.textContaining('External resources may change'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('all empty categories use their own label, icon and message', (tester) async {
    const expected = {
      WebFilter.all: ('Web', Icons.description_outlined, 'No matching resources found.'),
      WebFilter.pdf: ('PDFs', Icons.picture_as_pdf_outlined, 'No PDF resources available.'),
      WebFilter.pyq: ('PYQs', Icons.quiz_outlined, 'No PYQ resources available.'),
      WebFilter.syllabus: ('Syllabus', Icons.list_alt_rounded, 'No syllabus resources available.'),
      WebFilter.notes: ('Notes', Icons.description_outlined, 'No notes resources available.'),
      WebFilter.book: ('Books', Icons.menu_book_rounded, 'No book resources available.'),
      WebFilter.official: ('Official', Icons.verified_outlined, 'No official resources available.'),
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body:
        WebSearchIllustration(empty: true, filter: entry.key))));
      expect(find.text(entry.value.$1), findsOneWidget);
      expect(find.byIcon(entry.value.$2), findsOneWidget);
      expect(find.text(entry.value.$3), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('live discovery skips sufficient exact PDFs but not page-only or missing years', () {
    final official = index.search('GATE 2027 CSE syllabus', WebFilter.all);
    expect(index.needsLive('GATE 2027 CSE syllabus', WebFilter.all, ranked: official), isFalse);
    expect(index.needsLive('GATE 2025 CSE syllabus', WebFilter.all), isTrue);
    expect(index.needsLive('BEU CSE 5th sem PYQ', WebFilter.all), isTrue);
  });

  testWidgets('exact official cached syllabus does not start live discovery', (tester) async {
    final service = _CountingTabService(index);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(initialQuery: 'GATE 2027 CSE syllabus',
      service: service, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    expect(service.loads, 1);
    expect(service.calls, isEmpty);
    expect(find.text('GATE 2027 Computer Science and Information Technology syllabus'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('unsafe resource URLs are rejected', () {
    for (final url in ['http://example.edu/a.pdf','javascript:alert(1)',
      'https://127.0.0.1/a.pdf','https://user@example.edu/a.pdf','https://host.local/a.pdf']) {
      expect(WebResource.validUrl(url), isFalse, reason: url);
    }
  });

  testWidgets('native web search uses cached index and opens the requested PDF', (tester) async {
    void expectNoSearchShortcuts() {
      for (final label in ['Find more resources on the web', 'Google', 'Scribd', 'Studocu']) {
        expect(find.text(label, skipOffstage: false), findsNothing);
      }
    }
    final service = _LocalService(index);
    PdfNote? opened;
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: service, onOpenPdf: (note) => opened = note)));
    await tester.pumpAndSettle();
    final field = tester.widget<AppSearchField>(find.byType(AppSearchField));
    await tester.enterText(find.byType(TextField), 'GATE 2027 CSE official syllabus PDF');
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();
    expect(find.text('GATE 2027 Computer Science and Information Technology syllabus'), findsOneWidget);
    expect(find.text('View PDF'), findsNothing);
    expect(find.text('Original source'), findsNothing);
    expectNoSearchShortcuts();
    expect(find.text('Related PDFs'), findsOneWidget);
    await tester.tap(find.text('GATE 2027 Computer Science and Information Technology syllabus'));
    await tester.pumpAndSettle();
    expect(opened?.resolvedPdfUrl, endsWith('CS_GATE2027_Syllabus.pdf'));
    expect(service.loads, 1);
    expect(service.refreshes, 1);
    expect(tester.widget<AppSearchField>(find.byType(AppSearchField)), same(field));
    await tester.enterText(find.byType(TextField), 'no such resource 2099');
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();
    expect(find.text('No matching resources found.'), findsOneWidget);
    expect(find.text('Search websites'), findsNothing);
    expectNoSearchShortcuts();
    expect(service.loads, 1);
    expect(service.refreshes, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('live results update the list without recreating the search field', (tester) async {
    final service = _StreamingService(index);
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(service: service, onOpenPdf: (_) {})));
    await tester.pumpAndSettle();
    final field = tester.widget<AppSearchField>(find.byType(AppSearchField));
    await tester.enterText(find.byType(TextField), 'syllabus');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 600));
    // Good local results wait 2 s before the network search starts.
    await tester.pump(const Duration(seconds: 2));
    expect(service.calls, 1);
    service.controller.add([const WebResource(title: 'New syllabus', url: 'https://example.edu/new.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: true,
      type: 'syllabus', format: 'pdf', tags: 'syllabus')]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    unawaited(service.controller.close());
    await tester.pumpAndSettle();
    expect(find.text('5 matching resources'), findsOneWidget);
    final tabs = tester.widget<AppSegmentedTabs<WebFilter>>(find.byType(AppSegmentedTabs<WebFilter>));
    expect(tabs.items.firstWhere((item) => item.value == WebFilter.all).count, 5);
    expect(tabs.items.firstWhere((item) => item.value == WebFilter.syllabus).count, 5);
    expect(find.byType(DecoratedSliver), findsOneWidget);
    expect(tester.widget<AppSearchField>(find.byType(AppSearchField)), same(field));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _StreamingService extends _LocalService {
  _StreamingService(super.index);
  final controller = StreamController<List<WebResource>>();
  int calls = 0;
  @override
  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) {
    calls++;
    return controller.stream;
  }
}

// Fixed fixtures keep ranking tests independent of the daily index refresh.
const _fixture = r'''{"version":1,"resources":[{"title":"GATE 2027 Computer Science and Information Technology syllabus","url":"https://gate2027.iitm.ac.in/static/doc/GATE2027_Syllabus/CS_GATE2027_Syllabus.pdf","sourceUrl":"https://gate2027.iitm.ac.in/exam_papers_and_syllabus","publisher":"GATE 2027 · IIT Madras","official":true,"type":"syllabus","format":"pdf","tags":"gate 2027 cse"},{"title":"GATE 2027 General Aptitude syllabus","url":"https://gate2027.iitm.ac.in/static/doc/GATE2027_Syllabus/GA_GATE2027_Syllabus.pdf","sourceUrl":"https://gate2027.iitm.ac.in/exam_papers_and_syllabus","publisher":"GATE 2027 · IIT Madras","official":true,"type":"syllabus","format":"pdf","tags":"gate 2027 ga"},{"title":"BEU B.Tech Computer Science and Engineering syllabus (1st and 2nd semesters, 2024 onwards)","url":"https://beu-bih.ac.in/assets/static/doc/syllabus/BTech/Group%20B/Computer%20Science%20%26%20Engineering.pdf","sourceUrl":"https://beu-bih.ac.in/academics/Syllabus/B.Tech","publisher":"Bihar Engineering University","official":true,"type":"syllabus","format":"pdf","tags":"beu btech cse semester1 semester2 2024"},{"title":"SBTE Bihar Diploma CSE 5th semester syllabus (2024–25)","url":"https://sbte.bihar.gov.in/uploads/Syllabus/2024-25/S05/18.%20Computer%20Science%20and%20Engineering.pdf","sourceUrl":"https://sbte.bihar.gov.in/curriculum","publisher":"SBTE Bihar","official":true,"type":"syllabus","format":"pdf","tags":"sbte bihar diploma polytechnic cse semester5 2024 2025"},{"title":"BEU CSE 5th semester question paper collection","url":"https://www.beuconnect.in/pyq/cse/5th-sem","sourceUrl":"https://www.beuconnect.in/pyq/cse/5th-sem","publisher":"BEU Connect","official":false,"type":"pyq","format":"page","tags":"beu btech cse semester5"},{"title":"BEU CSE 5th semester Artificial Intelligence question paper transcripts","url":"https://www.beuconnect.in/pyq/cse/5th-sem/artificial-intelligence","sourceUrl":"https://www.beuconnect.in/pyq/cse/5th-sem","publisher":"BEU Connect","official":false,"type":"pyq","format":"page","tags":"beu btech cse ai semester5"},{"title":"BEU and AKU B.Tech CSE question paper archive","url":"https://www.akubihar.com/btech-cs-question-papers.html","sourceUrl":"https://www.akubihar.com/btech-cs-question-papers.html","publisher":"AKU Bihar (independent)","official":false,"type":"pyq","format":"page","tags":"beu aku btech cse semester3 semester4 semester5 semester6 semester7 semester8"}]}''';

class _CountingTabService extends _LocalService {
  _CountingTabService(super.index);
  final calls = <WebFilter, int>{};
  final queries = <WebFilter, String>{};
  @override
  Stream<List<WebResource>> liveSearchBatches(String query, WebFilter filter) async* {
    calls.update(filter, (n) => n + 1, ifAbsent: () => 1);
    queries[filter] = query;
  }
}
