import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/controllers/settings_controller.dart';
import 'package:notesnav_app/features/library_space/library_recent_files_card.dart';
import 'package:notesnav_app/features/library_space/library_screen.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('last home tab survives controller recreation', () async {
    SharedPreferences.setMockInitialValues({});
    final first = SettingsController();
    await first.load();
    expect(first.lastHomeTab, 0);
    await first.setLastHomeTab(3);
    final second = SettingsController();
    await second.load();
    expect(second.lastHomeTab, 3);
    first.dispose();
    second.dispose();
  });

  testWidgets('recent card toggles only from its arrow and never enables selection', (tester) async {
    const entries = [LibraryEntry(id: 'p', parent: '', name: 'Recent.pdf',
      uri: 'content://test/pdf', size: 2048, opened: 1)];
    Widget view(bool expanded) => MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: LibraryRecentFilesCard(key: ValueKey(expanded), entries: entries,
        initiallyExpanded: expanded, onOpen: (_) {}, onOptions: (_) {}),
    )));
    await tester.pumpWidget(view(false));
    expect(find.text('Recent.pdf'), findsNothing);
    await tester.tap(find.text('Recent files'));
    await tester.pumpAndSettle();
    expect(find.text('Recent.pdf'), findsNothing);
    await tester.tap(find.byTooltip('Expand recent files'));
    await tester.pumpAndSettle();
    final row = find.widgetWithText(CompactNoteRow, 'Recent.pdf');
    expect(tester.widget<CompactNoteRow>(row).onLongPress, isNull);
    await tester.tap(find.byTooltip('Collapse recent files'));
    await tester.pumpAndSettle();
    expect(find.text('Recent.pdf'), findsNothing);
    await tester.pumpWidget(view(true));
    expect(find.text('Recent.pdf'), findsOneWidget);
  });

  testWidgets('selection keeps leading icon and text fixed, with trailing checkboxes and bottom actions', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LibraryStore(null).save(const [
      LibraryEntry(id:'f', parent:'', name:'Folder'),
      LibraryEntry(id:'p', parent:'', name:'Notes.pdf', uri:'content://test/pdf', size:1024, opened:1),
    ]);
    final service = OfflinePdfService(checkNetwork: () async => true);
    await tester.pumpWidget(MaterialApp(home: LibraryScreen(service: service, offline: OfflineScreen(
      items: const <OfflineNoteMeta>[], reload: () async => [], onOpenOffline: (_) async => [],
      onRemoveOffline: (_) async => [],
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library Space'));
    await tester.pumpAndSettle();
    final folder = find.widgetWithText(CompactNoteRow,'Folder');
    final title = find.descendant(of: folder, matching: find.text('Folder'));
    final before = tester.getTopLeft(title);
    await tester.longPress(folder);
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.descendant(of:folder, matching:find.byIcon(Icons.folder_rounded)), findsOneWidget);
    expect(find.descendant(of:folder, matching:find.byType(Checkbox)), findsOneWidget);
    expect(tester.getTopLeft(title), before);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Move'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    final bar = find.byType(AppBar);
    await tester.tap(find.descendant(of:bar, matching:find.byType(Checkbox)));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsNothing);
    expect(find.byTooltip('Add to Library'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
