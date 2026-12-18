import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/skeleton.dart';

void main() {
  testWidgets('list placeholders share one pulse and reduced motion stops animation', (tester) async {
    Widget view(bool reduced) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced), child: child!),
      home: const Scaffold(body: SkeletonSectionList(count: 4)),
    );
    await tester.pumpWidget(view(false));
    await tester.pump(const Duration(milliseconds: 200));
    final group = find.byType(SkeletonSectionList);
    expect(find.descendant(of: group, matching: find.byType(SkeletonBox)), findsNWidgets(16));
    expect(find.descendant(of: group, matching: find.byType(FadeTransition)), findsOneWidget);
    await tester.pumpWidget(view(true));
    await tester.pumpAndSettle();
    final fade = tester.widget<FadeTransition>(find.descendant(of: group, matching: find.byType(FadeTransition)));
    final opacity = fade.opacity.value;
    await tester.pump(const Duration(seconds: 2));
    expect(fade.opacity.value, opacity);
    expect(tester.takeException(), isNull);
  });
}
