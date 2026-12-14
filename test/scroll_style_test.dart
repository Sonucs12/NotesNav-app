import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/page_body.dart';
import 'package:notesnav_app/ui/widgets/smooth_scroll.dart';

void main() {
  testWidgets('shared short page uses elastic scrolling', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: const Scaffold(body: PageBody(
        title: 'Settings', subtitle: '', children: [],
      )),
    ));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.physics.shouldAcceptUserOffset(scroll.position), isTrue);
    expect(find.byType(SmoothScroll), findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
