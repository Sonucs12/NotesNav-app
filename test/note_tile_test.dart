import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/list_row_style.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/app_icons.dart';
import 'package:notesnav_app/ui/widgets/note_type_icon.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

void main() {
  testWidgets('download ring immediately reflects real progress after remount', (tester) async {
    addTearDown(() => OfflinePdfService.downloadProgress.value = const {});
    OfflinePdfService.downloadProgress.value = const {'a': .6};
    Widget screen() => MaterialApp(home: Scaffold(body: PdfDownloadIconButton(
      noteId: 'a', isSavedOffline: false, onPressed: () {},
    )));
    await tester.pumpWidget(screen());
    expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, .6);
    OfflinePdfService.downloadProgress.value = const {'a': .8};
    await tester.pump();
    expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, .8);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen());
    expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, .8);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('download updates skip idle note rows and include completion', () {
    var active = 0, idle = 0;
    void countActive() { active++; }
    void countIdle() { idle++; }
    OfflinePdfService.listenToDownload('a', countActive);
    OfflinePdfService.listenToDownload('b', countIdle);
    addTearDown(() {
      OfflinePdfService.stopListeningToDownload('a', countActive);
      OfflinePdfService.stopListeningToDownload('b', countIdle);
      OfflinePdfService.downloadProgress.value = const {};
    });
    OfflinePdfService.downloadProgress.value = const {'a': null};
    OfflinePdfService.downloadProgress.value = const {'a': 0.5};
    OfflinePdfService.downloadProgress.value = const {};
    expect(active, 3);
    expect(idle, 0);
  });

  testWidgets('shared live download control uses the circular icon outside PDF lists too', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PdfDownloadIconButton(
      noteId: 'standalone', isSavedOffline: false, onPressed: () {},
    ))));
    expect(find.byIcon(Icons.download_for_offline_outlined), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);
  });

  testWidgets('notes and PYQs have distinct icons without pricing labels', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NoteTile(
                note: const PdfNote(id: 'n', title: 'Unit 1'),
                isUnlocked: true,
                isSavedOffline: false,
                onTap: () {},
              ),
              NoteTile(
                note: const PdfNote(
                  id: 'p', title: '2024 PYQ', isPyq: true, isPremium: true,
                ),
                isUnlocked: false,
                isSavedOffline: false,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    for (final row in tester.widgetList<ListTile>(find.byType(ListTile))) {
      expect(row.minVerticalPadding, UiSpacing.rowInner);
    }
    expect(find.byIcon(Icons.description_outlined), findsNWidgets(2));
    final icons = tester.widgetList<NoteTypeIcon>(find.byType(NoteTypeIcon)).toList();
    expect(icons.map((icon) => icon.label), ['NOTES', 'PYQ']);
    expect(icons.first.labelColor, const Color(0xFFC62828));
    expect(icons.first.size, 38);
    expect(tester.widget<Text>(find.text('Unit 1')).style?.fontWeight, FontWeight.w400);
    expect(tester.widget<Text>(find.text('Unit 1')).style?.fontSize, 15);
    expect(tester.widget<Text>(find.text('Unit 1')).style?.color,
      Theme.of(tester.element(find.text('Unit 1'))).colorScheme.onSurface);
    expect(tester.widget<Text>(find.text('Unit 1')).style?.height, listRowTitleHeight);
    expect(icons.last.labelColor, const Color(0xFFFFD54F));
    expect(find.byIcon(AppIcons.progressDownload), findsOneWidget);
    expect(find.byIcon(AppIcons.download), findsNothing);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.lock_outline)).color, Colors.amber.shade700);
    expect(find.text('Free PDF'), findsNothing);
    expect(find.textContaining('Premium'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
