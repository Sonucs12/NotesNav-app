import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/pdf_page_counter.dart';

void main() {
  testWidgets('page label displays current and total and follows changes', (tester) async {
    Widget page(int current) => MaterialApp(
      home: Scaffold(body: PdfPageLabel(current: current, total: 24)),
    );
    await tester.pumpWidget(page(3));
    expect(find.text('3 / 24'), findsOneWidget);
    await tester.pumpWidget(page(12));
    expect(find.text('12 / 24'), findsOneWidget);
    expect(find.text('3 / 24'), findsNothing);
  });

  testWidgets('counter stays hidden before PDF is ready', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PdfPageCounter(
        builder: (onReady, onPageChanged) => const SizedBox.expand(),
      )),
    ));
    expect(find.byType(PdfPageLabel), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
