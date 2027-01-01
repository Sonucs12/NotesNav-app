import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/grove_screen.dart';
import 'package:notesnav_app/features/focus/grove_details.dart';
import 'package:notesnav_app/ui/screens/guide_screen.dart' show GuideStep;
import 'package:notesnav_app/features/focus/grove_scene.dart';
import 'package:notesnav_app/features/focus/focus_tree.dart';
import 'package:notesnav_app/features/focus/grove_state.dart';

void main() {
  test('identical snapshots do not trigger repaint notifications', () {
    final a = GroveState({'social': [1, 2, 3, 4], 'growthMs': 60000});
    final b = GroveState({'social': [1, 2, 3, 4], 'growthMs': 60000});
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(GroveState({'health': 50, 'social': [1, 2, 3, 4]})));
  });

  test('social use is actual minutes and duration is independent of tree count', () {
    GroveState score(int instagram, int snapchat, int facebook, int other) =>
        GroveState({'social': [instagram, snapchat, facebook, other].map((m) => m * 60000).toList()});
    expect(score(30, 15, 15, 0).socialMs, 60 * 60000);
    expect(score(60, 0, 0, 0).outlook, contains('Within'));
    expect(score(0, 60, 0, 1).outlook, contains('Above'));
    expect(score(0, 0, 120, 1).outlook, contains('Over 2 hours'));
    expect(GroveState({'trees': 7, 'greenDays': 3, 'focusCompletions': 22}).completed, 22);
    expect(GroveState(const {}).tracked, isFalse);
  });

  test('maturity, stage boundaries and projection are deterministic', () {
    final state = GroveState({'trees': 4, 'growthMs': 299 * 60000, 'health': 93});
    final before = GrovePresentation(state);
    expect(before.currentMinutes, 299);
    expect(before.stage, 'Growing tree');
    final after = GrovePresentation(state, projectedMs: 300 * 60000);
    expect(after.trees, 5);
    expect(after.currentMinutes, 0);
    expect(after.stage, 'Small tree');
    expect(after.state.health, 93);
    expect(state.trees, 4);
    expect(state.growthMs, 299 * 60000);
    expect(GrovePresentation(GroveState({'growthMs': 30 * 60000})).stage, 'Young tree');
    expect(GrovePresentation(GroveState({'growthMs': 120 * 60000})).stage, 'Growing tree');
  });

  testWidgets('grove art spans the viewport and shows actual social minutes, not points', (tester) async {
    final state = ValueNotifier(GroveState({
      'trees': 2, 'greenDays': 1, 'growthMs': 85 * 60000,
      'social': [600000, 0, 0, 0],
    }));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    expect(find.byType(Card), findsNothing);
    expect(tester.getSize(find.byType(PageView)).width, tester.getSize(find.byType(Scaffold)).width);
    expect(find.text('85 / 300 min'), findsOneWidget);
    expect(find.text('10 min'), findsWidgets);
    expect(find.textContaining('points'), findsNothing);
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('pull down details, pan one plot, then swipe up to restore', (tester) async {
    final state = ValueNotifier(GroveState({'trees': 1}));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    final view = find.byType(PageView);
    final original = tester.getSize(view);
    final header = tester.getBottomLeft(find.byType(AppBar)).dy;
    expect(tester.getTopLeft(view).dy, 0);
    final sceneSize = tester.getSize(find.byType(GroveScene));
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
    expect(tester.getSize(find.byType(GroveScene)), sceneSize);
    expect(tester.getSize(view).height, greaterThan(original.height));
    final transform = tester.widget<InteractiveViewer>(wide).transformationController!;
    final before = -transform.value.getTranslation().x;
    await tester.drag(wide, const Offset(-110, 0));
    await tester.pumpAndSettle();
    expect(-transform.value.getTranslation().x, greaterThan(before));
    final after = -transform.value.getTranslation().x;
    await tester.drag(wide, const Offset(90, 0));
    await tester.pumpAndSettle();
    expect(-transform.value.getTranslation().x, lessThan(after));
    await tester.fling(wide, const Offset(0, -125), 600);
    await tester.pumpAndSettle();
    expect(wide, findsNothing);
    expect(tester.getSize(view).height, closeTo(original.height, 1));
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  test('lighting uses local time and social usage without making night into day', () {
    final healthy = GroveState({'social': [600000, 0, 0, 0]});
    final hot = GroveState({'social': [181 * 60000, 0, 0, 0]});
    final warm = GroveState({'social': [121 * 60000, 0, 0, 0]});
    GroveLighting light(int hour, GroveState state) => GroveLighting.from(DateTime(2027, 1, 1, hour), state);
    expect(light(6, healthy).phase, GroveDayPhase.dawn);
    expect(light(12, healthy).phase, GroveDayPhase.day);
    expect(light(18, healthy).phase, GroveDayPhase.dusk);
    expect(light(21, hot).isNight, isTrue);
    expect(light(12, healthy).heat, 0);
    expect(light(12, warm).heat, .55);
    expect(light(12, hot).heat, 1);
    expect(light(12, GroveState(const {})).heat, 0);
  });

  testWidgets('full grove supports two-finger zoom and the details handle remains available', (tester) async {
    final state = ValueNotifier(GroveState({'growthMs': 80 * 60000}));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    final handle = find.byKey(const ValueKey('grove-handle'));
    await tester.drag(handle, const Offset(0, 410));
    await tester.pumpAndSettle();
    final wide = find.byKey(const ValueKey('grove-panorama'));
    final controller = tester.widget<InteractiveViewer>(wide).transformationController!;
    final center = tester.getCenter(wide);
    final left = await tester.startGesture(center - const Offset(45, 0), pointer: 1);
    final right = await tester.startGesture(center + const Offset(45, 0), pointer: 2);
    await left.moveBy(const Offset(-70, 0));
    await right.moveBy(const Offset(70, 0));
    await tester.pump();
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1));
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(wide, findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  test('every earned tree stays accessible, with room for the next seedling', () {
    for (final count in [0, 1, 2, 3, 8, 9, 10, 18, 19, 10000]) {
      final view = GrovePresentation(GroveState({'trees': count}));
      var shown = 0;
      for (var plot = 0; plot < view.plots; plot++) {
        expect(view.inPlot(plot), inInclusiveRange(0, 3));
        shown += view.inPlot(plot);
      }
      expect(shown, count);
      expect(view.growingInPlot(view.plots - 1), isTrue);
      expect(view.inPlot(view.plots - 1), lessThan(3));
    }
  });

  testWidgets('health changes animate the same procedural tree and never load images', (tester) async {
    final state = ValueNotifier(GroveState({'growthMs': 180 * 60000}));
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    final old = tester.state(find.byType(FocusTree));
    state.value = GroveState({'growthMs': 180 * 60000, 'health': 95});
    await tester.pump();
    expect(tester.state(find.byType(FocusTree)), same(old));
    expect(tester.widget<FocusTree>(find.byType(FocusTree)).health, 95);
    expect(tester.widget<FocusTree>(find.byType(FocusTree)).showGround, isFalse);
    await tester.pumpAndSettle();
    expect(find.textContaining('Slightly dry'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  test('health and supply limits are independent of mature tree count', () {
    expect(GroveState(const {}).status, 'Healthy');
    expect(GroveState({'health': 30}).status, 'Dry');
    expect(GroveState({'health': 50}).status, 'Very dry');
    expect(GroveState({'health': 70}).status, 'Needs water');
    expect(GroveState({'health': 98, 'drops': 2}).canWater, isTrue);
    expect(GroveState({'health': 100, 'drops': 2}).canWater, isFalse);
    expect(GroveState({'health': 70, 'feed': 0}).canFeed, isFalse);
  });

  testWidgets('latest plot opens first and watering updates health without changing plot', (tester) async {
    final state = ValueNotifier(GroveState({
      'trees': 4, 'drops': 1, 'health': 70,
    }));
    final actions = <String>[];
    await tester.pumpWidget(MaterialApp(home: GroveScreen(state: state, onCare: (action) async {
      actions.add(action);
      state.value = GroveState({'trees': 4, 'drops': 0, 'health': 76});
    })));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plot '), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(650, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plot '), findsNothing);
    await tester.ensureVisible(find.text('Water · 1 left'));
    await tester.tap(find.text('Water · 1 left'));
    await tester.pumpAndSettle();
    expect(find.textContaining('76% health'), findsOneWidget);
    expect(find.text('Water · 0 left'), findsOneWidget);
    expect(actions, ['water']);
    expect(find.textContaining('Plot '), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
  testWidgets('grove instructions reuse the original numbered always-visible guide', (tester) async {
    final caring = ValueNotifier(false);
    final state = GroveState({'trees': 2, 'legacyTrees': 2, 'growthMs': 85 * 60000});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: GroveDetails(presentation: GrovePresentation(state), caring: caring, onCare: (_) {}),
    ))));
    await tester.pumpAndSettle();
    final guide = find.byKey(const ValueKey('grove-how-it-works'));
    expect(guide, findsOneWidget);
    expect(find.text('How your grove grows'), findsOneWidget);
    expect(find.descendant(of: guide, matching: find.byType(ExpansionTile)), findsNothing);
    expect(find.descendant(of: guide, matching: find.byType(Divider)), findsNothing);
    final steps = tester.widgetList<GuideStep>(
      find.descendant(of: guide, matching: find.byType(GuideStep))).toList();
    expect(steps.map((step) => step.number), [1, 2, 3, 4, 5]);
    expect(steps[0].description, contains('300 minutes'));
    expect(steps[1].description, contains('1 health'));
    expect(steps[2].description, contains('30 minutes of focus'));
    expect(steps[3].description, contains('1 hour'));
    await tester.ensureVisible(find.text('Your earlier trees'));
    await tester.pumpAndSettle();
    expect(find.text('Your earlier trees'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    caring.dispose();
  });

  testWidgets('grove fits a narrow phone and retains readable health at large text size', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = ValueNotifier(GroveState({
      'growthMs': 150 * 60000, 'health': 91, 'drops': 2, 'feed': 3,
    }));
    await tester.pumpWidget(MaterialApp(builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.25)),
      child: child!), home: GroveScreen(state: state, onCare: (_) async {})));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('150 / 300 min'), findsOneWidget);
    expect(find.textContaining('91% health'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

}
