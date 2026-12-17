import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/guide_screen.dart';

void main() {
  testWidgets('guide opens both topics and retains shared navigation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GuideScreen()));
    await tester.tap(find.text('How to create notes'));
    await tester.pumpAndSettle();
    expect(find.text('What is PDF Studio?'), findsOneWidget);
    expect(find.text('Generate the JSON'), findsOneWidget);
    expect(find.text('Generate your PDF'), findsOneWidget);
    expect(find.text('Using NotesNav MCP'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('How to use Library Space'));
    await tester.pumpAndSettle();
    expect(find.text('Why I created Library Space'), findsOneWidget);
    expect(find.textContaining('scattered across Downloads', findRichText: true), findsOneWidget);
    expect(find.text('What is Library Space?'), findsOneWidget);
    expect(find.text('Pin recent files'), findsOneWidget);
    expect(find.textContaining('original device files remain unchanged', findRichText: true), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('How to create notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
