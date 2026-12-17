import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_scrollbar.dart';

void main() {
  test('shared scrollbar uses slim neutral theme colors', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness).scrollbarTheme;
      expect(theme.thickness!.resolve({}), 3);
      expect(theme.radius, const Radius.circular(3));
      expect(theme.thumbColor!.resolve({}), brightness == Brightness.dark
        ? const Color(0xFF646C69) : const Color(0xFFADB3B1));
      expect(theme.thumbColor!.resolve({WidgetState.dragged}),
        isNot(theme.thumbColor!.resolve({})));
    }
  });

  testWidgets('shared scrollbar inherits app theme and remains draggable', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark),
      home: Scaffold(body: AppScrollbar(controller: controller,
        child: ListView.builder(controller: controller, itemCount: 100,
          itemBuilder: (_, i) => Text('Row $i'))))));
    await tester.pumpAndSettle();
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thickness, isNull);
    expect(bar.interactive, isTrue);
    expect(bar.thumbVisibility, isTrue);
    expect(ScrollbarTheme.of(tester.element(find.byType(Scrollbar))).thickness!.resolve({}), 3);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
