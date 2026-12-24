import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:notesnav_app/features/reading_progress/continue_reading.dart';
import 'package:notesnav_app/features/reading_progress/reading_position_store.dart';
import 'package:notesnav_app/features/reading_progress/reading_session.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/dashboard_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('positions are isolated by account and document and survive reopen', () async {
    final store = ReadingPositionStore('student');
    final first = ReadingSession(store: store, documentId: 'note-a', active: () => true);
    await first.prepare();
    expect(first.initialPage(40), 1);
    first.pageChanged(9); // No ready document yet.
    first.ready(40);
    first.pageChanged(12);
    first.close(); // Immediately save the latest observed page.

    final reopened = ReadingSession(store: ReadingPositionStore('student'),
      documentId: 'note-a', active: () => true);
    await reopened.prepare();
    expect(reopened.initialPage(40), 12);
    expect(reopened.initialPage(10), 1); // Replaced/shortened edition.
    expect(await ReadingPositionStore('other').read('note-a'), isNull);
    expect(await store.read('note-b'), isNull);
    expect(await ReadingPositionStore(null).read('note-a'), isNull);

    // Ignore a page-one callback while the initial viewer layout is restoring.
    reopened.pageChanged(1);
    reopened.ready(40);
    await reopened.flush();
    expect((await store.read('note-a'))?.page, 12);
    reopened.pageChanged(6); // Scrolling backwards resumes from the actual position.
    reopened.close();
    expect((await store.read('note-a'))?.page, 6);
  });

  test('checkpoints are coalesced, invalid pages ignored, and account changes cancel pending writes', () async {
    var active = true;
    var now = 0;
    final store = ReadingPositionStore('coalesce');
    final originalRevision = store.revision.value;
    final session = ReadingSession(store: store, documentId: 'linked',
      active: () => active, clock: () => ++now);
    await session.prepare();
    session.ready(30);
    for (var page = 2; page <= 20; page++) {
      session.pageChanged(page);
    }
    session.pageChanged(null);
    session.pageChanged(0);
    session.pageChanged(31);
    expect(await store.read('linked'), isNull);
    expect(store.revision.value, originalRevision);
    await session.flush();
    expect((await store.read('linked'))?.page, 20);
    expect(store.revision.value, originalRevision + 1);

    session.pageChanged(25);
    active = false;
    session.cancel();
    session.close();
    expect((await store.read('linked'))?.page, 20);
  });

  testWidgets('checkpoint automatically persists the latest page after the interval', (tester) async {
    final store = ReadingPositionStore('interval');
    final session = ReadingSession(store: store, documentId: 'document',
      active: () => true, checkpointInterval: const Duration(milliseconds: 750));
    await session.prepare();
    session.ready(24);
    session.pageChanged(3);
    await tester.pump(const Duration(milliseconds: 500));
    session.pageChanged(8);
    expect(await store.read('document'), isNull);
    await tester.pump(const Duration(milliseconds: 250));
    expect((await store.read('document'))?.page, 8);
    session.close();
  });

  test('stale writes cannot replace a newer saved position; corrupt values are ignored', () async {
    final store = ReadingPositionStore('race');
    final newer = store.save('a', const ReadingPosition(page: 7, total: 20, updatedAt: 20), () => true);
    final older = store.save('a', const ReadingPosition(page: 3, total: 20, updatedAt: 10), () => true);
    await Future.wait([newer, older]);
    expect((await store.read('a'))?.page, 7);
    expect(await store.readMany(['a', 'b']), containsPair('a', isA<ReadingPosition>()));
    expect(ReadingPosition.decode('bad JSON'), isNull);
    expect(ReadingPosition.decode('{"page":25,"total":20,"updatedAt":10}'), isNull);
    expect(ReadingPosition.decode('{"page":0,"total":20,"updatedAt":10}'), isNull);
  });

  const catalog = LibraryEntry(id: 'catalog', parent: '', name: 'Engineering Mathematics',
    uri: 'notesnav:recent', opened: 10,
    recentNote: PdfNote(id: 'catalog', title: 'Engineering Mathematics'));
  const linked = LibraryEntry(id: 'file-id', parent: '', name: 'Linked PDF',
    uri: 'content://file', opened: 5);
  const reference = LibraryEntry(id: 'copy', parent: '', name: 'Same note',
    uri: 'notesnav:space/catalog', opened: 2,
    recentNote: PdfNote(id: 'catalog', title: 'Engineering Mathematics'));
  const studio = LibraryEntry(id: 'studio-id', parent: '', name: 'Studio PDF',
    uri: 'notesnav:space/studio-a', opened: 50,
    recentNote: PdfNote(id: 'studio-a', title: 'Studio PDF'));
  const folder = LibraryEntry(id: 'folder', parent: '', name: 'Folder');

  test('dashboard selects latest actual bookmark, even for linked files, not highest page or pin order', () {
    expect(ReadingResume.documentId(linked), 'library-file-id');
    expect(ReadingResume.documentId(reference), 'catalog');
    final candidates = [catalog, linked, reference, studio, folder];
    final positions = {
      'catalog': const ReadingPosition(page: 15, total: 40, updatedAt: 10),
      'library-file-id': const ReadingPosition(page: 4, total: 20, updatedAt: 20),
      'studio-a': const ReadingPosition(page: 9, total: 20, updatedAt: 30),
    };
    expect(latestReadingResume(candidates, positions)?.entry, linked);
    expect(latestReadingResume([catalog, reference], positions)?.entry, catalog);
    expect(latestReadingResume([catalog], {
      'catalog': const ReadingPosition(page: 1, total: 40, updatedAt: 50),
    }), isNull);
    // Last page is a reading location, not evidence of completion.
    expect(latestReadingResume([linked], {
      'library-file-id': const ReadingPosition(page: 20, total: 20, updatedAt: 50),
    })?.position.page, 20);
  });

  testWidgets('dashboard shows one resume card only with saved progress; opens the correct file', (tester) async {
    final selection = ValueNotifier<ReadingResume?>(null);
    ReadingResume? opened;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DashboardScreen(
      name: 'Student', onOpenMyNotes: () {}, onOpenQuizzes: () {},
      onOpenFocus: () {}, onOpenStudio: () {}, reading: selection,
      onContinueReading: (resume) => opened = resume,
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Continue reading'), findsNothing);

    final resume = ReadingResume(catalog, const ReadingPosition(page: 12, total: 40, updatedAt: 10));
    selection.value = resume;
    await tester.pumpAndSettle();
    expect(find.text('Continue reading'), findsOneWidget);
    expect(find.text('Page 12 of 40'), findsOneWidget);
    final progress = find.descendant(of: find.byType(ContinueReadingCard),
      matching: find.byType(LinearProgressIndicator));
    expect(tester.widget<LinearProgressIndicator>(progress).value, .3);
    await tester.ensureVisible(find.text('Resume'));
    await tester.tap(find.text('Resume'));
    expect(opened, same(resume));
    selection.value = null;
    await tester.pumpAndSettle();
    expect(find.text('Continue reading'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    selection.dispose();
  });
}
