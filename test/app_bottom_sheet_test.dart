import 'package:notesnav_app/ui/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('custom viewer at top hands downward pull to shared sheet', (tester) async {
    var atTop = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context, builder: (_) => SheetEdgeDragRegion(
          atTop: () => atTop,
          child: GestureDetector(onScaleUpdate: (_) {}, child: const SizedBox(
            height: 420, width: 380, child: Center(child: Text('Custom PDF viewer')))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet), region = find.byType(SheetEdgeDragRegion);
    final top = tester.getTopLeft(sheet).dy;
    await tester.drag(region, const Offset(0, 160));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sheet).dy, closeTo(top, 1));
    atTop = true;
    final gesture = await tester.startGesture(tester.getCenter(region));
    await gesture.moveBy(const Offset(0, 35), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 255), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(tester.getTopLeft(sheet).dy, greaterThan(top + 200));
    await gesture.up(timeStamp: const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu and information sheets share identical title spacing and action typography', (tester) async {
    Future<void> open(bool info) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
          context: context, builder: (_) => AppSheetMenu(
            title: 'PDF file', icon: Icons.picture_as_pdf_outlined, children: [
              if (info) const AppSheetDetailRow(label: 'Size', value: '100 KB')
              else ...[
                AppSheetActionRow(icon: Icons.open_in_new, title: 'Open PDF', onTap: () {}),
                AppSheetActionRow(icon: Icons.copy_outlined, title: 'Copy title', onTap: () {}),
              ],
            ]),
        ), child: const Text('Open')),
      ))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }
    await open(false);
    final heading = tester.getRect(find.byType(SheetHeading));
    final rows = find.byType(AppSheetActionRow);
    final first = tester.getRect(rows.first);
    final second = tester.getRect(rows.last);
    expect(first.top - heading.bottom, 10);
    expect(first.height, second.height);
    expect(second.top, first.bottom);
    expect(tester.widget<Text>(find.text('Open PDF')).style,
      tester.widget<Text>(find.text('Copy title')).style);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await open(true);
    expect(tester.getTopLeft(find.byType(AppSheetDetailRow)).dy -
      tester.getBottomLeft(find.byType(SheetHeading)).dy, 10);
    expect(tester.takeException(), isNull);
  });


  testWidgets('mandatory sheet preserves normal header inset without enabling dismissal', (tester) async {
    Future<double> open(bool dismissible) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
          context: context, dismissible: dismissible,
          builder: (_) => const Column(mainAxisSize: MainAxisSize.min, children: [
            SheetHeading(title: 'Personalize Course'),
            SizedBox(height: 100),
          ]),
        ), child: const Text('Open')),
      ))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      return tester.getTopLeft(find.byType(SheetHeading)).dy -
          tester.getTopLeft(find.byType(BottomSheet)).dy;
    }

    final normalInset = await open(true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final requiredInset = await open(false);
    expect(requiredInset, closeTo(normalInset, 1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Personalize Course'), findsOneWidget);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag, isFalse);
    Navigator.of(tester.element(find.byType(SheetHeading))).pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet fits short content and does not expand on an upward pull', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context,
        builder: (_) => const SingleChildScrollView(
          child: SizedBox(height: 100, child: Center(child: Text('Short content'))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final height = tester.getSize(sheet).height;
    expect(height, greaterThanOrEqualTo(100));
    expect(height, lessThan(200));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(height, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long content opens capped, scrolls, then dismisses in one pull', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context,
        builder: (_) => ListView(
          shrinkWrap: true,
          children: List.generate(30, (i) => ListTile(title: Text('Item $i'))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final list = find.byType(ListView);
    final height = tester.getSize(sheet).height;
    expect(height, greaterThan(450));
    expect(height, lessThanOrEqualTo(540.1));
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(find.descendant(
      of: list, matching: find.byType(Scrollable)).first).position;
    expect(position.pixels, greaterThan(0));
    expect(tester.getSize(sheet).height, closeTo(height, 1));
    position.jumpTo(0);
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(sheet).dy;
    final short = await tester.startGesture(tester.getCenter(list));
    // The first move crosses Flutter's touch slop and wins the gesture
    // arena. A subsequent move delivers the actual scroll overshoot.
    await short.moveBy(const Offset(0, 30), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await short.moveBy(const Offset(0, 55), timeStamp: const Duration(milliseconds: 350));
    await tester.pump();
    // Once the gesture is recognized, the sheet travels the same distance
    // as the finger, not the eased fraction of its opening animation.
    expect(tester.getTopLeft(sheet).dy - top, closeTo(55, 2));
    await short.moveBy(const Offset(0, 35), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(tester.getTopLeft(sheet).dy - top, closeTo(90, 2));
    await short.up(timeStamp: const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sheet).dy, closeTo(top, 1));
    final long = await tester.startGesture(tester.getCenter(list));
    await long.moveBy(const Offset(0, 40), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    await long.moveBy(const Offset(0, 300), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(sheet, findsOneWidget);
    expect(tester.getTopLeft(sheet).dy, greaterThan(top));
    await long.up(timeStamp: const Duration(milliseconds: 900));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // The exit continues smoothly rather than jumping out immediately.
    expect(sheet, findsOneWidget);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
