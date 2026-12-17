import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_issue_card.dart';

void main() {
  testWidgets('only chevron toggles error and warning cards', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: Column(children: [
        const StudioIssueCard(messages: ['Invalid JSON: Expected comma after array element at line 14 column 7.']),
        const StudioIssueCard(warning: true, messages: ['Missing optional caption']),
      ]),
    ))));
    final error = find.textContaining('Invalid JSON:');
    final warning = find.text('Missing optional caption');
    expect(error, findsOneWidget);
    expect(warning, findsNothing);
    await tester.tap(find.text('Fix this first'));
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    await tester.tap(find.byTooltip('Collapse errors'));
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await tester.tap(find.byTooltip('Expand errors'));
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    await tester.tap(find.text('Warnings (1)'));
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    await tester.tap(find.byTooltip('Expand warnings'));
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(find.byTooltip('Copy errors'), findsOneWidget);
    expect(find.byTooltip('Copy warnings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
