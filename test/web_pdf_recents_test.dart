import 'dart:convert';

import 'package:notesnav_app/features/library_space/library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/services/web_pdf_recents.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/web_resource_search.dart';
import 'package:notesnav_app/features/library_space/library_recent_files_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('successful PDF history is account-scoped and retains pins without duplicates', () async {
    SharedPreferences.setMockInitialValues({});
    final store = WebPdfRecents('student');
    const resource = WebResource(title: 'Open textbook', url: 'https://example.edu/book.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: false,
      type: 'book', format: 'pdf', tags: 'python');
    final note = resource.asNote();
    await store.remember(note, 2048, () => true);
    await store.togglePin(note.id, () => true);
    await store.remember(note, 4096, () => true);
    final entries = await store.load();
    expect(entries.length, 1);
    expect(entries.single.size, 4096);
    expect(libraryRecentFiles(entries).single.recentPinnedAt, greaterThan(0));
    expect(WebPdfRecents.noteFor(entries.single).resolvedPdfUrl, resource.url);
    expect(await WebPdfRecents('other').load(), isEmpty);
    await store.remove(note.id, () => false);
    expect(await store.load(), hasLength(1));
    await store.remove(note.id, () => true);
    expect(await store.load(), isEmpty);
  });

  test('shared history includes catalog, offline and web files without leaking premium delivery', () async {
    SharedPreferences.setMockInitialValues({});
    final store = WebPdfRecents('student');
    const public = PdfNote(id: 'catalog-id', title: 'AI', filePath: 'https://example.edu/ai.pdf');
    await store.remember(public, 2048, () => true);
    await store.togglePin(public.id, () => true);
    await store.remember(const PdfNote(id: 'catalog-id', title: 'AI'), 0, () => true);
    await store.remember(const PdfNote(id: 'premium-id', title: 'Premium',
      isPremium: true, filePath: 'https://example.edu/private.pdf'), 0, () => true);
    final rows = await store.loadAll();
    expect(rows, hasLength(2));
    final first = rows.firstWhere((e) => e.id == public.id);
    expect(first.recentPinnedAt, greaterThan(0));
    expect(WebPdfRecents.noteFor(first).resolvedPdfUrl, public.resolvedPdfUrl);
    expect(WebPdfRecents.noteFor(rows.firstWhere((e) => e.id == 'premium-id')).resolvedPdfUrl, isNull);
    expect(await store.load(), isEmpty);
    expect(await WebPdfRecents('other').loadAll(), isEmpty);
  });

  test('Studio previews and old pinned entries stay out of Recent Files', () async {
    final store = WebPdfRecents('studio-user');
    const studio = PdfNote(id: 'studio-123-0', title: 'Notes.pdf');
    const old = LibraryEntry(id: 'studio-123-0', parent: '', name: 'Notes.pdf',
      uri: 'notesnav:recent', recentNote: studio, opened: 20, recentPinnedAt: 15);
    const space = LibraryEntry(id: 'share-123', parent: '', name: 'Notes.pdf',
      uri: 'notesnav:space/studio-123-0', recentNote: studio, opened: 30);
    const linked = LibraryEntry(id: 'linked', parent: '', name: 'Notes.pdf',
      uri: 'content://example/notes', opened: 10);
    SharedPreferences.setMockInitialValues({store.key: jsonEncode([old.toJson()])});
    expect(await store.loadAll(), isEmpty);
    expect(libraryRecentFiles([old, space, linked]), [linked]);
    expect(space.isPdfReference, isTrue);

    await store.remember(const PdfNote(id: 'catalog', title: 'Notes.pdf'), 1024, () => true);
    await store.remember(studio, 2048, () => true);
    expect((await store.loadAll()).single.id, 'catalog');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(store.key), isNot(contains(studio.id)));
  });

  test('offline web PDF without its original URL can still appear in recents', () async {
    SharedPreferences.setMockInitialValues({});
    final store = WebPdfRecents(null);
    await store.remember(const PdfNote(id: 'web-offline', title: 'Saved PDF'), 1024, () => true);
    final row = (await store.load()).single;
    expect(row.name, 'Saved PDF');
    expect(WebPdfRecents.noteFor(row).resolvedPdfUrl, isNull);
    expect(row.size, 1024);
  });

  test('book aliases keep C++ distinct and recognize Next.js', () {
    expect(normalizeWebQuery('C++ textbooks PDF'), 'cpp book pdf');
    expect(normalizeWebQuery('Next.js books'), 'nextjs book');
    const cpp = WebResource(title: 'C++ textbook', url: 'https://example.edu/cpp.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: false,
      type: 'book', format: 'pdf', tags: 'cpp programming');
    const java = WebResource(title: 'Java textbook', url: 'https://example.edu/java.pdf',
      sourceUrl: 'https://example.edu/', publisher: 'Example', official: false,
      type: 'book', format: 'pdf', tags: 'java programming');
    expect(WebResourceIndex([cpp, java]).search('C++ book PDF', WebFilter.book), [cpp]);
  });
}
