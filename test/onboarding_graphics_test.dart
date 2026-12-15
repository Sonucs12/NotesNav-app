import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_graphics.dart';

const features = [
  TourFeature(Icons.book, 'Notes', Colors.blue),
  TourFeature(Icons.picture_as_pdf, 'PYQs', Colors.red),
  TourFeature(Icons.quiz, 'Quiz', Colors.purple),
  TourFeature(Icons.download, 'Offline', Colors.teal),
  TourFeature(Icons.school, 'Semester', Colors.amber),
];

Widget demo({bool reduced = false, bool compact = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: child!,
  ),
  home: Scaffold(body: Center(child: SizedBox(
    width: 320,
    child: OnboardingGraphics(features: features, compact: compact),
  ))),
);

void main() {
  final orbit = find.byKey(const ValueKey('onboarding-orbit'));
  final first = find.byKey(const ValueKey('onboarding-feature-0'));

  testWidgets('cards enter from different directions and then stay still', (tester) async {
    await tester.pumpWidget(demo());
    final initial = tester.getCenter(first);
    final second = find.byKey(const ValueKey('onboarding-feature-1'));
    final secondInitial = tester.getCenter(second);
    await tester.pumpAndSettle();
    final settled = tester.getCenter(first);
    final secondSettled = tester.getCenter(second);
    expect(settled.dx, greaterThan(initial.dx + 20));
    expect(secondSettled.dy, greaterThan(secondInitial.dy + 20));
    expect(tester.getRect(orbit).contains(settled), isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getCenter(first), settled);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rear tiles are subtly smaller than near tiles', (tester) async {
    await tester.pumpWidget(demo(reduced: true));
    await tester.pumpAndSettle();
    final rear = tester.getRect(find.byKey(const ValueKey('onboarding-feature-0')));
    final near = tester.getRect(find.byKey(const ValueKey('onboarding-feature-3')));
    expect(near.width, greaterThan(rear.width));
    expect(rear.width / near.width, inInclusiveRange(.70, .89));
    final label = tester.widget<Text>(find.text('Semester'));
    expect(label.maxLines, 1);
    expect(label.softWrap, false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fling rotates cards with momentum, then stops', (tester) async {
    await tester.pumpWidget(demo());
    await tester.pumpAndSettle();
    final center = tester.getCenter(orbit);
    final start = tester.getCenter(first);
    await tester.flingFrom(center + const Offset(0, -95),
      const Offset(85, 0), 950);
    await tester.pump();
    final released = tester.getCenter(first);
    expect((released - start).distance, greaterThan(5));
    await tester.pump(const Duration(milliseconds: 100));
    expect((tester.getCenter(first) - released).distance, greaterThan(1));
    await tester.pumpAndSettle();
    final settled = tester.getCenter(first);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getCenter(first), settled);
    expect(tester.takeException(), isNull);
  });

  testWidgets('touch interrupts inertia and reduced motion skips gliding', (tester) async {
    await tester.pumpWidget(demo());
    await tester.pumpAndSettle();
    final center = tester.getCenter(orbit);
    await tester.flingFrom(center + const Offset(0, -95),
      const Offset(85, 0), 950);
    await tester.pump(const Duration(milliseconds: 80));
    final touch = await tester.startGesture(center + const Offset(0, -95));
    await tester.pump();
    final stopped = tester.getCenter(first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getCenter(first), stopped);
    await touch.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(demo(reduced: true, compact: true));
    await tester.pumpAndSettle();
    final compactCenter = tester.getCenter(orbit);
    final before = tester.getCenter(first);
    await tester.flingFrom(compactCenter + const Offset(0, -65),
      const Offset(-60, 0), 800);
    await tester.pump();
    final after = tester.getCenter(first);
    expect((after - before).distance, greaterThan(5));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getCenter(first), after);
    expect(tester.takeException(), isNull);
  });
}
