import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:notesnav_app/features/library_space/library_pdf_open.dart';
import 'package:notesnav_app/ui/screens/pdf_reader_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/library_space/library_screen.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/app_breadcrumbs.dart';
import 'package:notesnav_app/ui/widgets/app_file_search_page.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('recent linked PDF opens directly, failed previews do not enter history, and preview is released', (tester) async {
    final calls = <String>[];
    const channel = MethodChannel('notesnav/studio_files');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'openLinkedPdf') return '/missing-test-preview.pdf';
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final service = OfflinePdfService();
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => openLibraryPdf(
        context: context, service: service,
        entry: const LibraryEntry(id: 'recent', parent: '', name: 'Recent.pdf', uri: 'content://example/pdf'),
        isActive: () => true, onOpened: (_) async { opened++; }, onLocate: () async {},
      ), child: const Text('Dashboard recent')),
    ))));
    await tester.tap(find.text('Dashboard recent'));
    // The linked reader checks a real file asynchronously; in a widget test
    // only drive the route transition, not the native PDF/loading animation.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PdfReaderScreen), findsOneWidget);
    expect(find.byType(LibraryScreen), findsNothing);
    expect(opened, 0);
    expect(calls, ['openLinkedPdf']);
    // Pop the actual viewer route, then advance until its overlay is disposed.
    Navigator.of(tester.element(find.byType(PdfReaderScreen))).pop();
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.pump();
    expect(find.byType(PdfReaderScreen), findsNothing);
    expect(find.text('Dashboard recent'), findsOneWidget);
    expect(calls, ['openLinkedPdf', 'releaseLinkedPdf']);
  });

  testWidgets('library header, nested breadcrumbs, Android back and search',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LibraryStore(null).save(const [
      LibraryEntry(id: 'a', parent: '', name: 'Semester 5', added: 1797465600000),
      LibraryEntry(id: 'b', parent: 'a', name: 'Computer Networks', added: 1797465600000),
      LibraryEntry(id: 'c', parent: 'b', name: 'Unit One.pdf', uri: 'content://example/one', size: 2048),
    ]);
    final service = OfflinePdfService(checkNetwork: () async => true);
    const notes = [
      OfflineNoteMeta(id: 'offline', title: 'Saved Notes', isPremium: false,
        filePath: '/notes.pdf', sizeBytes: 1024, savedAtIso: '', subjectName: 'Test'),
    ];
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: TextButton(onPressed: () => Navigator.of(ctx).push(MaterialPageRoute<void>(
        builder: (_) => LibraryScreen(service: service, offline: OfflineScreen(
          items: notes, reload: () async => notes,
          onOpenOffline: (_) async => notes, onRemoveOffline: (_) async => notes,
        )),
      )), child: const Text('Open library')),
    ))));
    await tester.tap(find.text('Open library'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Search files'), findsOneWidget);
    expect(find.byTooltip('Add to Library'), findsNothing);
    expect(find.byTooltip('Sort library'), findsNothing);

    await tester.tap(find.byTooltip('Search files'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Saved');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Saved Notes'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library Space'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to Library'), findsOneWidget);
    expect(find.byTooltip('Sort library'), findsOneWidget);
    await tester.tap(find.byTooltip('Add to Library'));
    await tester.pumpAndSettle();
    expect(find.text('New folder'), findsOneWidget);
    expect(find.text('Add files'), findsOneWidget);
    expect(find.text('Select folder from device'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(CompactNoteRow, 'Semester 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CompactNoteRow, 'Computer Networks'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Unit One.pdf'), findsOneWidget);
    expect(find.byTooltip('Parent folder'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Computer Networks'), findsOneWidget);
    expect(find.text('Open library'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(AppBreadcrumbs),
      matching: find.text('Library Space')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Semester 5'), findsOneWidget);

    await tester.tap(find.byTooltip('Search files'));
    await tester.pumpAndSettle();
    expect(find.byType(AppFileSearchPage<LibraryEntry>), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'computer');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Computer Networks'), findsOneWidget);
    await tester.tap(find.widgetWithText(CompactNoteRow, 'Computer Networks'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CompactNoteRow, 'Unit One.pdf'), findsOneWidget);

    await tester.tap(find.byTooltip('Sort library'));
    await tester.pumpAndSettle();
    expect(find.text('Size'), findsOneWidget);
    expect(find.text('Date added'), findsOneWidget);
    await tester.tap(find.text('Folders only'));
    await tester.pumpAndSettle();
    expect(find.text('No matching files'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
