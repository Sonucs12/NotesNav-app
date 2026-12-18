import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/library_space/library_share_sheet.dart';
import 'package:notesnav_app/features/library_space/library_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const batch = SharedLibraryBatch(id: 'batch', files: [
    {'uri':'content://example/a', 'name':'Notes.pdf', 'size':1024},
    {'uri':'content://example/b', 'name':'Paper.pdf', 'size':2048},
  ]);

  test('shared files use chosen account folder and avoid duplicates', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LibraryStore('a');
    const folder = LibraryEntry(id:'folder', parent:'', name:'College');
    final first = await store.importShared(destination:'folder', newFolders:[folder],
      files:batch.files, active:() => true);
    expect(first.added, 2);
    expect(first.entries.where((e) => !e.folder).every((e) => e.parent == 'folder'), isTrue);
    final second = await store.importShared(destination:'folder', newFolders:[],
      files:batch.files, active:() => true);
    expect(second.added, 0);
    expect(await LibraryStore('b').load(), isEmpty);
    await expectLater(store.importShared(destination:'', newFolders:[],
      files:batch.files, active:() => false), throwsStateError);
  });

  testWidgets('share sheet defaults to Space with no close button', (tester) async {
    LibraryShareSelection? selection;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        selection = await showLibraryShareSheet(context, batch: batch, entries: const []);
      }, child: const Text('Share'))))));
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Space'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.text('Default location'), findsOneWidget);
    await tester.tap(find.text('Add 2 files'));
    await tester.pumpAndSettle();
    expect(selection?.destination, '');
  });

  testWidgets('create a destination folder from the share sheet', (tester) async {
    LibraryShareSelection? selection;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        selection = await showLibraryShareSheet(context, batch: batch, entries: const []);
      }, child: const Text('Share'))))));
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Space'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'College');
    await tester.tap(find.text('Create folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2 files'));
    await tester.pumpAndSettle();
    expect(selection?.newFolders.single.name, 'College');
    expect(selection?.destination, selection?.newFolders.single.id);
  });
}
