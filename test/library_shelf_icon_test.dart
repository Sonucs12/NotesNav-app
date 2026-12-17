import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/library_shelf_icon.dart';

void main() {
  testWidgets('library shelf fits the toolbar and adapts to both themes', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(appBar: AppBar(actions: [
          IconButton(tooltip: 'Offline Library', onPressed: () {},
            icon: const LibraryShelfIcon()),
        ])),
      ));
      expect(tester.getSize(find.byType(LibraryShelfIcon)), const Size(28, 28));
      expect(find.byTooltip('Offline Library'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
