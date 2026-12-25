import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/reading_progress/reading_position_store.dart';
import 'package:notesnav_app/features/reading_progress/reading_session.dart';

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
    await session.flush();
    expect((await store.read('linked'))?.page, 20);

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
    expect(ReadingPosition.decode('bad JSON'), isNull);
    expect(ReadingPosition.decode('{"page":25,"total":20,"updatedAt":10}'), isNull);
    expect(ReadingPosition.decode('{"page":0,"total":20,"updatedAt":10}'), isNull);
  });

}
