import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/guide_screen.dart';
import 'package:notesnav_app/ui/widgets/reading_paragraph.dart';

void main() {
  testWidgets('guide opens all topics and retains shared navigation', (tester) async {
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
    await tester.ensureVisible(find.text('How to use Web search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('How to use Web search'));
    await tester.pumpAndSettle();
    expect(find.text('What is Web search?'), findsOneWidget);
    expect(find.text('Choose a category'), findsOneWidget);
    expect(find.text('Save for offline study'), findsOneWidget);
    expect(find.textContaining('Google Drive', findRichText: true), findsWidgets);
    expect(find.textContaining('General subject notes', findRichText: true), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('How to use Web search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notice and focus guides open from the index', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GuideScreen()));
    for (final (link, heading) in const [
      ('How to use Official notices', 'What are Official notices?'),
      ('How to use Focus Mode', 'What is Focus Mode?'),
    ]) {
      await tester.ensureVisible(find.text(link));
      await tester.pumpAndSettle();
      await tester.tap(find.text(link));
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(link), findsOneWidget);
    }
  });

  testWidgets('reading paragraphs emphasize only marked keywords', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ReadingParagraph('Try **Focus Mode**.')),
    ));
    final paragraph = tester.widget<Text>(find.byType(Text));
    expect(paragraph.style?.fontSize, 15);
    final span = paragraph.textSpan! as TextSpan;
    expect(span.toPlainText(), 'Try Focus Mode.');
    expect(span.children!.first.style, isNull);
    expect(span.children![1].style?.fontWeight, FontWeight.w700);
  });
}
