import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  testWidgets('offline library reuses the compact note row and actions', (tester) async {
    var opened = false;
    var removed = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: const [
        OfflineNoteMeta(id: 'note', title: 'Artificial Intelligence Unit 1',
          isPremium: false, filePath: '/test.pdf', sizeBytes: 1024,
          savedAtIso: ''),
      ],
      onOpenOffline: (_) => opened = true,
      onRemoveOffline: (_) => removed = true,
    ))));
    expect(find.byType(CompactNoteRow), findsOneWidget);
    expect(find.byType(SectionCardRows), findsOneWidget);
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.contentPadding, const EdgeInsets.only(left: UiSpacing.rowInner));
    await tester.tap(find.text('Artificial Intelligence Unit 1'));
    expect(opened, isTrue);
    await tester.tap(find.byTooltip('Remove offline copy'));
    expect(removed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
