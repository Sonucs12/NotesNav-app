import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/grove_screen.dart';
import 'package:notesnav_app/features/focus/grove_state.dart';

void main() {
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
