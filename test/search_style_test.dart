import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/app_select.dart';

void main() {
  testWidgets('search uses the card-family fill and clears the query', (tester) async {
    String query = '';
    final theme = appTheme(Brightness.dark);
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Scaffold(body: AppSearchField(hintText: 'Search', onChanged: (v) => query = v)),
    ));
    final box = tester.widget<AnimatedContainer>(find.descendant(
      of: find.byType(AppSearchField), matching: find.byType(AnimatedContainer),
    ).first);
    expect((box.decoration as BoxDecoration).color, theme.colorScheme.surfaceContainerHighest);
    await tester.enterText(find.byType(TextField), 'test');
    await tester.pumpAndSettle();
    expect(query, 'test');
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(query, '');
  });
  testWidgets('selectors use the shared card', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      home: const Scaffold(body: AppSelectGroup(children: [Text('University')])),
    ));
    expect(find.byType(Card), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
