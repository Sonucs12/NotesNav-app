import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:notesnav_app/services/global_pdf_search.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:notesnav_app/ui/widgets/youtube_lecture_action.dart';
import 'package:notesnav_app/services/global_search_history.dart';
import 'package:notesnav_app/services/swr_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/ui/screens/global_search_screen.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/notes_pyq_tabs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('history stores only typed queries, persists and isolates accounts', () async {
    final history = GlobalSearchHistory(userId: 'alice');
    await history.rememberQuery('Artificial Intell');
    await history.rememberQuery(' ARTIFICIAL  INTELLIGENCE ');
    expect(history.entries.value.map((e) => e.title), [
      'ARTIFICIAL  INTELLIGENCE', 'Artificial Intell',
    ]);
    expect(history.entries.value.first.kind, SearchSuggestionKind.subject);
    final reopened = GlobalSearchHistory(userId: 'alice');
    await reopened.load();
    expect(reopened.entries.value.map((e) => e.title), history.entries.value.map((e) => e.title));
    final bob = GlobalSearchHistory(userId: 'bob');
    await bob.load();
    expect(bob.entries.value, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().map((key) => prefs.getString(key)).join(), isNot(contains('https://')));
    for (var i = 0; i < 35; i++) {
      await history.remember('Topic $i', SearchSuggestionKind.subject);
    }
    expect(history.entries.value.length, 30);
    expect(history.entries.value.first.title, 'Topic 34');
    await history.remove(history.entries.value.first);
    expect(history.entries.value.first.title, 'Topic 33');
    await history.retire();
    await history.rememberQuery('ignored after logout');
    final afterLogout = GlobalSearchHistory(userId: 'alice');
    await afterLogout.load();
    expect(afterLogout.entries.value, isEmpty);
  });

  testWidgets('local suggestion fills search and starts immediately without fetching while filtering', (tester) async {
    final history = GlobalSearchHistory(userId: 'alice');
    await history.remember('Data Mining', SearchSuggestionKind.subject);
    await history.remember('Computer Networks', SearchSuggestionKind.subject);
    final queries = <String>[];
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      history: history, search: (q) async { queries.add(q); return [
        SearchPdfResult.fromJson({'id': 'n', 'title': 'Data Mining Unit 1', 'subjectName': 'Data Mining'}),
      ]; },
      purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (_) {}, onToggleOffline: (_) {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Recent searches'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, 'Data');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.text('Computer Networks'), findsNothing);
    expect(queries, isEmpty);
    await tester.tap(find.byKey(const ValueKey('search-suggestion-data mining')));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'Data Mining');
    expect(queries, ['data mining']);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(NoteTile, 'Data Mining Unit 1'), findsOneWidget);
    expect(queries, ['data mining']);
    await tester.tap(find.widgetWithText(NoteTile, 'Data Mining Unit 1'));
    await tester.pumpAndSettle();
    expect(history.entries.value.first.title, 'Data Mining');
    expect(history.entries.value.any((e) => e.title == 'Data Mining Unit 1'), isFalse);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Recent searches'), findsOneWidget);
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(history.entries.value, isEmpty);
    expect(find.text('Recent searches'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('PDF-only search shares ranking, deduplicates requests and removes premium URLs', () async {
    int calls = 0;
    var now = DateTime(2026, 1, 1);
    final search = GlobalPdfSearch(cache: SwrCache(now: () => now), get: (uri) async {
      calls++;
      expect(uri.path, '/api/search');
      expect(uri.queryParameters, {'q': 'data mining', 'scope': 'pdfs'});
      return http.Response(jsonEncode({
        'posts': [{'id':'post','title':'Never show this'}],
        'pdfs': [
          {'id':'2','title':'Data Mining PYQ','isPremium':true,'cloudinaryUrl':'https://private.invalid/a.pdf'},
          {'id':'1','title':'Data Mining Notes','subjectName':'Data Mining','universityAcronym':'BEU'},
          {'id':'1','title':'Duplicate'},
        ],
      }), 200);
    });
    final pair = await Future.wait([search.search(' Data Mining '), search.search('data mining')]);
    expect(calls, 1);
    expect(pair.first.map((r) => r.note.id), ['2','1']);
    expect(pair.first.first.note.isPyq, isTrue);
    expect(pair.first.first.note.resolvedPdfUrl, isNull);
    expect(pair.first.last.subtitle, 'BEU · Data Mining');
    await search.search('DATA MINING');
    expect(calls, 1);
    now = now.add(const Duration(minutes: 31));
    await search.search('data mining');
    expect(calls, 2);
    await search.clear();
    await search.search('data mining');
    expect(calls, 3);
  });

  test('true SWR emits stale immediately, deduplicates refresh and skips equal updates', () async {
    var now = DateTime(2026, 1, 1);
    var calls = 0;
    Completer<http.Response>? gate;
    http.Response response(String title) => http.Response(jsonEncode({
      'pdfs': [{'id': 'n', 'title': title}],
    }), 200);
    final search = GlobalPdfSearch(cache: SwrCache(now: () => now), get: (_) async {
      calls++;
      return gate == null ? response('AI Unit 1') : await gate!.future;
    });
    final cold = await search.watch('AI').toList();
    expect(cold.single.single.note.title, 'AI Unit 1');
    now = now.add(const Duration(minutes: 29));
    expect((await search.watch('ai').toList()).single.single.note.title, 'AI Unit 1');
    expect(calls, 1);
    now = now.add(const Duration(minutes: 2));
    gate = Completer<http.Response>();
    final first = StreamIterator(search.watch('AI'));
    final second = StreamIterator(search.watch('ai'));
    expect(await first.moveNext(), isTrue);
    expect(first.current.single.note.title, 'AI Unit 1');
    expect(await second.moveNext(), isTrue);
    final next1 = first.moveNext();
    final next2 = second.moveNext();
    // Complete the pending API only after the stale results were emitted.
    await Future<void>.delayed(Duration.zero);
    gate!.complete(response('AI Unit 2'));
    expect(await next1, isTrue);
    expect(await next2, isTrue);
    expect(first.current.single.note.title, 'AI Unit 2');
    expect(second.current.single.note.title, 'AI Unit 2');
    expect(await first.moveNext(), isFalse);
    expect(await second.moveNext(), isFalse);
    expect(calls, 2);
    now = now.add(const Duration(minutes: 31));
    gate = Completer<http.Response>()..complete(response('AI Unit 2'));
    expect((await search.watch('AI').toList()).length, 1);
    expect(calls, 3);
    gate = Completer<http.Response>()..complete(http.Response('unavailable', 503));
    now = now.add(const Duration(minutes: 31));
    expect((await search.watch('AI').toList()).single.single.note.title, 'AI Unit 2');
    expect(calls, 4);
  });

  testWidgets('stale results stay visible while refresh runs and clearing ignores old results', (tester) async {
    var cancellations = 0;
    final updates = StreamController<List<SearchPdfResult>>.broadcast(
      onCancel: () => cancellations++,
    );
    SearchPdfResult note(String title) => SearchPdfResult.fromJson({'id': 'n', 'title': title});
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      search: (_) async => const [],
      watchSearch: (_, onMiss) => updates.stream,
      purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (_) {}, onToggleOffline: (_) {},
    )));
    await tester.enterText(find.byType(TextField), 'AI');
    await tester.pump(const Duration(milliseconds: 701));
    updates.add([note('AI Unit 1')]);
    await tester.pumpAndSettle();
    expect(find.text('AI Unit 1'), findsOneWidget);
    updates.add([note('AI Unit 2')]);
    await tester.pumpAndSettle();
    expect(find.text('AI Unit 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    updates.add([note('AI Unit 3')]);
    await tester.pumpAndSettle();
    expect(find.text('AI Unit 3'), findsNothing);
    expect(cancellations, 1);
    await tester.pumpWidget(const SizedBox());
    // A broadcast controller can close even after its last listener cancels.
    // Do not block a guarded widget pump on a cancelled single-listener stream.
    unawaited(updates.close());
    await tester.pump();
  });

  test('search metadata stays compact without losing cached branch details', () {
    final result = SearchPdfResult.fromJson({
      'id': 'n', 'title': 'Artificial Intelligence Unit5', 'universityAcronym': 'BEU',
      'subjectName': 'Artificial Intelligence', 'semesterName': '5th semester',
      'branches': ['CSE AIML', 'CSE', 'CSE IoT', 'CSE AI', 'CSE'],
    });
    expect(result.compactMetadata, 'BEU · 5th Sem · 4 branches');
    expect(result.details.last.value, 'CSE AIML, CSE, CSE IoT, CSE AI');
    final cached = SearchPdfResult.fromCacheJson(result.toCacheJson());
    expect(cached.compactMetadata, result.compactMetadata);
    expect(cached.details, result.details);
    final legacy = SearchPdfResult.fromCacheJson({'note': result.note.toJson(), 'subtitle': result.subtitle});
    expect(legacy.compactMetadata, result.compactMetadata);
    expect(legacy.details, result.details);
    final all = SearchPdfResult.fromJson({
      'id': 'a', 'title': 'Math', 'semesterName': '1st Year',
      'branches': ['1st Year all Branch'], 'universityAcronym': 'BEU',
    });
    expect(all.compactMetadata, 'BEU · 1st Year · All branches');
  });

  testWidgets('locked search menu adds to Space and preserves read-only details', (tester) async {
    PdfNote? opened;
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      search: (_) async => [SearchPdfResult.fromJson({
        'id': 'n', 'title': 'AI Unit 5', 'isPremium': true, 'universityAcronym': 'BEU',
        'subjectName': 'Artificial Intelligence', 'semesterName': '5th semester',
        'branches': ['CSE AIML', 'CSE', 'CSE IoT', 'CSE AI'],
      })], purchasedIds: const {}, offlineIds: const {},
      offlineService: OfflinePdfService(userId: 'space-search-test'),
      onOpenNote: (note) => opened = note, onToggleOffline: (_) {},
    )));
    await tester.enterText(find.byType(TextField), 'AI');
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    expect(find.text('BEU · 5th Sem · 4 branches'), findsOneWidget);
    expect(find.text('CSE AIML, CSE, CSE IoT, CSE AI'), findsNothing);
    await tester.longPress(find.text('AI Unit 5'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Space'), findsOneWidget);
    expect(find.text('Find video lectures'), findsOneWidget);
    expect(find.byType(YoutubeLogo), findsOneWidget);
    expect(find.text('Save offline'), findsNothing);
    await tester.tap(find.text('Add to Space'));
    await tester.pumpAndSettle();
    expect(find.text('Add 1 file'), findsOneWidget);
    await tester.tap(find.text('Add 1 file'));
    await tester.pumpAndSettle();
    final saved = (await LibraryStore('space-search-test').load()).single;
    expect(saved.isPdfReference, isTrue);
    expect(saved.recentNote?.isPremium, isTrue);
    expect(saved.recentNote?.subjectName, 'Artificial Intelligence');
    await tester.longPress(find.text('AI Unit 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PDF information'));
    await tester.pumpAndSettle();
    expect(find.text('CSE AIML, CSE, CSE IoT, CSE AI'), findsOneWidget);
    expect(find.text('Add to Space'), findsNothing);
    expect(find.text('Find video lectures'), findsNothing);
    expect(find.text('Open PDF'), findsNothing);
    expect(find.text('Unlock PDF'), findsNothing);
    expect(find.text('Save offline'), findsNothing);
    expect(find.text('Copy title'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(opened, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI Unit 5'));
    expect(opened?.id, 'n');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('intro waits for navigation and animates only its isolated content', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => GlobalSearchScreen(search: (_) async => const [],
          purchasedIds: const {}, offlineIds: const {},
          onOpenNote: (_) {}, onToggleOffline: (_) {}),
      )), child: const Text('Open search')),
    ))));
    await tester.tap(find.text('Open search'));
    await tester.pump();
    final fade = find.byKey(const ValueKey('global-search-intro-fade'));
    final content = find.byKey(const ValueKey('global-search-intro-content'));
    double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), 0);
    // Route durations differ by platform. Step through the transition rather
    // than assuming it finishes at a specific test-clock timestamp.
    final route = ModalRoute.of(tester.element(fade))!;
    for (var i = 0; i < 24 && opacity() == 0; i++) {
      if (route.animation?.status != AnimationStatus.completed) expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(opacity(), greaterThan(0));
    expect(opacity(), lessThan(1));
    final staticContent = tester.widget(content);
    final searchField = tester.widget(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 30));
    expect(identical(tester.widget(content), staticContent), isTrue);
    expect(identical(tester.widget(find.byType(TextField)), searchField), isTrue);
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await tester.enterText(find.byType(TextField), 'AI');
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(opacity(), 1); // Clearing does not replay the introduction.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('search introduction returns on clear and on every new opening', (tester) async {
    Widget screen(int opening) => MaterialApp(home: GlobalSearchScreen(
      key: ValueKey(opening),
      search: (_) async => const [], purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (_) {}, onToggleOffline: (_) {},
    ));
    await tester.pumpWidget(screen(1));
    await tester.pumpAndSettle();
    expect(find.text('Search beyond your semester'), findsOneWidget);
    expect(find.text('Type a subject name or PDF title.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isFalse);
    await tester.enterText(find.byType(TextField), 'AI');
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    expect(find.text('Search beyond your semester'), findsNothing);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Search beyond your semester'), findsOneWidget);
    await tester.pumpWidget(screen(2));
    await tester.pumpAndSettle();
    expect(find.text('Search beyond your semester'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('search only fetches after typing stops, including on submit', (tester) async {
    final queries = <String>[];
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      search: (query) async { queries.add(query); return const []; },
      purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (_) {}, onToggleOffline: (_) {},
    )));
    final field = find.byType(TextField);
    await tester.enterText(field, 'Da');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(field, 'Data');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(field, 'Data Mining');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 699));
    expect(queries, isEmpty);
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pumpAndSettle();
    expect(queries, ['data mining']);
    await tester.enterText(field, 'OS');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Clear'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(queries, ['data mining']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('global search keeps title series together inside a subject', (tester) async {
    SearchPdfResult result(String id, String title) => SearchPdfResult.fromJson({
      'id': id, 'title': title, 'universityAcronym': 'BEU',
      'subjectName': 'Artificial Intelligence', 'semesterName': '5th semester',
    });
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      search: (_) async => [
        result('a2', 'AI Unit2'),
        result('b2', 'Artificial Intelligence Unit2'),
        result('a1', 'AI Unit1'),
        result('b1', 'Artificial Intelligence Unit1'),
      ], purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (_) {}, onToggleOffline: (_) {},
    )));
    await tester.enterText(find.byType(TextField), 'AI');
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    expect(tester.widgetList<NoteTile>(find.byType(NoteTile)).map((tile) => tile.note.id),
      ['a1','a2','b1','b2']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('global search debounces, shows shared tabs and routes locked PDF taps', (tester) async {
    var calls = 0;
    PdfNote? opened;
    await tester.pumpWidget(MaterialApp(home: GlobalSearchScreen(
      search: (query) async {
        calls++;
        return const [
          SearchPdfResult(PdfNote(id:'n', title:'OS Notes', isPremium:true), 'BEU · OS'),
          SearchPdfResult(PdfNote(id:'p', title:'OS PYQ', isPyq:true), 'BEU · OS'),
        ];
      }, purchasedIds: const {}, offlineIds: const {},
      onOpenNote: (note) => opened = note, onToggleOffline: (_) {},
    )));
    expect(calls, 0);
    await tester.enterText(find.byType(TextField), 'OS');
    await tester.pump(const Duration(milliseconds: 699));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.widgetWithText(NoteTile, 'OS Notes'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await tester.tap(find.text('OS Notes'));
    expect(opened?.id, 'n');
    final pager = find.byKey(const ValueKey('global-search-tab-pager'));
    expect(find.descendant(of: pager, matching: find.byType(Scrollbar)), findsNothing);
    expect(find.descendant(of: pager, matching: find.byType(RawScrollbar)), findsNothing);
    expect(find.descendant(of: pager, matching: find.byType(Opacity)), findsNothing);
    String selected() => tester.widget<NotesPyqTabs>(find.byType(NotesPyqTabs)).selected;
    expect(selected(), 'notes');
    expect(tester.getRect(pager).left, 0);
    expect(tester.getRect(pager).right, tester.view.physicalSize.width / tester.view.devicePixelRatio);
    await tester.drag(pager, Offset(-tester.getSize(pager).width * .8, 0));
    await tester.pumpAndSettle();
    expect(selected(), 'pyq');
    expect(find.text('OS PYQ').hitTestable(), findsOneWidget);
    await tester.drag(pager, Offset(tester.getSize(pager).width * .8, 0));
    await tester.pumpAndSettle();
    expect(selected(), 'notes');
    expect(find.text('OS Notes').hitTestable(), findsOneWidget);
    await tester.tap(find.text('PYQs'));
    await tester.pumpAndSettle();
    expect(selected(), 'pyq');
    expect(find.text('OS PYQ').hitTestable(), findsOneWidget);
    expect(calls, 1);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('OS PYQ'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
