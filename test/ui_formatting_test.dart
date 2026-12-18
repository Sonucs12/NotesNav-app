import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_bottom_sheet.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';

void main() {
  test('page headers are slightly smaller and content text is unchanged in both themes', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      final original = ThemeData(useMaterial3: true, colorScheme: theme.colorScheme);
      expect(theme.textTheme.headlineMedium?.fontSize,
          26);
      expect(theme.appBarTheme.titleTextStyle?.fontSize, 19);
      expect(theme.textTheme.titleMedium?.fontSize,
          original.textTheme.titleMedium?.fontSize);
      expect(theme.textTheme.titleLarge?.fontSize,
          original.textTheme.titleLarge?.fontSize);
      expect(theme.textTheme.bodyMedium?.fontSize,
          original.textTheme.bodyMedium?.fontSize);
      expect(theme.textTheme.headlineMedium?.fontWeight, FontWeight.w700);
    }
  });

  testWidgets('section and sheet titles are bold and left aligned', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      home: const Scaffold(body: Column(children: [
        SectionCard(icon: Icons.book_outlined, title: 'Notes', children: []),
        SheetHeading(title: 'Filter quizzes', icon: Icons.filter_list_outlined),
      ])),
    ));
    for (final label in ['Notes', 'Filter quizzes']) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.fontWeight, FontWeight.w700);
      expect(text.textAlign, TextAlign.start);
    }
    expect(tester.takeException(), isNull);
  });
}
