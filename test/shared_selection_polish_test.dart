import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_select.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  test('shared dialog and segmented controls use the same theme-aware border', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      final expected = UiSpacing.controlBorder(theme.colorScheme);
      expect((theme.dialogTheme.shape as RoundedRectangleBorder).side, expected);
      expect(theme.segmentedButtonTheme.style?.side?.resolve({}), expected);
      expect(expected.width, 1);
    }
  });

  testWidgets('count text is centered in the shared badge', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSegmentedTabs<String>(
      items: const [
        AppTabItem(value: 'notes', label: 'Notes', count: 2),
        AppTabItem(value: 'pyqs', label: 'PYQs', count: 0),
      ],
      selected: 'notes', onChanged: (_) {},
    ))));
    for (final number in ['2', '0']) {
      final text = find.text(number);
      final badge = find.ancestor(of: text, matching: find.byType(Container)).first;
      expect(tester.getCenter(text).dx, closeTo(tester.getCenter(badge).dx, 0.1));
      expect(tester.getCenter(text).dy, closeTo(tester.getCenter(badge).dy, 0.1));
    }
  });

  testWidgets('selector hover spans full card width with no gaps between rows', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: Scaffold(body: AppSelectGroup(children: [
      for (final label in ['University', 'Branch', 'Subject'])
        AppSelectRow<String>(label: label, value: 'a',
          options: const [SelectOption(value: 'a', label: 'Option A')],
          onChanged: (_) {}),
    ]))));
    final card = tester.getRect(find.byType(Card));
    final rows = find.descendant(of: find.byType(Card), matching: find.byType(InkWell));
    expect(rows, findsNWidgets(3));
    for (var i = 0; i < 3; i++) {
      final row = tester.getRect(rows.at(i));
      expect(row.left, card.left);
      expect(row.right, card.right);
      expect(tester.widget<InkWell>(rows.at(i)).borderRadius, BorderRadius.zero);
      if (i > 0) expect(row.top - tester.getRect(rows.at(i - 1)).bottom, 1);
    }
    expect(tester.getRect(rows.first).top, card.top);
    expect(tester.getRect(rows.last).bottom, card.bottom);
  });

  testWidgets('short sheet pull follows touch then returns; long pull closes on release', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showAppSelectSheet<int>(
          context: context, title: 'Subject', selected: null,
          options: List.generate(30, (i) => SelectOption(value: i, label: 'Subject $i')),
        ), child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final top = tester.getTopLeft(sheet).dy;
    final list = find.byType(ListView);
    final short = await tester.startGesture(tester.getCenter(list));
    await short.moveBy(const Offset(0, 30), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await short.moveBy(const Offset(0, 55), timeStamp: const Duration(milliseconds: 350));
    await tester.pump();
    expect(tester.getTopLeft(sheet).dy, greaterThan(top));
    await short.up(timeStamp: const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sheet).dy, closeTo(top, 1));

    final long = await tester.startGesture(tester.getCenter(list));
    await long.moveBy(const Offset(0, 40), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await long.moveBy(const Offset(0, 300), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(sheet, findsOneWidget);
    await long.up(timeStamp: const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
