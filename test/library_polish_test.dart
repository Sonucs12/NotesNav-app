import 'dart:async';
import 'dart:convert';
import 'package:notesnav_app/ui/screens/course_notes_screen.dart';
import 'package:notesnav_app/services/notes_repository.dart';
import 'package:notesnav_app/ui/widgets/notes_pyq_tabs.dart';
import 'package:notesnav_app/ui/widgets/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/library_space/library_recent_files_card.dart';
import 'package:notesnav_app/features/library_space/library_screen.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:notesnav_app/features/library_space/space_file_options.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CourseRepo implements NotesRepository {
  Future<List<HierarchyItem>> _items(String name) async => [HierarchyItem(id: name, name: name)];
  @override
  Future<List<HierarchyItem>> getUniversities({bool refresh = false}) => _items('BEU');
  @override
  Future<List<HierarchyItem>> getBranches(String id, {bool refresh = false}) => _items('CSE');
  @override
  Future<List<HierarchyItem>> getSemesters(String id, {bool refresh = false}) => _items('5');
  @override
  Future<List<HierarchyItem>> getSubjects(String id, {bool refresh = false}) => _items('AI');
  @override
  Stream<List<PdfNote>> watchCourseNotesAndPyqs(String semId, List<String> subjectIds,
      {bool Function()? isActive}) => Stream.value(const [
    PdfNote(id: 'a', title: 'Unit 1', subjectId: 'AI'),
    PdfNote(id: 'b', title: 'Exam 2025', subjectId: 'AI', isPyq: true),
  ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LargeCourse extends _CourseRepo {
  @override
  Stream<List<PdfNote>> watchCourseNotesAndPyqs(String semId, List<String> subjectIds,
      {bool Function()? isActive}) => Stream.value(List.generate(500, (i) =>
        PdfNote(id: 'n$i', title: 'Lecture $i', subjectId: 'AI')));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('large courses build visible rows and filter the entire list', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CourseNotesScreen(
      userEmail: 'test@example.org', repo: _LargeCourse(),
      profile: const UserProfileData(university: 'BEU', branch: 'CSE', semester: '5'),
      purchasedIds: const {}, offlineIds: const {}, onSaveProfile: (_) async {},
      onOpenLogin: () {}, onOpenNote: (_) {}, onToggleOffline: (_) {},
    ))));
    await tester.pumpAndSettle();
    NotesPyqTabs tabs() => tester.widget<NotesPyqTabs>(find.byType(NotesPyqTabs));
    expect(tabs().notesCount, 500);
    final rendered = find.byType(NoteTile, skipOffstage: false).evaluate().length;
    expect(rendered, inInclusiveRange(1, 49));
    await tester.enterText(find.byType(TextField).first, 'Lecture 499');
    await tester.pump(const Duration(milliseconds: 180));
    expect(tabs().notesCount, 1);
    expect(tester.widget<NoteTile>(find.byType(NoteTile)).note.id, 'n499');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('course filters switch to matching results and restore the chosen tab', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CourseNotesScreen(
      userEmail: 'test@example.org', repo: _CourseRepo(),
      profile: const UserProfileData(university: 'BEU', branch: 'CSE', semester: '5'),
      purchasedIds: const {}, offlineIds: const {}, onSaveProfile: (_) async {},
      onOpenLogin: () {}, onOpenNote: (_) {}, onToggleOffline: (_) {},
    ))));
    await tester.pumpAndSettle();
    NotesPyqTabs tabs() => tester.widget<NotesPyqTabs>(find.byType(NotesPyqTabs));
    expect(tabs().selected, 'notes');
    await tester.enterText(find.byType(TextField).first, '2025');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(tabs().selected, 'pyq');
    expect(tabs().notesCount, 0);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(tabs().selected, 'notes');
    tabs().onChanged('pyq');
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Unit');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(tabs().selected, 'notes');
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(tabs().selected, 'pyq');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline recovery shows skeleton before reporting empty', (tester) async {
    final pending = Completer<List<OfflineNoteMeta>>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: const [], reload: () => pending.future, onOpenOffline: (_) async => [],
      onRemoveOffline: (_) async => [],
    ))));
    expect(find.byType(SkeletonOfflineLibrary), findsOneWidget);
    expect(find.textContaining('No offline notes yet'), findsNothing);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.byType(SkeletonOfflineLibrary), findsNothing);
    expect(find.textContaining('No offline notes yet'), findsOneWidget);
  });

  testWidgets('compact loading layouts and Space actions respect text scaling', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [320.0, 360.0, 412.0]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      for (final scale in [1.0, 1.5, 2.0]) {
        Widget view(Widget child) => MaterialApp(home: Builder(builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: child))));
        await tester.pumpWidget(view(const SkeletonPdfStudio()));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(view(const SkeletonOfflineLibrary()));
        expect(tester.takeException(), isNull);
        SharedPreferences.setMockInitialValues({
          LibraryStore(null).key: jsonEncode([const LibraryEntry(id: 'f', parent: '', name: 'Folder').toJson()]),
        });
        await tester.pumpWidget(view(LibrarySpace(service: OfflinePdfService(checkNetwork: () async => true))));
        await tester.pumpAndSettle();
        await tester.longPress(find.text('Folder'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Delete'), findsOneWidget);
        expect(find.byTooltip('Copy'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  test('pinned recent PDFs survive storage and newer opens without affecting folder pinning', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LibraryStore(null);
    final entries = [
      const LibraryEntry(id: 'old', parent: '', name: 'Old.pdf', uri: 'content://test/old',
        opened: 1, recentPinnedAt: 10),
      const LibraryEntry(id: 'second', parent: '', name: 'Second.pdf', uri: 'content://test/second',
        opened: 2, recentPinnedAt: 11),
      for (var i = 0; i < 12; i++) LibraryEntry(id: 'new$i', parent: '', name: 'New$i.pdf',
        uri: 'content://test/new$i', opened: 100 + i),
    ];
    await store.save(entries);
    final restored = await store.load();
    expect(libraryRecentFiles(restored).map((e) => e.id), ['second', 'old', 'new11', 'new10', 'new9', 'new8', 'new7', 'new6', 'new5', 'new4']);
    expect(restored.first.pinned, isFalse);
    expect(libraryRecentFiles([restored.first.copy(recentPinnedAt: 0), ...restored.skip(1)])
      .map((e) => e.id), isNot(contains('old')));
    expect(await LibraryStore('other').load(), isEmpty);
  });

  testWidgets('recent options pin and unpin without adding a pin icon to the row', (tester) async {
    // Seed the mock store directly; no real asynchronous I/O before pumping.
    SharedPreferences.setMockInitialValues({
      LibraryStore(null).key: jsonEncode(const [
        LibraryEntry(id: 'a', parent: '', name: 'A.pdf', uri: 'content://test/a', opened: 1),
        LibraryEntry(id: 'b', parent: '', name: 'B.pdf', uri: 'content://test/b', opened: 2),
      ].map((e) => e.toJson()).toList()),
    });
    final service = OfflinePdfService(checkNetwork: () async => true);
    await tester.pumpWidget(MaterialApp(home: LibraryScreen(service: service, offline: OfflineScreen(
      items: const <OfflineNoteMeta>[], reload: () async => [], onOpenOffline: (_) async => [],
      onRemoveOffline: (_) async => [],
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library Space'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Expand recent files'));
    await tester.pumpAndSettle();
    final card = find.byType(LibraryRecentFilesCard);
    Finder row(String name) => find.descendant(of: card, matching: find.widgetWithText(CompactNoteRow, name));
    Finder menu(String name) => find.descendant(of: row(name), matching: find.byTooltip('File options'));
    await tester.ensureVisible(menu('A.pdf'));
    await tester.tap(menu('A.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row('A.pdf')).dy, lessThan(tester.getTopLeft(row('B.pdf')).dy));
    expect(find.descendant(of: row('A.pdf'), matching: find.byIcon(Icons.more_vert)), findsOneWidget);
    expect(find.descendant(of: row('A.pdf'), matching: find.byIcon(Icons.push_pin_outlined)), findsNothing);
    await tester.tap(menu('A.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unpin'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row('B.pdf')).dy, lessThan(tester.getTopLeft(row('A.pdf')).dy));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Space recent menu stays on the dashboard and unpins directly', (tester) async {
    final store = LibraryStore('dashboard-menu-test');
    const entry = LibraryEntry(id: 'p', parent: 'f', name: 'Pinned.pdf',
      uri: 'content://example/p', recentPinnedAt: 20, opened: 1);
    SharedPreferences.setMockInitialValues({
      store.key: jsonEncode(const [
        LibraryEntry(id: 'f', parent: '', name: 'College'), entry,
      ].map((e) => e.toJson()).toList()),
    });
    final service = OfflinePdfService(userId: 'dashboard-menu-test');
    var changes = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      LibraryRecentFilesCard(entries: const [entry], initiallyExpanded: true,
        onOpen: (_) {}, onOptions: (item) => showSpaceFileOptions(
          context: context, service: service, entry: item, recent: true,
          isActive: () => true, onOpen: (_) async {},
          onChanged: () async { changes++; }),
      ),
    ))));
    await tester.tap(find.byTooltip('File options'));
    await tester.pumpAndSettle();
    expect(find.text('Unpin'), findsOneWidget);
    expect(find.byType(LibraryScreen), findsNothing);
    expect(find.text('Rename'), findsOneWidget);
    await tester.tap(find.text('Unpin'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsNothing);
    expect(find.byType(LibraryRecentFilesCard), findsOneWidget);
    expect((await store.load()).where((e) => e.id == 'p').single.recentPinnedAt, 0);
    expect(changes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recent card animates its height in both directions without leaving a gap', (tester) async {
    const entries = [LibraryEntry(id: 'p', parent: '', name: 'Recent.pdf',
      uri: 'content://test/pdf', size: 2048, opened: 1)];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: LibraryRecentFilesCard(entries: entries, initiallyExpanded: false,
        onOpen: (_) {}, onOptions: (_) {}),
    ))));
    final card = find.byType(LibraryRecentFilesCard);
    double height() => tester.getSize(card).height;
    final closed = height();
    await tester.tap(find.byTooltip('Expand recent files'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    final opening = height();
    await tester.pumpAndSettle();
    final open = height();
    expect(opening, greaterThan(closed));
    expect(opening, lessThan(open));
    await tester.tap(find.byTooltip('Collapse recent files'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    expect(height(), greaterThan(closed));
    expect(height(), lessThan(open));
    await tester.pumpAndSettle();
    expect(height(), closeTo(closed, .01));
    expect(find.text('Recent.pdf'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recent card toggles from the full header or arrow and never enables selection', (tester) async {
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
    expect(find.text('Recent.pdf'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();
    expect(find.text('Recent.pdf'), findsNothing);
    final headerTitle = tester.getRect(find.text('Recent files'));
    await tester.tapAt(Offset(headerTitle.right - 4, headerTitle.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Recent.pdf'), findsOneWidget);
    await tester.tap(find.byTooltip('Collapse recent files'));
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
    SharedPreferences.setMockInitialValues({
      LibraryStore(null).key: jsonEncode(const [
        LibraryEntry(id:'f', parent:'', name:'Folder'),
        LibraryEntry(id:'p', parent:'', name:'Notes.pdf', uri:'content://test/pdf', size:1024, opened:1),
      ].map((e) => e.toJson()).toList()),
    });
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
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Move'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    final bar = find.byType(AppBar);
    await tester.tap(find.descendant(of:bar, matching:find.byType(Checkbox)));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel selection'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsNothing);
    expect(find.byTooltip('Add to Library'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
