import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  testWidgets('offline library reuses the compact note row and options sheet', (tester) async {
    var opened = false;
    var removed = false;
    const items = [
      OfflineNoteMeta(id: 'note', title: 'Artificial Intelligence Unit 1',
        isPremium: false, filePath: '/test.pdf', sizeBytes: 1024,
        savedAtIso: ''),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: items,
      reload: () async => items,
      onOpenOffline: (_) async {
        opened = true;
        return items;
      },
      onRemoveOffline: (_) async {
        removed = true;
        return <OfflineNoteMeta>[];
      },
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(CompactNoteRow), findsOneWidget);
    expect(find.byType(SliverSectionRows), findsOneWidget);
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.contentPadding, const EdgeInsets.only(left: UiSpacing.rowInner));
    expect(tile.minVerticalPadding, UiSpacing.rowInner.toDouble());
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await tester.tap(find.text('Artificial Intelligence Unit 1'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    await tester.tap(find.byTooltip('File options'));
    await tester.pumpAndSettle();
    expect(find.text('Open PDF'), findsOneWidget);
    expect(find.text('Copy title'), findsOneWidget);
    expect(find.text('Delete offline file'), findsOneWidget);
    expect(removed, isFalse);
    await tester.tap(find.text('Delete offline file'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Delete offline file?'), findsOneWidget);
    expect(removed, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removed, isFalse);
    expect(find.byType(CompactNoteRow), findsOneWidget);

    await tester.tap(find.byTooltip('File options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete offline file'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(removed, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(removed, isTrue);
    expect(find.byType(CompactNoteRow), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
