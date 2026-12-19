import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/services/global_search_history.dart';
import 'package:notesnav_app/ui/screens/web_search_screen.dart';
import 'package:notesnav_app/ui/widgets/search_suggestions.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/app_select.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  testWidgets('optional hints rotate only while the input is empty', (tester) async {
    var changes = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSearchField(
      hintText: 'Search', rotatingHints: const ['Books: R.S. Khurmi', 'Notes: BEU CSE 3rd sem'],
      onChanged: (_) => changes++,
    ))));
    final original = tester.widget<TextField>(find.byType(TextField));
    expect(find.text('Search'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Books: R.S. Khurmi'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)), same(original));
    expect(find.descendant(of: find.byType(AppSearchField),
      matching: find.byType(AnimatedSwitcher)), findsOneWidget);
    // Let the switcher's outgoing child finish and be removed on the next frame.
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Notes: BEU CSE 3rd sem'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)), same(original));
    expect(changes, 0);
    await tester.enterText(find.byType(TextField), 'Python');
    await tester.pump(const Duration(seconds: 4));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Python');
    expect(tester.widget<TextField>(find.byType(TextField)), same(original));
    expect(changes, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('web suggestions scroll with the page and keep an independent list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final history = GlobalSearchHistory(web: true, userId: 'web-scroll-test');
    for (var i = 0; i < 5; i++) {
      await history.rememberQuery('Example search $i');
    }
    await tester.pumpWidget(MaterialApp(home: WebSearchScreen(
      onOpenPdf: (_) {}, searchHistory: history,
    )));
    await tester.pumpAndSettle();
    final intro = find.byKey(const PageStorageKey('web-search-intro-all'));
    final suggestions = find.byType(SearchSuggestions);
    expect(find.descendant(of: intro, matching: suggestions), findsOneWidget);
    final list = find.descendant(of: suggestions, matching: find.byType(Scrollable));
    final inner = tester.state<ScrollableState>(list);
    expect(inner.position.maxScrollExtent, greaterThan(0));
    final outer = tester.state<ScrollableState>(
      find.descendant(of: intro, matching: find.byType(Scrollable)).first);
    final heading = find.text('Recent searches');
    final header = find.ancestor(of: heading, matching: find.byType(Row)).first;
    expect(tester.getSize(header).height, lessThanOrEqualTo(36));
    expect(tester.getTopLeft(header).dy - tester.getTopLeft(suggestions).dy, closeTo(2, .01));
    expect(tester.widget<ListView>(intro).padding, const EdgeInsets.only(top: 4, bottom: 12));
    final start = tester.getTopLeft(heading).dy;
    inner.position.jumpTo(inner.position.maxScrollExtent);
    await tester.pump();
    expect(tester.getTopLeft(heading).dy, start);
    expect(outer.position.maxScrollExtent, greaterThan(0));
    outer.position.jumpTo(80);
    await tester.pump();
    expect(tester.getTopLeft(heading).dy, lessThan(start));
    expect(tester.takeException(), isNull);
  });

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
