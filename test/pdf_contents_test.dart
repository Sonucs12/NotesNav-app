import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_contents/pdf_heading_detector.dart';
import 'package:notesnav_app/features/pdf_contents/pdf_contents_controller.dart';
import 'package:notesnav_app/features/pdf_contents/pdf_contents_sheet.dart';

PdfHeadingLine line(String text, double height, double top, {double? bold}) =>
  (text: text, height: height, left: 30.0, top: top, right: 300.0, bottom: top-height,
    boldFraction: bold);

void main() {
  test('detects unit and numbered subheading without ordinary paragraphs', () {
    final result = detectPdfHeadings([
      (page: 2, height: 800.0, lines: [
        line('Unit 1: Introduction to AI', 20, 700),
        line('1.1 Search techniques', 14, 650),
        line('This is a long ordinary paragraph describing how the algorithms work in practice.', 10, 620),
        line('Another ordinary paragraph containing a sentence about the topic in this chapter.', 10, 600),
        line('Page 2', 10, 20),
      ]),
    ]);
    expect(result.map((e) => e.title), ['Unit 1: Introduction to AI', '1.1 Search techniques']);
    expect(result.map((e) => e.depth), [0, 1]);
    expect(result.every((e) => e.page == 2), isTrue);
  });

  test('rejects equation fragments, branding, labels and prose despite large glyphs', () {
    final result = detectPdfHeadings([
      (page: 4, height: 800.0, lines: [
        line('NotesNav', 22, 765),
        line('UNIT 1', 22, 725),
        line('Basic Linear Algebra', 18, 685),
        line('Characteristic equation', 16, 645),
        line('2 + S2λ - |A| = 0', 20, 605),
        line('S1 = 1 + 1 + 3 = 5', 20, 565),
        line('S2 = (1×3 - 2×2) + (1×3 - 1×1)', 20, 525),
        line('Answer: Characteristic equation: λ', 20, 485),
        line('[BEU MVVI]', 20, 445),
        line('dt (', 20, 405),
        line('This is an ordinary paragraph with enough text to estimate body height.', 10, 365),
        line('Another ordinary paragraph describing the calculation in this chapter.', 10, 345),
      ]),
    ]);
    expect(result.map((e) => e.title), [
      'UNIT 1', 'Basic Linear Algebra', 'Characteristic equation',
    ]);
    expect(result.map((e) => e.depth), [0, 1, 2]);
  });

  test('overlapping glyph bounds do not count as heading spacing', () {
    final result = detectPdfHeadings([
      (page: 2, height: 800.0, lines: [
        line('This is a long ordinary paragraph describing how the algorithms work in practice.', 10, 700),
        line('Ordinary Wrapped Text', 12, 695),
        line('Another ordinary paragraph containing a sentence about the topic in this chapter.', 10, 690),
      ]),
    ]);
    expect(result, isEmpty);
  });

  test('detects only three levels and skips deeply numbered headings', () {
    final result = detectPdfHeadings([
      (page: 1, height: 800.0, lines: [
        line('UNIT 1', 22, 740),
        line('1.1 Search Techniques', 18, 700),
        line('1.1.1 Heuristic Search', 15, 660),
        line('1.1.1.1 Detailed Example', 18, 620),
        line('This is a long ordinary paragraph describing how search algorithms work.', 10, 580),
        line('Another ordinary paragraph containing a sentence about the topic.', 10, 550),
      ]),
    ]);
    expect(result.map((e) => e.title), [
      'UNIT 1', '1.1 Search Techniques', '1.1.1 Heuristic Search',
    ]);
    expect(result.map((e) => e.depth), [0, 1, 2]);
  });

  test('preserves hierarchy between background batches', () {
    final result = detectPdfHeadingBatch((
      inSection: true, previousDepth: 1,
      pages: [(page: 5, height: 800.0, lines: [
        line('Heuristic Search', 15, 700),
        line('This is a long ordinary paragraph describing how search algorithms work.', 10, 660),
        line('Another ordinary paragraph containing a sentence about the topic.', 10, 630),
      ])],
    ));
    expect(result.single.depth, 2);
  });

  test('actual bold weight takes priority over size and inline emphasis', () {
    final result = detectPdfHeadings([
      (page: 2, height: 800.0, lines: [
        line('UNIT 1', 20, 740, bold: 1),
        line('Overview', 18, 700, bold: 1),
        line('In simple words', 10, 660, bold: .95),
        line('Large ordinary fragment', 14, 620, bold: 0),
        line('Partly Bold Fragment', 15, 580, bold: .4),
        line('S1 = 1 + 1 + 3 = 5', 20, 540, bold: 1),
        line('This is an entirely bold sentence describing the subject.', 10, 500, bold: 1),
        line('Another ordinary paragraph describing the subject and its features.', 10, 460, bold: 0),
        line('A further ordinary paragraph explaining the contents of this unit.', 10, 430, bold: 0),
      ]),
    ]);
    expect(result.map((e) => e.title), ['UNIT 1', 'Overview', 'In simple words']);
    expect(result.map((e) => e.depth), [0, 1, 2]);
  });

  test('empty scanned page produces no guessed headings', () {
    expect(detectPdfHeadings([(page: 1, height: 800.0, lines: <PdfHeadingLine>[])]), isEmpty);
  });

  testWidgets('TOC smoothly moves following headings and retains nested collapse state', (tester) async {
    final controller = PdfContentsController();
    controller.state.value = const PdfContentsState(original: true, finished: true, entries: [
      PdfContentsEntry(title: 'Unit 1', page: 1, depth: 0),
      PdfContentsEntry(title: 'Overview', page: 2, depth: 1),
      PdfContentsEntry(title: 'Intelligence', page: 3, depth: 2),
      PdfContentsEntry(title: 'Unit 2', page: 4, depth: 0),
    ]);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PdfContentsSheet(controller: controller))));
    double nextTop() => tester.getTopLeft(find.text('Unit 2')).dy;
    final open = nextTop();
    await tester.tap(find.byTooltip('Collapse heading').last);
    await tester.pumpAndSettle();
    expect(find.text('Intelligence'), findsNothing);
    final nestedClosed = nextTop();
    expect(nestedClosed, lessThan(open));
    await tester.tap(find.byTooltip('Collapse heading'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    final closing = nextTop();
    await tester.pumpAndSettle();
    final closed = nextTop();
    expect(closing, lessThan(nestedClosed));
    expect(closing, greaterThan(closed));
    expect(find.text('Overview'), findsNothing);
    await tester.tap(find.byTooltip('Expand heading'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    expect(nextTop(), greaterThan(closed));
    expect(nextTop(), lessThan(nestedClosed));
    await tester.pumpAndSettle();
    expect(nextTop(), closeTo(nestedClosed, .01));
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Intelligence'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('contents expand and select heading without a selected page footer', (tester) async {
    final controller = PdfContentsController();
    controller.state.value = const PdfContentsState(original: true, finished: true, entries: [
      PdfContentsEntry(title: 'Unit 1', page: 1, depth: 0),
      PdfContentsEntry(title: 'Subheading', page: 3, depth: 1),
      PdfContentsEntry(title: 'Intelligence', page: 4, depth: 2),
    ]);
    PdfContentsEntry? picked;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {picked = await showPdfContentsSheet(context, controller);},
        child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Table of Contents'), findsOneWidget);
    expect(find.textContaining('Selected page'), findsNothing);
    expect(tester.getCenter(find.byTooltip('Collapse heading').first).dx,
      greaterThan(tester.getCenter(find.text('1')).dx));
    expect(tester.widget<Text>(find.text('Unit 1')).style?.fontWeight, FontWeight.w700);
    expect(tester.widget<Text>(find.text('Subheading')).style?.fontWeight, FontWeight.w600);
    expect(tester.widget<Text>(find.text('Intelligence')).style?.fontWeight, FontWeight.w400);
    for (final title in ['Unit 1', 'Subheading', 'Intelligence']) {
      expect(tester.widget<Text>(find.text(title)).style?.letterSpacing, 0);
    }
    await tester.tap(find.byTooltip('Collapse heading').first);
    await tester.pumpAndSettle();
    expect(find.text('Subheading'), findsNothing);
    await tester.tap(find.byTooltip('Expand heading'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subheading'));
    await tester.pumpAndSettle();
    expect(picked?.page, 3);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
