import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/grove_screen.dart';
import 'package:notesnav_app/features/focus/focus_tree.dart';
import 'package:notesnav_app/features/focus/grove_state.dart';

void main() {
  test('identical grove snapshots do not trigger repaint notifications', () {
    final a = GroveState({'social': [1, 2, 3, 4]});
    final b = GroveState({'social': [1, 2, 3, 4]});
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(GroveState({'health': 50, 'social': [1, 2, 3, 4]})));
  });

  test('social use is weighted by app and daily rewards do not inflate focus totals', () {
    GroveState score(int instagram, int snapchat, int facebook, int other) =>
        GroveState({'social': [instagram, snapchat, facebook, other].map((m) => m * 60000).toList()});
    expect(score(10, 10, 10, 0).points, 60);
    expect(score(30, 0, 0, 0).outlook, contains('new tree'));
    expect(score(0, 30, 0, 1).outlook, contains('No bonus'));
    expect(score(0, 0, 60, 0).points, 120);
    expect(score(0, 0, 60, 1).outlook, contains('High use'));
    expect(GroveState({'trees': 7, 'greenDays': 3}).completed, 4);
    expect(GroveState(const {}).tracked, isFalse);
  });

  testWidgets('grove art spans the viewport and reports actual social minutes', (tester) async {
    final state = ValueNotifier(GroveState({
      'trees': 2, 'greenDays': 1, 'social': [600000, 0, 0, 0],
    }));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    expect(find.byType(Card), findsNothing);
    expect(tester.getSize(find.byType(PageView)).width, tester.getSize(find.byType(Scaffold)).width);
    expect(find.text('10 min'), findsOneWidget);
    expect(find.text('20 points'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('pull down the details, pan one plot, then swipe up to restore', (tester) async {
    final state = ValueNotifier(GroveState({'trees': 3}));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    final view = find.byType(PageView);
    final original = tester.getSize(view);
    final header = tester.getBottomLeft(find.byType(AppBar)).dy;
    expect(tester.getTopLeft(view).dy, 0);
    final treeSize = tester.getSize(find.byType(FocusTree));
    final sheet = tester.widget<DraggableScrollableSheet>(find.byType(DraggableScrollableSheet));
    expect(sheet.initialChildSize, .5);
    expect(sheet.maxChildSize, greaterThan(.5));
    final handle = find.byKey(const ValueKey('grove-handle'));
    await tester.drag(handle, const Offset(0, -220));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(view).dy, 0);
    expect(tester.getSize(view).height - header, closeTo((original.height - header) / 2, 1));
    await tester.drag(handle, const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(tester.getSize(view).height, closeTo(original.height, 1));
    await tester.drag(handle, const Offset(0, 410));
    await tester.pumpAndSettle();
    final wide = find.byKey(const ValueKey('grove-panorama'));
    expect(wide, findsOneWidget);
    expect(tester.getSize(find.byType(FocusTree)), treeSize);
    expect(tester.getSize(view).height, greaterThan(original.height));
    expect(tester.getTopLeft(view).dy, 0);
    final horizontal = tester.widget<SingleChildScrollView>(wide).controller!;
    final before = horizontal.offset;
    await tester.drag(wide, const Offset(-110, 0));
    await tester.pumpAndSettle();
    expect(wide, findsOneWidget);
    expect(horizontal.hasClients, isTrue);
    expect(tester.widget<SingleChildScrollView>(wide).controller, same(horizontal));
    expect(horizontal.offset, greaterThan(before));
    final after = horizontal.offset;
    await tester.drag(wide, const Offset(90, 0));
    await tester.pumpAndSettle();
    expect(wide, findsOneWidget);
    expect(horizontal.offset, lessThan(after));
    await tester.fling(wide, const Offset(0, -125), 600);
    await tester.pumpAndSettle();
    expect(wide, findsNothing);
    expect(tester.getSize(view).height, closeTo(original.height, 1));
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  test('all earned trees are accessible across plots', () {
    for (final count in [0, 1, 8, 9, 10, 18, 19, 10000]) {
      final state = GroveState({'trees': count});
      var shown = 0;
      for (var plot = 0; plot < state.plots; plot++) {
        expect(state.inPlot(plot), inInclusiveRange(0, 9));
        shown += state.inPlot(plot);
      }
      expect(shown, count);
    }
  });

  test('health and supply limits apply independently', () {
    expect(GroveState(const {}).status, 'Ready to plant');
    expect(GroveState({'trees': 2, 'health': 30}).status, 'Dry');
    expect(GroveState({'trees': 2, 'health': 50}).status, 'Wilting');
    expect(GroveState({'trees': 2, 'health': 70}).status, 'Healthy');
    final state = GroveState({'trees': 2, 'water': 100, 'drops': 2, 'feed': 0});
    expect(state.canWater, isFalse);
    expect(state.canFeed, isFalse);
  });

  testWidgets('latest plot opens first and watering updates the local report', (tester) async {
    final state = ValueNotifier(GroveState({
      'trees': 10, 'drops': 1, 'water': 60, 'health': 70,
    }));
    final actions = <String>[];
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (action) async {
      actions.add(action);
      state.value = GroveState({'trees': 10, 'water': 85, 'drops': 0, 'health': 80});
    })));
    await tester.pumpAndSettle();
    expect(find.text('Plot 2 of 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous plot'));
    await tester.pumpAndSettle();
    expect(find.text('Plot 1 of 2'), findsOneWidget);
    await tester.ensureVisible(find.text('Water · 1 left'));
    await tester.tap(find.text('Water · 1 left'));
    await tester.pumpAndSettle();
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('Water · 0 left'), findsOneWidget);
    expect(actions, ['water']);
    expect(find.text('Plot 1 of 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
}
