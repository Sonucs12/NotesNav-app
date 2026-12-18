import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:notesnav_app/services/global_pdf_search.dart';
import 'package:notesnav_app/services/swr_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/ui/screens/global_search_screen.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/notes_pyq_tabs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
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
    now = now.add(const Duration(minutes: 6));
    await search.search('data mining');
    expect(calls, 2);
    await search.clear();
    await search.search('data mining');
    expect(calls, 3);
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
    await tester.pump(const Duration(milliseconds: 499));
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
