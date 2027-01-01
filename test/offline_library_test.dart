import 'package:flutter/material.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';
import 'package:notesnav_app/ui/widgets/active_pdf_downloads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/notes_pyq_tabs.dart';

void main() {
  testWidgets('active downloads appear in one separate card with circular progress', (tester) async {
    final service = OfflinePdfService();
    const saved = OfflineNoteMeta(id: 'saved', title: 'AI Unit 1', filePath: '/saved.pdf',
      sizeBytes: 1024, savedAtIso: '', isPremium: false, subjectName: 'AI', semesterName: '5th Semester');
    const active = PdfNote(id: 'active', title: 'AI Unit 2', subjectName: 'AI', semesterName: '5th Semester');
    const web = PdfNote(id: 'web-test', title: 'GATE syllabus', subjectName: 'Web resources');
    service.activeDownloads.value = [active, web];
    OfflinePdfService.downloadProgress.value = {'active': .4, 'web-test': .6};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      service: service, items: const [saved], reload: () async => const [saved],
      onOpenOffline: (_) async => const [saved], onRemoveOffline: (_) async => const [saved],
    ))));
    await tester.pump();
    expect(find.text('AI'), findsOneWidget);
    expect(find.text('Web resource downloads'), findsNothing);
    expect(find.text('Currently downloading'), findsOneWidget);
    expect(find.byType(ActivePdfDownloads), findsOneWidget);
    expect(find.byType(ActivePdfDownloadRow), findsNWidgets(2));
    expect(find.byType(PdfDownloadIconButton), findsNWidgets(2));
    expect(find.byType(PdfDownloadStatus), findsNothing);
    expect(find.text('AI Unit 1'), findsOneWidget);
    expect(find.text('AI Unit 2'), findsOneWidget);
    service.activeDownloads.value = [web];
    await tester.pump();
    expect(find.text('AI Unit 2'), findsNothing);
    expect(find.text('AI Unit 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    OfflinePdfService.downloadProgress.value = const {};
  });

  testWidgets('progress updates repaint only the matching download control', (tester) async {
    const a = PdfNote(id: 'progress-a', title: 'AI Unit 1');
    const b = PdfNote(id: 'progress-b', title: 'AI Unit 2');
    final service = OfflinePdfService();
    service.activeDownloads.value = [a, b];
    OfflinePdfService.downloadProgress.value = {'progress-a': .2, 'progress-b': .4};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ActivePdfDownloads(
      service: service, notes: const [a, b],
    ))));
    await tester.pump();
    final rings = tester.widgetList<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).toList();
    expect(rings.any((ring) => ring.value == .2), isTrue);
    expect(rings.any((ring) => ring.value == .4), isTrue);
    OfflinePdfService.downloadProgress.value = {'progress-a': .3, 'progress-b': .4};
    await tester.pump();
    final updated = tester.widgetList<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).toList();
    expect(updated.any((ring) => ring.value == .3), isTrue);
    expect(updated.any((ring) => ring.value == .4), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    OfflinePdfService.downloadProgress.value = const {};
  });

  testWidgets('saved web resources use the globe icon and downloads title', (tester) async {
    const items = [
      OfflineNoteMeta(id: 'web-saved', title: 'GATE syllabus', filePath: '/web.pdf',
        sizeBytes: 1024, savedAtIso: '', isPremium: false),
      OfflineNoteMeta(id: 'saved', title: 'AI Unit 1', filePath: '/ai.pdf',
        sizeBytes: 1024, savedAtIso: '', isPremium: false, subjectName: 'AI'),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: items, reload: () async => items,
      onOpenOffline: (_) async => items, onRemoveOffline: (_) async => items,
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Web resource downloads'), findsOneWidget);
    expect(find.byIcon(Icons.language), findsOneWidget);
    expect(find.byIcon(Icons.book_outlined), findsOneWidget);
    expect(find.text('GATE syllabus'), findsOneWidget);
  });

  testWidgets('subject cards use tighter spacing without reducing the web card gap', (tester) async {
    const items = [
      OfflineNoteMeta(id: 'a', title: 'AI Unit 1', filePath: '/a.pdf',
        sizeBytes: 1024, savedAtIso: '', isPremium: false, subjectName: 'AI'),
      OfflineNoteMeta(id: 'b', title: 'ANN Unit 1', filePath: '/b.pdf',
        sizeBytes: 1024, savedAtIso: '', isPremium: false, subjectName: 'ANN'),
      OfflineNoteMeta(id: 'web-saved', title: 'GATE syllabus', filePath: '/web.pdf',
        sizeBytes: 1024, savedAtIso: '', isPremium: false),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: items, reload: () async => items,
      onOpenOffline: (_) async => items, onRemoveOffline: (_) async => items,
    ))));
    await tester.pumpAndSettle();
    final cards = find.byType(Card);
    expect(cards, findsNWidgets(3));
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    final web = tester.getRect(cards.at(2));
    expect(second.top - first.bottom, closeTo(6, .01));
    expect(web.top - second.bottom, closeTo(12, .01));
  });

  testWidgets('offline removal requires shared destructive confirmation', (tester) async {
    const item = OfflineNoteMeta(id: 'a', title: 'AI Unit 1', filePath: '/a.pdf',
      sizeBytes: 1024, savedAtIso: '', isPremium: false);
    var removals = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: const [item], reload: () async => const [item],
      onOpenOffline: (_) async => const [item],
      onRemoveOffline: (_) async { removals++; return const []; },
    ))));
    await tester.pumpAndSettle();
    Future<void> chooseDelete() async {
      await tester.tap(find.byTooltip('File options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete offline file'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Delete offline file?'), findsOneWidget);
      expect(removals, 0);
    }
    await chooseDelete();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('AI Unit 1'), findsOneWidget);
    await chooseDelete();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(removals, 1);
    expect(find.text('AI Unit 1'), findsNothing);
  });

  test('legacy downloads retain path and recover metadata', () {
    final old = OfflineNoteMeta.fromJson({
      'id': 'a', 'title': 'Unit 1', 'filePath': '/a.pdf',
      'sizeBytes': 1024, 'savedAtIso': '', 'isPremium': false,
    });
    expect(old.needsMetadata, isTrue);
    final updated = old.withNote(const PdfNote(id: 'a', title: 'Unit 1',
        subjectId: 'ai', subjectName: 'AI', semesterName: '5th Semester', isPyq: true));
    final restored = OfflineNoteMeta.fromJson(updated.toJson());
    expect(restored.isPyq, isTrue);
    expect(restored.filePath, '/a.pdf');
    expect(restored.subjectName, 'AI');
    expect(shortSemester(restored.semesterName), '5th sem');
    expect(shortSemester('3'), '3rd sem');
  });

  testWidgets('offline groups show tabs only for mixed content', (tester) async {
    final items = [
      const OfflineNoteMeta(id: 'a', title: 'AI Unit 1', isPremium: false,
        filePath: '/a.pdf', sizeBytes: 1024, savedAtIso: '', subjectId: 'ai',
        subjectName: 'Artificial Intelligence', semesterName: '5th Semester', isPyq: false),
      const OfflineNoteMeta(id: 'b', title: 'AI 2025', isPremium: false,
        filePath: '/b.pdf', sizeBytes: 1024, savedAtIso: '', subjectId: 'ai-other-branch',
        subjectName: 'Artificial Intelligence', semesterName: '5th Semester', isPyq: true),
      const OfflineNoteMeta(id: 'c', title: 'Networks Unit 1', isPremium: false,
        filePath: '/c.pdf', sizeBytes: 1024, savedAtIso: '', subjectId: 'cn',
        subjectName: 'Networks', semesterName: '4th Semester', isPyq: false),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OfflineScreen(
      items: items, reload: () async => items,
      onOpenOffline: (_) async => items, onRemoveOffline: (_) async => items,
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Offline Library'), findsNothing);
    expect(find.byType(NotesPyqTabs), findsOneWidget);
    expect(find.text('5th sem'), findsOneWidget);
    expect(find.text('Artificial Intelligence'), findsOneWidget);
    expect(find.text('AI Unit 1'), findsOneWidget);
    expect(find.text('AI 2025'), findsNothing);
    await tester.tap(find.text('PYQs'));
    await tester.pumpAndSettle();
    expect(find.text('AI 2025'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
