import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/app_select.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  testWidgets('compact search matches filter action height even with clear icon', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.light),
      home: Scaffold(body: Row(spacing: 8, children: [
        Expanded(child: AppSearchField(hintText: 'Search', compact: true, onChanged: (_) {})),
        SizedBox.square(dimension: UiSpacing.compactSearchHeight,
          child: IconButton.filledTonal(onPressed: () {}, icon: const Icon(Icons.tune))),
      ]))));
    final field = find.byType(AppSearchField);
    expect(tester.getSize(field).height, closeTo(UiSpacing.compactSearchHeight, 1));
    final original = tester.widget<TextField>(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)), same(original));
    await tester.enterText(find.byType(TextField), 'test');
    await tester.pumpAndSettle();
    expect(tester.getSize(field).height, closeTo(UiSpacing.compactSearchHeight, 1));
    expect(find.byTooltip('Clear'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reselecting a tab does not notify listeners', (tester) async {
    var changes = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSegmentedTabs<String>(
      selected: 'all',
      items: const [AppTabItem(value: 'all', label: 'All'), AppTabItem(value: 'history', label: 'History')],
      onChanged: (_) => changes++,
    ))));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(changes, 0);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(changes, 1);
  });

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
  testWidgets('selection sheet options align with its title inset', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showAppSelectSheet<String>(
          context: context, title: 'Branch',
          options: const [SelectOption(value: 'cse', label: 'CSE')], selected: null,
        ),
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(find.byType(ListTile)).contentPadding,
        const EdgeInsets.symmetric(horizontal: 20));
    await tester.tap(find.text('CSE'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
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
