import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';
import 'package:notesnav_app/ui/widgets/notes_pyq_tabs.dart';

void main() {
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
