import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/app_select.dart';

void main() {
  testWidgets('page picker displays real colors in row and selection sheet', (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSelectRow<String>(
      label: 'Page color', value: 'white',
      options: const [
        SelectOption(value: 'white', label: 'White', swatch: Colors.white),
        SelectOption(value: 'gray', label: 'Light grey', swatch: Color(0xFFF2F4F5)),
        SelectOption(value: 'yellow', label: 'Light yellow', swatch: Color(0xFFFFF9DF)),
      ],
      onChanged: (value) => picked = value,
    ))));
    expect(tester.widget<SelectColorSwatch>(find.byType(SelectColorSwatch)).color, Colors.white);
    await tester.tap(find.text('Page color'));
    await tester.pumpAndSettle();
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(tiles.map((tile) => (tile.leading as SelectColorSwatch).color),
      [Colors.white, const Color(0xFFF2F4F5), const Color(0xFFFFF9DF)]);
    await tester.tap(find.text('Light yellow'));
    await tester.pumpAndSettle();
    expect(picked, 'yellow');
    expect(tester.takeException(), isNull);
  });

  for (final entry in {
    'University': Icons.account_balance_outlined,
    'Branch': Icons.account_tree_outlined,
    'Semester': Icons.calendar_today_outlined,
    'Subject': Icons.menu_book_outlined,
  }.entries) {
    testWidgets('${entry.key} sheet uses row icons and text-only heading', (tester) async {
      String? selected;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            selected = await showAppSelectSheet<String>(
              context: context, title: entry.key,
              options: const [
                SelectOption(value: 'a', label: 'Option A'),
                SelectOption(value: 'b', label: 'Option B'),
              ],
              selected: 'a',
            );
          },
          child: const Text('Choose'),
        ),
      ))));
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(find.text(entry.key), findsOneWidget);
      expect(find.byIcon(entry.value), findsNWidgets(2));
      final tiles = tester.widgetList<ListTile>(find.byType(ListTile));
      expect(tiles.every((tile) => tile.shape == const RoundedRectangleBorder()), isTrue);
      final icon = tester.widget<Icon>(find.byIcon(entry.value).first);
      expect(icon.color, Theme.of(tester.element(find.byIcon(entry.value).first)).colorScheme.primary);
      expect(find.byIcon(Icons.list_alt_outlined), findsNothing);
      expect(tester.widget<Text>(find.text('Option A')).style?.fontWeight, FontWeight.w500);
      expect(find.byIcon(Icons.check), findsOneWidget);
      await tester.tap(find.text('Option B'));
      await tester.pumpAndSettle();
      expect(selected, 'b');
      expect(tester.takeException(), isNull);
    });
  }
}
