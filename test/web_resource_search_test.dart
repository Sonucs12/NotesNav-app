import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/web_resource_search.dart';
import 'package:notesnav_app/ui/screens/web_search_screen.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';

class _LocalService extends WebResourceService {
  _LocalService(this.index);
  final WebResourceIndex index;
  int loads = 0, refreshes = 0;
  @override
  Future<WebResourceIndex> load() async { loads++; return index; }
  @override
  Future<WebResourceIndex?> refresh() async { refreshes++; return null; }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WebResourceIndex index;
  setUp(() async {
    index = decodeWebIndex(await rootBundle.loadString('assets/education_search/index.json'));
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

  test('unsafe resource URLs are rejected', () {
    for (final url in ['http://example.edu/a.pdf','javascript:alert(1)',
      'https://127.0.0.1/a.pdf','https://user@example.edu/a.pdf','https://host.local/a.pdf']) {
      expect(WebResource.validUrl(url), isFalse, reason: url);
    }
  });

  testWidgets('native web search uses cached index and opens the requested PDF', (tester) async {
    final service = _LocalService(index);
    PdfNote? opened;
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      service: service, onOpenPdf: (note) => opened = note)));
    await tester.pumpAndSettle();
    final field = tester.widget<AppSearchField>(find.byType(AppSearchField));
    await tester.enterText(find.byType(TextField), 'GATE 2027 CSE official syllabus PDF');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('GATE 2027 Computer Science and Information Technology syllabus'), findsOneWidget);
    await tester.tap(find.text('View PDF'));
    await tester.pumpAndSettle();
    expect(opened?.resolvedPdfUrl, endsWith('CS_GATE2027_Syllabus.pdf'));
    expect(service.loads, 1);
    expect(service.refreshes, 1);
    expect(tester.widget<AppSearchField>(find.byType(AppSearchField)), same(field));
    await tester.enterText(find.byType(TextField), 'no such resource 2099');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('No matching resource in our index. Try fewer keywords.'), findsOneWidget);
    expect(service.loads, 1);
    expect(service.refreshes, 1);
  });
}
